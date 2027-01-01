#!/sbin/sh
# Read-only AOSP bootloader_control parser. Never writes to misc and never guesses.
set -f

BB="${BUSYBOX:-$(dirname "$0")/busybox}"
[ -x "$BB" ] || BB=busybox

read_slot() {
  local device tmpdir fields b0 b1 b2 magic1 magic2 magic3 magic4 version flags slot_count slot_index suffix expected actual
  device="$1"
  [ -r "$device" ] || return 1
  tmpdir="${TMPDIR:-/tmp}/profilex-slotmeta.$$"
  rm -rf "$tmpdir" 2>/dev/null
  mkdir -m 700 "$tmpdir" 2>/dev/null || return 1
  "$BB" dd if="$device" of="$tmpdir/control" bs=1 skip=2048 count=32 2>/dev/null || { rm -rf "$tmpdir"; return 1; }
  [ "$(wc -c < "$tmpdir/control" 2>/dev/null | tr -d '[:space:]')" = 32 ] || { rm -rf "$tmpdir"; return 1; }

  fields=$("$BB" od -An -tu1 -N10 "$tmpdir/control" 2>/dev/null)
  set -- $fields
  [ "$#" -eq 10 ] || { rm -rf "$tmpdir"; return 1; }
  b0="$1"; b1="$2"; b2="$3"
  magic1="$5"; magic2="$6"; magic3="$7"; magic4="$8"
  version="$9"; flags="${10}"

  [ "$b0" = 95 ] && [ "$b2" = 0 ] || { rm -rf "$tmpdir"; return 1; }
  case "$b1" in
    97) suffix=_a; slot_index=0;;
    98) suffix=_b; slot_index=1;;
    *) rm -rf "$tmpdir"; return 1;;
  esac
  [ "$magic1" = 66 ] && [ "$magic2" = 67 ] && [ "$magic3" = 65 ] && [ "$magic4" = 66 ] || { rm -rf "$tmpdir"; return 1; }
  [ "$version" = 1 ] || { rm -rf "$tmpdir"; return 1; }
  slot_count=$((flags & 7))
  [ "$slot_count" -ge 2 ] && [ "$slot_count" -le 4 ] && [ "$slot_index" -lt "$slot_count" ] || { rm -rf "$tmpdir"; return 1; }

  "$BB" dd if="$tmpdir/control" of="$tmpdir/prefix" bs=1 count=28 2>/dev/null || { rm -rf "$tmpdir"; return 1; }
  expected=$("$BB" od -An -tx4 -j28 -N4 "$tmpdir/control" 2>/dev/null | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
  set -- $("$BB" crc32 "$tmpdir/prefix" 2>/dev/null)
  actual=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  rm -rf "$tmpdir"
  [ -n "$expected" ] && [ "$actual" = "$expected" ] || return 1
  printf '%s\n' "$suffix"
}

if [ "$#" -gt 0 ]; then
  for device in "$@"; do
    suffix=$(read_slot "$device") || continue
    printf '%s\n' "$suffix"
    exit 0
  done
else
  for device in /dev/block/by-name/misc /dev/block/bootdevice/by-name/misc /dev/block/platform/*/by-name/misc /dev/block/mapper/misc; do
    [ -e "$device" ] || continue
    suffix=$(read_slot "$device") || continue
    printf '%s\n' "$suffix"
    exit 0
  done
fi
exit 1
