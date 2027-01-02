#!/usr/bin/env python3
"""Apply BakaSU's documented manual hooks to this pinned Linux 5.10 tree."""
from pathlib import Path
import argparse
import re


def replace_once(text: str, old: str, new: str, label: str) -> str:
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"{label}: expected one source anchor, found {count}")
    return text.replace(old, new, 1)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("source_root", nargs="?", default=".")
    parser.add_argument("--check", action="store_true", help="validate anchors without writing")
    args = parser.parse_args()
    root = Path(args.source_root).resolve()

    makefile = (root / "Makefile").read_text()
    version = re.search(r"^VERSION\s*=\s*(\d+)$", makefile, re.M)
    patchlevel = re.search(r"^PATCHLEVEL\s*=\s*(\d+)$", makefile, re.M)
    if not version or not patchlevel or (version.group(1), patchlevel.group(1)) != ("5", "10"):
        raise SystemExit("BakaSU manual hook patch is pinned to Linux 5.10 only")

    files = {
        "fs/stat.c": (root / "fs/stat.c").read_text(),
        "fs/exec.c": (root / "fs/exec.c").read_text(),
        "fs/open.c": (root / "fs/open.c").read_text(),
        "kernel/reboot.c": (root / "kernel/reboot.c").read_text(),
    }
    if any("CONFIG_KSU_MANUAL_HOOK" in text for text in files.values()):
        raise SystemExit("BakaSU manual hooks already exist; refusing to duplicate them")

    stat = files["fs/stat.c"]
    stat = replace_once(
        stat,
        "\treturn cp_new_stat(&stat, statbuf);\n}\n\n#if !defined(__ARCH_WANT_STAT64)",
        "\treturn cp_new_stat(&stat, statbuf);\n}\n\n"
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "__attribute__((hot))\n"
        "extern int ksu_handle_stat(int *dfd, const char __user **filename_user,\n"
        "\t\t\t   int *flags);\n"
        "extern void ksu_handle_newfstat_ret(unsigned int *fd,\n"
        "\t\t\t\t    struct stat __user **statbuf_ptr);\n"
        "#if defined(__ARCH_WANT_STAT64) || defined(__ARCH_WANT_COMPAT_STAT64)\n"
        "extern void ksu_handle_fstat64_ret(unsigned long *fd,\n"
        "\t\t\t\t   struct stat64 __user **statbuf_ptr);\n"
        "#endif\n"
        "#endif\n\n#if !defined(__ARCH_WANT_STAT64)",
        "stat hook declarations",
    )
    stat = replace_once(
        stat,
        "SYSCALL_DEFINE4(newfstatat, int, dfd, const char __user *, filename,\n"
        "\t\tstruct stat __user *, statbuf, int, flag)\n{\n"
        "\tstruct kstat stat;\n\tint error;\n\n"
        "\terror = vfs_fstatat(dfd, filename, &stat, flag);",
        "SYSCALL_DEFINE4(newfstatat, int, dfd, const char __user *, filename,\n"
        "\t\tstruct stat __user *, statbuf, int, flag)\n{\n"
        "\tstruct kstat stat;\n\tint error;\n\n"
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "\tksu_handle_stat(&dfd, &filename, &flag);\n"
        "#endif\n\terror = vfs_fstatat(dfd, filename, &stat, flag);",
        "newfstatat hook",
    )
    stat = replace_once(
        stat,
        "\tif (!error)\n\t\terror = cp_new_stat(&stat, statbuf);\n\n\treturn error;",
        "\tif (!error)\n\t\terror = cp_new_stat(&stat, statbuf);\n\n"
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "\tksu_handle_newfstat_ret(&fd, &statbuf);\n"
        "#endif\n\treturn error;",
        "newfstat return hook",
    )
    stat = replace_once(
        stat,
        "SYSCALL_DEFINE2(fstat64, unsigned long, fd, struct stat64 __user *, statbuf)\n{\n"
        "\tstruct kstat stat;\n\tint error = vfs_fstat(fd, &stat);\n\n"
        "\tif (!error)\n\t\terror = cp_new_stat64(&stat, statbuf);\n\n\treturn error;",
        "SYSCALL_DEFINE2(fstat64, unsigned long, fd, struct stat64 __user *, statbuf)\n{\n"
        "\tstruct kstat stat;\n\tint error = vfs_fstat(fd, &stat);\n\n"
        "\tif (!error)\n\t\terror = cp_new_stat64(&stat, statbuf);\n\n"
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "\tksu_handle_fstat64_ret(&fd, &statbuf);\n"
        "#endif\n\treturn error;",
        "fstat64 return hook",
    )
    stat = replace_once(
        stat,
        "SYSCALL_DEFINE4(fstatat64, int, dfd, const char __user *, filename,\n"
        "\t\tstruct stat64 __user *, statbuf, int, flag)\n{\n"
        "\tstruct kstat stat;\n\tint error;\n\n"
        "\terror = vfs_fstatat(dfd, filename, &stat, flag);",
        "SYSCALL_DEFINE4(fstatat64, int, dfd, const char __user *, filename,\n"
        "\t\tstruct stat64 __user *, statbuf, int, flag)\n{\n"
        "\tstruct kstat stat;\n\tint error;\n\n"
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "\tksu_handle_stat(&dfd, &filename, &flag);\n"
        "#endif\n\terror = vfs_fstatat(dfd, filename, &stat, flag);",
        "fstatat64 hook",
    )

    exec_file = files["fs/exec.c"]
    exec_file = replace_once(
        exec_file,
        "static int do_execveat_common(int fd, struct filename *filename,\n"
        "\t\t\t      struct user_arg_ptr argv,",
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "__attribute__((hot))\n"
        "extern int ksu_handle_execveat(int *fd, struct filename **filename_ptr,\n"
        "\t\t\t      void *argv, void *envp, int *flags);\n"
        "__attribute__((hot))\n"
        "extern int ksu_handle_post_execveat(int *fd,\n"
        "\t\t\t\t    struct filename **filename_ptr,\n"
        "\t\t\t\t    void *argv, void *envp, int *flags,\n"
        "\t\t\t\t    int *retval);\n"
        "#endif\n\n"
        "static int do_execveat_common(int fd, struct filename *filename,\n"
        "\t\t\t      struct user_arg_ptr argv,",
        "execve hook declarations",
    )
    exec_file = replace_once(
        exec_file,
        "\tif (IS_ERR(filename))\n\t\treturn PTR_ERR(filename);\n\n"
        "\t/*\n\t * We move the actual failure",
        "\tif (IS_ERR(filename))\n\t\treturn PTR_ERR(filename);\n\n"
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "\tksu_handle_execveat(&fd, &filename, &argv, &envp, &flags);\n"
        "#endif\n\t/*\n\t * We move the actual failure",
        "execve pre-hook",
    )
    exec_file = replace_once(
        exec_file,
        "out_ret:\n\tputname(filename);\n\treturn retval;\n}\n\nint kernel_execve",
        "out_ret:\n#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "\tksu_handle_post_execveat(&fd, &filename, &argv, &envp, &flags, &retval);\n"
        "#endif\n\tputname(filename);\n\treturn retval;\n}\n\nint kernel_execve",
        "execve post-hook",
    )

    open_file = replace_once(
        files["fs/open.c"],
        "SYSCALL_DEFINE3(faccessat, int, dfd, const char __user *, filename, int, mode)\n{\n"
        "\treturn do_faccessat(dfd, filename, mode, 0);\n}",
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "__attribute__((hot))\n"
        "extern int ksu_handle_faccessat(int *dfd, const char __user **filename_user,\n"
        "\t\t\t\tint *mode, int *flags);\n"
        "#endif\n\n"
        "SYSCALL_DEFINE3(faccessat, int, dfd, const char __user *, filename, int, mode)\n{\n"
        "#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "\tksu_handle_faccessat(&dfd, &filename, &mode, NULL);\n"
        "#endif\n\treturn do_faccessat(dfd, filename, mode, 0);\n}",
        "faccessat hook",
    )

    reboot = replace_once(
        files["kernel/reboot.c"],
        " */\nSYSCALL_DEFINE4(reboot,",
        " */\n#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "extern int ksu_handle_sys_reboot(int magic1, int magic2, unsigned int cmd,\n"
        "\t\t\t\t void __user **arg);\n"
        "#endif\n\nSYSCALL_DEFINE4(reboot,",
        "reboot hook declaration",
    )
    reboot = replace_once(
        reboot,
        "\tint ret = 0;\n\n\t/* We only trust the superuser with rebooting the system. */",
        "\tint ret = 0;\n\n#ifdef CONFIG_KSU_MANUAL_HOOK\n"
        "\tksu_handle_sys_reboot(magic1, magic2, cmd, &arg);\n"
        "#endif\n\t/* We only trust the superuser with rebooting the system. */",
        "reboot hook",
    )

    updated = {
        "fs/stat.c": stat,
        "fs/exec.c": exec_file,
        "fs/open.c": open_file,
        "kernel/reboot.c": reboot,
    }
    if args.check:
        print("BakaSU Linux 5.10 manual hook anchors validated.")
        return
    for relative, text in updated.items():
        (root / relative).write_text(text)
    print("Applied BakaSU Linux 5.10 manual hooks: stat, execve, faccessat, reboot.")


if __name__ == "__main__":
    main()
