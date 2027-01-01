# Changelog

This file tracks user-visible changes to Profiler X release packages. The GitHub Release notes include the relevant entry for each release.

## V1

### Packages

- Added Android 15, Android 16, and Android 17 Cancunf installer ZIPs.
- Added two profiles for each Android target: the standard KernelSU-Next build and the Optimized-Schedutil build.
- Integrated KernelSU-Next v3.5.0 into the kernel; the Manager APK remains a separate app.

### Installer and profile changes

- Added a read-only AOSP `bootloader_control` fallback for active-slot detection, with validation of the suffix, magic, version, slot count, and CRC32.
- Removed the userspace-only gate so the AnyKernel installer can run from recovery.
- Preserved the `cancunf` and Android-major-version guards.
- Set `schedutil` as the default governor only in the Optimized-Schedutil profile; the standard profile retains the DragonHeart defconfig default.

### Validation status

- ZIP integrity, script syntax, and synthetic slot-metadata checks passed during packaging.
- Physical-device boot and stability testing have not been performed.
- No experimental CPU overclock is included in V1.
