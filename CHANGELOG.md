# Changelog

This file tracks user-visible changes to Profiler X release packages. Standard and Optimized-Schedutil builds are published as separate GitHub Releases, with the relevant entry copied into each release's notes.

## V1

### Packages

- Added Android 15, Android 16, and Android 17 Cancunf installer ZIPs to the standard KernelSU-Next Profiler X V1 release.
- Integrated KernelSU-Next v3.5.0 into the kernel; the Manager APK remains a separate app.

### Installer and profile changes

- Added a read-only AOSP `bootloader_control` fallback for active-slot detection, with validation of the suffix, magic, version, slot count, and CRC32.
- Removed the userspace-only gate so the AnyKernel installer can run from recovery.
- Preserved the `cancunf` and Android-major-version guards.
- The standard profile retains the DragonHeart defconfig's `performance` governor default.

### Validation status

- ZIP integrity, script syntax, and synthetic slot-metadata checks passed during packaging.
- Physical-device boot and stability testing have not been performed.
- No experimental CPU overclock is included in V1.

## Optimized 0.1

### Packages and profile

- Published a separate optimized release with Android 15, Android 16, and Android 17 ZIP installers.
- Integrated KernelSU-Next v3.5.0 into the kernel; the Manager APK remains a separate app.
- Selected `schedutil` as the default CPU-frequency governor; the `performance` governor remains available.
- This profile changes the default governor only. It does not add CPU overclocking, voltage changes, extra frequency tables, or KernelSU modules.

### Validation status

- ZIP integrity, installer syntax, and synthetic slot-metadata checks passed during packaging.
- Physical-device boot and stability testing have not been performed.
- No experimental CPU overclock is included in this release.
