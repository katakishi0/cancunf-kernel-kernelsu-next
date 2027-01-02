#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

KERNEL_COMMIT="$(git rev-parse HEAD)"
KSU_COMMIT="11c5ff88ed5da6dde1ffef055335352a37c36ae6"
BAKASU_COMMIT="5a0e8dd6cbfe62690d8060a3c3e98d35fe686eac"
CLANG_COMMIT="54220fd601050b350b2af7adc913089ebf0e7aed"
ANYKERNEL_COMMIT="9edff93e6b126fbc9c42cab9b2199fb19b579d5d"
ROOT_IMPL="${ROOT_IMPL:-kernelsu-next}"
case "$ROOT_IMPL" in
    kernelsu-next)
        ROOT_SUFFIX="KernelSU"
        ROOT_LABEL="KernelSU-Next v3.5.0"
        ;;
    bakasu)
        ROOT_SUFFIX="BakaSU-MultiManager"
        ROOT_LABEL="BakaSU v1.0.0 with manual non-GKI hooks and multi-manager support"
        ;;
    *) echo "Unsupported root integration: $ROOT_IMPL (choose kernelsu-next or bakasu)" >&2; exit 2 ;;
esac
ANDROID_TARGET_VERSION="${ANDROID_TARGET_VERSION:-16}"
case "$ANDROID_TARGET_VERSION" in
    15) DEVICE_TREE_COMMIT="550bd6eab6803d9abe7b8bbea66c20a381a6220b" ;;
    16|17) DEVICE_TREE_COMMIT="43c34e1934bb2e02337f9c41a9f040b14837ecb4" ;;
    *) echo "Unsupported Android target: $ANDROID_TARGET_VERSION (choose 15, 16, or 17)" >&2; exit 2 ;;
esac
BUILD_PROFILE="${BUILD_PROFILE:-standard}"
case "$BUILD_PROFILE" in
    standard)
        PROFILE_SUFFIX="$ROOT_SUFFIX"
        PROFILE_LABEL="$ROOT_LABEL; preserves the DragonHeart performance governor default"
        ;;
    optimized)
        [[ "$ROOT_IMPL" == "kernelsu-next" ]] || {
            echo "The optimized profile is currently defined only for KernelSU-Next" >&2; exit 2;
        }
        PROFILE_SUFFIX="Optimized-Schedutil"
        PROFILE_LABEL="$ROOT_LABEL with schedutil as the default governor; performance remains available"
        ;;
    *) echo "Unsupported build profile: $BUILD_PROFILE (choose standard or optimized)" >&2; exit 2 ;;
esac

WORK_DIR="${WORK_DIR:-$ROOT_DIR/.work}"
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-$WORK_DIR/clang}"
AK3_DIR="${AK3_DIR:-$WORK_DIR/anykernel3}"
BAKASU_DIR="$WORK_DIR/bakasu"
KSU_BACKUP_DIR="$WORK_DIR/kernelsu-next-original"
JOBS="${JOBS:-$(nproc)}"
ARCH=arm64

mkdir -p "$WORK_DIR" "$DIST_DIR"
if [[ "${RESUME_BUILD:-0}" != "1" ]]; then
    rm -rf "$OUT_DIR"
fi
rm -rf "$DIST_DIR"/* "$AK3_DIR"

if [[ ! -x "$TOOLCHAIN_DIR/bin/clang" ]]; then
    mkdir -p "$TOOLCHAIN_DIR"
    curl -fL --retry 3 \
      "https://codeload.github.com/LineageOS/android_prebuilts_clang_kernel_linux-x86_clang-r416183b/tar.gz/${CLANG_COMMIT}" \
      | tar -xz --strip-components=1 -C "$TOOLCHAIN_DIR"
fi

export PATH="$TOOLCHAIN_DIR/bin:$PATH"
export ARCH
export SUBARCH=arm64
export KBUILD_BUILD_USER="cancunf-ci"
export KBUILD_BUILD_HOST="github-actions"
export KBUILD_BUILD_VERSION="1"

if [[ "${USE_CCACHE:-0}" == "1" ]]; then
    command -v ccache >/dev/null || { echo "USE_CCACHE=1 but ccache is unavailable" >&2; exit 2; }
    export CCACHE_DIR="${CCACHE_DIR:-$ROOT_DIR/.cache/ccache}"
    export CCACHE_BASEDIR="$ROOT_DIR"
    export CCACHE_COMPILERCHECK=content
    export CCACHE_COMPRESS=1
    mkdir -p "$CCACHE_DIR"
    ccache --max-size "${CCACHE_MAXSIZE:-3G}"
    ccache --zero-stats
fi

if [[ "$ROOT_IMPL" == "bakasu" ]]; then
    if [[ -e "$KSU_BACKUP_DIR" ]]; then
        echo "Refusing to overwrite existing KernelSU source backup: $KSU_BACKUP_DIR" >&2
        exit 2
    fi
    if [[ ! -d "$BAKASU_DIR/.git" ]]; then
        mkdir -p "$BAKASU_DIR"
        git -C "$BAKASU_DIR" init -q
        git -C "$BAKASU_DIR" remote add origin https://github.com/Baka-SU/BakaSU.git
    fi
    git -C "$BAKASU_DIR" fetch --depth=1 origin "$BAKASU_COMMIT"
    git -C "$BAKASU_DIR" checkout -q --detach FETCH_HEAD
    [[ "$(git -C "$BAKASU_DIR" rev-parse HEAD)" == "$BAKASU_COMMIT" ]] || {
        echo "BakaSU checkout does not match the pinned commit" >&2; exit 1;
    }
    if [[ -n "$(git status --porcelain -- fs/stat.c fs/exec.c fs/open.c kernel/reboot.c drivers/kernelsu)" ]]; then
        echo "BakaSU integration requires clean kernel hook files and drivers/kernelsu" >&2
        exit 2
    fi
    restore_bakasu_source() {
        local result=$?
        trap - EXIT
        if [[ -d "$KSU_BACKUP_DIR" ]]; then
            git checkout -- fs/stat.c fs/exec.c fs/open.c kernel/reboot.c || result=1
            rm -f "$ROOT_DIR/drivers/kernelsu"
            mv "$KSU_BACKUP_DIR" "$ROOT_DIR/drivers/kernelsu" || result=1
        fi
        exit "$result"
    }
    trap restore_bakasu_source EXIT
    mv "$ROOT_DIR/drivers/kernelsu" "$KSU_BACKUP_DIR"
    ln -s "$(realpath --relative-to="$ROOT_DIR/drivers" "$BAKASU_DIR/kernel")" \
        "$ROOT_DIR/drivers/kernelsu"
    python3 "$ROOT_DIR/scripts/apply-bakasu-manual-hooks.py" "$ROOT_DIR"
fi

MAKE_ARGS=(
    "O=$OUT_DIR"
    "ARCH=$ARCH"
    "SUBARCH=arm64"
    "LLVM=$TOOLCHAIN_DIR/bin/"
    "HOSTCC=/usr/bin/gcc"
    "HOSTCXX=/usr/bin/g++"
    "LLVM_IAS=1"
    "CROSS_COMPILE=aarch64-linux-gnu-"
    "CROSS_COMPILE_ARM32=arm-linux-gnueabi-"
)
if [[ "$ROOT_IMPL" == "kernelsu-next" ]]; then
    MAKE_ARGS+=("KSU_GIT_VERSION_VALID=1" "KSU_GIT_VERSION=3808" "KSU_GIT_TAG=v3.5.0")
fi
if [[ "${USE_CCACHE:-0}" == "1" ]]; then
    MAKE_ARGS+=("CC=ccache clang")
fi

make "${MAKE_ARGS[@]}" dragonheart_defconfig
"$ROOT_DIR/scripts/config" --file "$OUT_DIR/.config" \
    --enable KSU \
    --enable KPROBES \
    --enable KRETPROBES \
    --enable MODULES \
    --enable MODVERSIONS \
    --enable EXT4_FS \
    --enable KALLSYMS_ALL
if [[ "$ROOT_IMPL" == "bakasu" ]]; then
    "$ROOT_DIR/scripts/config" --file "$OUT_DIR/.config" \
        --enable KSU_MANUAL_HOOK \
        --disable KSU_TRACEPOINT_HOOK \
        --enable KSU_MULTI_MANAGER_SUPPORT \
        --disable KSU_DISABLE_MANAGER \
        --enable KSU_MANUAL_HOOK_AUTO_SETUID_HOOK \
        --enable KSU_MANUAL_HOOK_AUTO_INITRC_HOOK \
        --enable KSU_MANUAL_HOOK_AUTO_INPUT_HOOK
fi
case "$BUILD_PROFILE" in
    standard)
        "$ROOT_DIR/scripts/config" --file "$OUT_DIR/.config" \
            --enable CPU_FREQ_DEFAULT_GOV_PERFORMANCE \
            --disable CPU_FREQ_DEFAULT_GOV_SCHEDUTIL
        ;;
    optimized)
        "$ROOT_DIR/scripts/config" --file "$OUT_DIR/.config" \
            --disable CPU_FREQ_DEFAULT_GOV_PERFORMANCE \
            --enable CPU_FREQ_DEFAULT_GOV_SCHEDUTIL
        ;;
esac
"$ROOT_DIR/scripts/config" --file "$OUT_DIR/.config" \
    --set-str LOCALVERSION "-ProfilerX-Android${ANDROID_TARGET_VERSION}-${PROFILE_SUFFIX}"
make "${MAKE_ARGS[@]}" olddefconfig

grep -q '^CONFIG_KSU=y$' "$OUT_DIR/.config"
grep -q '^CONFIG_KPROBES=y$' "$OUT_DIR/.config"
grep -q '^CONFIG_CPU_FREQ_GOV_PERFORMANCE=y$' "$OUT_DIR/.config"
if [[ "$ROOT_IMPL" == "bakasu" ]]; then
    grep -q '^CONFIG_KSU_MANUAL_HOOK=y$' "$OUT_DIR/.config"
    grep -q '^CONFIG_KSU_MULTI_MANAGER_SUPPORT=y$' "$OUT_DIR/.config"
    grep -q '^CONFIG_KSU_MANUAL_HOOK_AUTO_SETUID_HOOK=y$' "$OUT_DIR/.config"
    grep -q '^CONFIG_KSU_MANUAL_HOOK_AUTO_INITRC_HOOK=y$' "$OUT_DIR/.config"
    grep -q '^CONFIG_KSU_MANUAL_HOOK_AUTO_INPUT_HOOK=y$' "$OUT_DIR/.config"
fi
case "$BUILD_PROFILE" in
    standard) grep -q '^CONFIG_CPU_FREQ_DEFAULT_GOV_PERFORMANCE=y$' "$OUT_DIR/.config" ;;
    optimized) grep -q '^CONFIG_CPU_FREQ_DEFAULT_GOV_SCHEDUTIL=y$' "$OUT_DIR/.config" ;;
esac

make -j"$JOBS" "${MAKE_ARGS[@]}" \
    Image.gz dtbo.img mediatek/mt6855.dtb modules
if [[ "${USE_CCACHE:-0}" == "1" ]]; then
    ccache --show-stats
fi

KERNEL_RELEASE="$(make -s "${MAKE_ARGS[@]}" kernelrelease)"
make -j"$JOBS" "${MAKE_ARGS[@]}" \
    INSTALL_MOD_PATH="$OUT_DIR/modules" modules_install

IMAGE="$OUT_DIR/arch/arm64/boot/Image.gz"
DTB="$OUT_DIR/arch/arm64/boot/dts/mediatek/mt6855.dtb"
DTBO="$OUT_DIR/arch/arm64/boot/dtbo.img"
MODULE_ROOT="$OUT_DIR/modules/lib/modules/$KERNEL_RELEASE"
for required in "$IMAGE" "$DTB" "$DTBO" "$MODULE_ROOT"; do
    [[ -e "$required" ]] || { echo "Missing build output: $required" >&2; exit 1; }
done

cp -p "$IMAGE" "$DIST_DIR/Image.gz"
cp -p "$DTB" "$DIST_DIR/mt6855.dtb"
cp -p "$DTBO" "$DIST_DIR/dtbo.img"
cp -p "$OUT_DIR/.config" "$DIST_DIR/kernel.config"
cp -p "$OUT_DIR/System.map" "$DIST_DIR/System.map"
cp -p "$OUT_DIR/vmlinux" "$DIST_DIR/vmlinux"

# Fetch module lists from the pinned Cancunf device-tree snapshot for this Android target.
MODULE_LISTS="$WORK_DIR/module-lists"
mkdir -p "$MODULE_LISTS"
for list in modules.load.vendor_dlkm modules.load.vendor_boot modules.load.recovery; do
    curl -fL --retry 3 \
      "https://raw.githubusercontent.com/yaap/device_motorola_cancunf/${DEVICE_TREE_COMMIT}/modules/${list}" \
      -o "$MODULE_LISTS/$list"
done

# These extra modules are part of the original DragonHeart Cancunf staging recipe.
DLKM_EXTRA=(
    bq25980_mmi.ko bt_drv_connac1x.ko connfem.ko fmradio_drv_mt6631_6635.ko
    gps_drv_stp.ko gps_pwr.ko ilitek_v3_mmi.ko leds-gpio.ko
    mmi_decrete_charger_cp_qc3p.ko mmi_info.ko nova_0flash_mmi_v2.ko
    nxp_ese.ko nxp_i2c.ko qpnp_adaptive_charge.ko sec_nfc.ko
    sensors_class.ko sx937x_sar.ko utags.ko wlan_drv_gen4m_6855.ko
    wmt_chrdev_wifi.ko wmt_drv.ko
)
VENDOR_BOOT_EXTRA=(
    clk-dbg-mt6855.ko clk-disable-unused.ko clk-fmeter-mt6855.ko
    emi-mpu-hook-v1.ko ilitek_v3_mmi.ko mmi_info.ko
    mtk_battery_oc_throttling.ko mtk-cqdma.ko mtk_dynamic_loading_throttling.ko
    mtk_low_battery_throttling.ko mtk-mbox.ko mtk_mdpm.ko mtk_pbm.ko
    mtk-pm-domain-disable-unused.ko mtk_rpmsg_mbox.ko mtk_tinysys_ipi.ko
    nova_0flash_mmi_v2.ko reboot-mode.ko sec.ko sensors_class.ko
    spmi-mtk-mpu.ko syscon-reboot-mode.ko zram.ko zsmalloc.ko
)

DLKM_STAGE="$OUT_DIR/vendor_dlkm"
VENDOR_STAGE="$OUT_DIR/vendor_ramdisk"
DLKM_BASE="$DLKM_STAGE/lib/modules/0.0"
VENDOR_BASE="$VENDOR_STAGE/lib/modules/0.0"
DLKM_MODULES="$DLKM_BASE/vendor/lib/modules"
VENDOR_MODULES="$VENDOR_BASE/lib/modules"
mkdir -p "$DLKM_MODULES" "$VENDOR_MODULES"

find "$MODULE_ROOT" -type f -name '*.ko' -exec cp -p '{}' "$DIST_DIR/" \;

copy_modules_from_list() {
    local list_path="$1" target="$2" name
    while IFS= read -r name; do
        [[ -z "$name" ]] && continue
        [[ -f "$DIST_DIR/$name" ]] || { echo "Listed module was not built: $name" >&2; exit 1; }
        cp -p "$DIST_DIR/$name" "$target/$name"
    done < "$list_path"
}

copy_modules_from_list "$MODULE_LISTS/modules.load.vendor_dlkm" "$DLKM_MODULES"
copy_modules_from_list "$MODULE_LISTS/modules.load.vendor_boot" "$VENDOR_MODULES"
for name in "${DLKM_EXTRA[@]}"; do
    [[ -f "$DIST_DIR/$name" ]] || { echo "Required extra vendor_dlkm module was not built: $name" >&2; exit 1; }
    cp -p "$DIST_DIR/$name" "$DLKM_MODULES/$name"
done
for name in "${VENDOR_BOOT_EXTRA[@]}"; do
    [[ -f "$DIST_DIR/$name" ]] || { echo "Required extra vendor_boot module was not built: $name" >&2; exit 1; }
    cp -p "$DIST_DIR/$name" "$VENDOR_MODULES/$name"
done
cp "$MODULE_LISTS/modules.load.vendor_dlkm" "$DLKM_MODULES/modules.load"
cp "$MODULE_LISTS/modules.load.vendor_boot" "$VENDOR_MODULES/modules.load"

# Build module dependency metadata and the payload format expected by the Cancunf AnyKernel3 installer.
depmod -b "$DLKM_STAGE" 0.0
cp "$DLKM_BASE"/modules.{alias,dep,softdep} "$DLKM_MODULES/"
sed -i -e 's|\([^: ]*lib/modules/[^: ]*\)|/\1|g' "$DLKM_MODULES/modules.dep"
mkdir -p "$DIST_DIR/anykernel-config"
cat > "$DIST_DIR/anykernel-config/vendor_dlkm_fs_config" <<'EOF'
/ 0 0 0755
vendor_dlkm/ 0 0 0755
vendor_dlkm/lost+found 0 0 0755
vendor_dlkm/etc 0 0 0755
vendor_dlkm/etc/NOTICE.xml.gz 0 0 0644
vendor_dlkm/etc/build.prop 0 0 0644
vendor_dlkm/etc/fs_config_dirs 0 0 0644
vendor_dlkm/etc/fs_config_files 0 0 0644
vendor_dlkm/lib 0 0 0755
vendor_dlkm/lib/modules 0 0 0755
EOF
cat > "$DIST_DIR/anykernel-config/vendor_dlkm_file_contexts" <<'EOF'
/ u:object_r:vendor_file:s0
/vendor_dlkm(/.*)? u:object_r:vendor_file:s0
/vendor_dlkm/etc(/.*)? u:object_r:vendor_configs_file:s0
EOF
for file in "$DLKM_MODULES"/*; do
    printf 'vendor_dlkm/lib/modules/%s 0 0 0644\n' "$(basename "$file")" \
      >> "$DIST_DIR/anykernel-config/vendor_dlkm_fs_config"
done
mkdir -p "$DIST_DIR/modules"
tar -C "$DLKM_BASE/vendor" -cpf - lib | xz -9e -T0 > "$DIST_DIR/modules/dlkm.tar.xz"
(
    cd "$VENDOR_BASE"
    find lib -type f -print | sort | cpio -o -H newc
) | lz4 -l -12 --favor-decSpeed > "$DIST_DIR/modules/dlkm.cpio.lz4"

# Pin the device-specific installer source rather than following a moving branch.
git init -q "$AK3_DIR"
git -C "$AK3_DIR" remote add origin https://github.com/cyberknight777/anykernel3.git
git -C "$AK3_DIR" fetch --depth=1 origin "$ANYKERNEL_COMMIT"
git -C "$AK3_DIR" checkout -q --detach FETCH_HEAD
rm -f "$AK3_DIR/README.md"
# Recent Android recoveries may expose the active slot only through bootconfig.
python3 - "$AK3_DIR/tools/ak3-core.sh" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
local_decl = "  local blockfiles plistboot plistinit plistreco parttype name part mtdmount mtdpart mtdname target;"
if text.count(local_decl) != 1:
    raise SystemExit("Unexpected AnyKernel setup_ak local declaration")
text = text.replace(local_decl, local_decl[:-1] + " slot_index slot_value;")
needle = '''      [ "$SLOT" ] && SLOT=_$SLOT;
      fi;
      [ "$SLOT" == "normal" ] && unset SLOT;'''
replacement = '''      [ "$SLOT" ] && SLOT=_$SLOT;
      fi;
      if [ ! "$SLOT" ] && [ -r /proc/bootconfig ]; then
        SLOT=$(awk -F= '
          $1 ~ /^[[:space:]]*androidboot[.]slot_suffix[[:space:]]*$/ {
            value = $2
            gsub(/[[:space:]" ]/, "", value)
            if (value == "_a" || value == "_b") print value
            exit
          }' /proc/bootconfig 2>/dev/null);
        if [ ! "$SLOT" ]; then
          slot_value=$(awk -F= '
            $1 ~ /^[[:space:]]*androidboot[.]slot[[:space:]]*$/ {
              value = $2
              gsub(/[[:space:]" ]/, "", value)
              if (value == "a" || value == "b" || value == "_a" || value == "_b") print value
              exit
            }' /proc/bootconfig 2>/dev/null);
          case $slot_value in
            a|b) SLOT=_$slot_value;;
            _a|_b) SLOT=$slot_value;;
          esac;
        fi;
      fi;
      if [ ! "$SLOT" ] && command -v bootctl >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1; then
        slot_index=$(timeout 3 bootctl get-current-slot 2>/dev/null | tr -d '\r\n');
        case $slot_index in
          0) SLOT=_a;;
          1) SLOT=_b;;
        esac;
      fi;
      if [ ! "$SLOT" ] && [ -x "$AKHOME/tools/slot-from-misc.sh" ]; then
        slot_value=$("$AKHOME/tools/slot-from-misc.sh" 2>/dev/null);
        case $slot_value in
          _a|_b) SLOT=$slot_value;;
        esac;
      fi;
      [ "$SLOT" == "normal" ] && unset SLOT;'''
if text.count(needle) != 1:
    raise SystemExit("Expected exactly one AnyKernel active-slot detection block")
path.write_text(text.replace(needle, replacement))
PY
cp -p "$ROOT_DIR/scripts/slot-from-misc.sh" "$AK3_DIR/tools/slot-from-misc.sh"
chmod 755 "$AK3_DIR/tools/slot-from-misc.sh"
python3 - "$AK3_DIR/anykernel.sh" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
text = path.read_text()
block = '$BOOTMODE || \\\nabort "[✗] Use userspace kernel flashing applications to flash"\n'
if text.count(block) != 1:
    raise SystemExit("Expected one userspace-only installation gate")
path.write_text(text.replace(block, ""))
PY
grep -Fq 'slot-from-misc.sh' "$AK3_DIR/tools/ak3-core.sh"
if grep -Fq 'Use userspace kernel flashing applications to flash' "$AK3_DIR/anykernel.sh"; then
    echo "AnyKernel still rejects recovery installs" >&2; exit 1;
fi
grep -Fq 'androidboot.slot_suffix' "$AK3_DIR/tools/ak3-core.sh"
grep -Fq 'bootctl get-current-slot' "$AK3_DIR/tools/ak3-core.sh"
if [[ "$(grep -c '^supported.versions=' "$AK3_DIR/anykernel.sh")" -ne 1 ]]; then
    echo "Expected exactly one AnyKernel Android version gate" >&2
    exit 1
fi
grep -Fxq 'do.devicecheck=1' "$AK3_DIR/anykernel.sh" || {
    echo "Pinned AnyKernel installer has no mandatory device check" >&2; exit 1;
}
grep -Fxq 'device.name1=cancunf' "$AK3_DIR/anykernel.sh" || {
    echo "Pinned AnyKernel installer is not restricted to cancunf" >&2; exit 1;
}
sed -i -E \
    -e 's/^kernel\.string=.*/kernel.string=Profiler X for Motorola moto G54 5G (DragonHeart source)/' \
    -e "s/^supported\\.versions=.*/supported.versions=${ANDROID_TARGET_VERSION}/" \
    "$AK3_DIR/anykernel.sh"
grep -Fxq "supported.versions=${ANDROID_TARGET_VERSION}" "$AK3_DIR/anykernel.sh"
cp -p "$DIST_DIR/Image.gz" "$AK3_DIR/Image.gz"
cat "$DIST_DIR/mt6855.dtb" > "$AK3_DIR/dtb"
cp -p "$DIST_DIR/dtbo.img" "$AK3_DIR/dtbo.img"
cp -p "$DIST_DIR/modules/dlkm.cpio.lz4" "$AK3_DIR/modules/dlkm.cpio.lz4"
cp -p "$DIST_DIR/modules/dlkm.tar.xz" "$AK3_DIR/modules/dlkm.tar.xz"
cp -p "$DIST_DIR/anykernel-config/vendor_dlkm_fs_config" "$AK3_DIR/config/vendor_dlkm_fs_config"
cp -p "$DIST_DIR/anykernel-config/vendor_dlkm_file_contexts" "$AK3_DIR/config/vendor_dlkm_file_contexts"

VERSION="$(sed -n 's/^ver=//p' "$ROOT_DIR/version")"
ZIP_NAME="ProfilerX-Android${ANDROID_TARGET_VERSION}-${PROFILE_SUFFIX}.zip"
if [[ "$ROOT_IMPL" == "kernelsu-next" ]]; then
    ROOT_PIN_INFO="KernelSU-Next commit: ${KSU_COMMIT}"
else
    ROOT_PIN_INFO="BakaSU v1.0.0 commit: ${BAKASU_COMMIT}; manual Linux 5.10 hooks; multi-manager enabled"
fi
(
    cd "$AK3_DIR"
    zip -qr "$DIST_DIR/$ZIP_NAME" . -x '.git/*' -x 'README.md' -x '*.zip'
)

cat > "$DIST_DIR/build-info.txt" <<EOF
Kernel name: Profiler X (based on DragonHeart Cancunf source)
Device: Motorola moto g54 5G (cancunf)
Target Android release: ${ANDROID_TARGET_VERSION}
Build profile: ${PROFILE_LABEL}
Installer guards: ro.product.device=cancunf and ro.build.version.release=${ANDROID_TARGET_VERSION}
Kernel source commit: ${KERNEL_COMMIT}
Root integration: ${ROOT_PIN_INFO}
Clang toolchain commit: ${CLANG_COMMIT}
Cancunf module-list source commit: ${DEVICE_TREE_COMMIT}
AnyKernel3 installer commit: ${ANYKERNEL_COMMIT}
Kernel release: ${KERNEL_RELEASE}
AnyKernel package: ${ZIP_NAME}
boot.img: not generated; a matching base boot image and verified header/ramdisk data are required.
Hardware validation: not performed.
EOF

# Preserve build metadata and create checksums for all releasable files.
cp "$MODULE_LISTS"/modules.load.* "$DIST_DIR/"
(
    cd "$DIST_DIR"
    find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 \
      | sort -z \
      | xargs -0 sha256sum > SHA256SUMS
)
echo "Artifacts are in: $DIST_DIR"
ls -lh "$DIST_DIR"
