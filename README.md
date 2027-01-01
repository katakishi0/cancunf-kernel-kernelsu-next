# Profiler X for Motorola moto g54 5G (`cancunf`)

Profiler X is an independent community kernel project based on the DragonHeart Linux 5.10.276 Cancunf source. It builds Android 15, 16, and 17 installer packages with KernelSU-Next v3.5.0 integrated into the kernel. This project is not an official Motorola or Lunaris release.

## Releases at a glance

Each successful release on `main` publishes **two separate GitHub Releases**. The standard release is named **Profiler X V1**, **Profiler X V2**, and so on; the optimized line is named **Profiler X 0.1 Optimized**, **Profiler X 0.2 Optimized**, and so on. Each release contains only its own three installer ZIPs for Android 15, 16, and 17. Only ZIP files are attached; build intermediates and raw images are not published.

See [CHANGELOG.md](CHANGELOG.md) for the project history. Release notes repeat the version-specific changelog and list SHA-256 digests for the ZIP assets.

## Project status

| Item | Status |
|---|---|
| Device target | Motorola moto g54 5G (`cancunf`) |
| Android build targets | 15, 16, and 17 |
| Build profiles | Standard KernelSU-Next; Optimized-Schedutil, published separately |
| Kernel source | DragonHeart `android12-5.10`, Linux `5.10.276` |
| Root integration | KernelSU-Next v3.5.0, built in (`CONFIG_KSU=y`) |
| ROM-specific validation | Not verified for a specific Lunaris fingerprint, vendor image, or module ABI |

The branch label `android12-5.10` refers to the kernel source line, not the Android version of the installed ROM. The Android number in a ZIP is an installer guard and does not establish compatibility with every ROM based on that Android release.

## Build profiles

The two profiles share the same kernel source, device support, and built-in KernelSU-Next v3.5.0 integration. The difference is limited to the default CPU-frequency governor.

| Profile | KernelSU | Default governor | What changes |
|---|---|---|---|
| **KernelSU** (`ProfilerX-Android<version>-KernelSU.zip`) | KernelSU-Next v3.5.0 built in | Preserves the DragonHeart defconfig default: `performance` | Baseline profile; does not apply the optimized governor selection. |
| **Optimized-Schedutil** (`ProfilerX-Android<version>-Optimized-Schedutil.zip`) | Same KernelSU-Next v3.5.0 | `schedutil` | Selects Schedutil by default; the performance governor remains compiled and available. |

The optimized profile does **not** add CPU overclocking, voltage changes, KernelSU modules, or extra frequency tables. The separate experimental overclock work is not included in these releases.

## KernelSU-Next and Manager

The kernel contains **KernelSU-Next v3.5.0** as a built-in kernel feature. It does not contain the Manager APK, and the installer ZIP does not install an Android app.

Use the standard **KernelSU-Next v3.5.0 Manager** from the official [v3.5.0 release](https://github.com/KernelSU-Next/KernelSU-Next/releases/tag/v3.5.0): [`KernelSU_Next_v3.5.0_33808-release.apk`](https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v3.5.0/KernelSU_Next_v3.5.0_33808-release.apk). The same release also contains a separate “spoofed” APK; this project recommends the standard APK, not the spoofed variant. KernelSU-Next is the only root implementation enabled here; BakaSU and ReSukiSU are not included.

The upstream KernelSU-Next compatibility table includes Linux kernels from 4.4 through 6.18. That broad project-level range is not a device-specific compatibility guarantee for every ROM or Manager version.

## Device installer and slot handling

The AnyKernel3 installer is restricted to `cancunf` and the selected Android major version. It tries the usual boot properties, bootconfig, and `bootctl` sources first. If those are unavailable, it reads the AOSP `bootloader_control` record in `misc` and accepts `_a` or `_b` only when its magic, version, slot count, and CRC32 validate. The fallback is read-only: it does not write `misc`, guess a slot, or flash both slots. Installation stops if no valid active slot can be determined.

The installer also permits execution from recovery. It can update `boot`, process `vendor_boot`, update `dtbo`, and replace the packaged `vendor_dlkm` module payload. These are sensitive partition operations; an Android-version match alone is not enough to establish that a ROM's partition layout and modules match the build.

## Android target inputs

Module-load lists are pinned to Cancunf device-tree snapshots:

| Android target | YAAP Cancunf device-tree commit | Snapshot |
|---|---|---|
| 15 | `550bd6eab6803d9abe7b8bbea66c20a381a6220b` | `fifteen` |
| 16 | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` | `sixteen` |
| 17 | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` | `seventeen` |

The Android 16 and 17 pins were identical when checked. This does not prove that their Lunaris vendor modules are interchangeable. The Android 15 module list comes from a separate, older device-tree snapshot.

## Automated builds and release naming

GitHub Actions is defined in `.github/workflows/kernel.yml`:

- The build matrix covers Android 15, 16, and 17 in both profiles (six ZIPs total).
- Pull requests build and retain only the ZIP artifacts; they do not create a GitHub Release.
- A successful `main` build publishes two separate pre-releases: a standard KernelSU-Next release and an Optimized-Schedutil release.
- Standard tags use `profilerx-v1`, `profilerx-v2`, and onward. Optimized tags use `profilerx-optimized-v0.1`, `profilerx-optimized-v0.2`, and onward. Older `nightly-*` tags are not used for either sequence.
- Each GitHub Release contains exactly three ZIP installers for its own profile. SHA-256 digests appear in that release's notes rather than as extra assets.

### Run a build from GitHub CLI

```sh
gh workflow run kernel.yml \
  --repo katakishi0/cancunf-kernel-kernelsu-next \
  --ref main
```

Check the build and release jobs with:

```sh
gh run list --repo katakishi0/cancunf-kernel-kernelsu-next --workflow kernel.yml
```

## Build locally

Use Linux x86-64, sufficient memory and disk space, the dependencies installed by the workflow, and the pinned Clang r416183b toolchain. Build one target/profile at a time:

```sh
ANDROID_TARGET_VERSION=16 BUILD_PROFILE=standard JOBS=2 bash scripts/build-release.sh
ANDROID_TARGET_VERSION=16 BUILD_PROFILE=optimized JOBS=2 bash scripts/build-release.sh
```

`ANDROID_TARGET_VERSION` must be `15`, `16`, or `17`. `BUILD_PROFILE` must be `standard` or `optimized`. Outputs are written to `dist/`; the build exits on missing module-list entries or failed build steps.

## Compatibility boundaries

The device and Android checks reduce accidental cross-target installation, but they do not validate a specific ROM's kernel ABI, vendor modules, partition map, DTB/DTBO, or boot header. Builds have not been boot-tested on physical hardware. Confirm the exact ROM fingerprint and firmware base and keep a recovery path suitable for the device before installing.
The `cancunf` and Android-version checks are installer safeguards, not a substitute for verifying a ROM's kernel ABI, vendor modules, partition layout, DTB/DTBO, and ramdisk. Check the exact ROM fingerprint and firmware base before installation.

The experimental overclock profile is separate and will not be published until the MT6855 frequency/voltage path and device-specific validation requirements are resolved.

## Pinned build inputs

| Component | Revision |
|---|---|
| DragonHeart Cancunf source | `36e76c28ca905ea5d279300c5b7999cade83088e` |
| KernelSU-Next | `11c5ff88ed5da6dde1ffef055335352a37c36ae6` (`v3.5.0`) |
| Android Clang r416183b | `54220fd601050b350b2af7adc913089ebf0e7aed` |
| YAAP Cancunf Android 15 module lists | `550bd6eab6803d9abe7b8bbea66c20a381a6220b` |
| YAAP Cancunf Android 16/17 module lists | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` |
| Cancunf AnyKernel3 installer base | `9edff93e6b126fbc9c42cab9b2199fb19b579d5d` |

## References

- [DragonHeart Cancunf kernel source](https://github.com/cyberknight777/dragonheart_kernel_motorola_cancunf)
- [KernelSU-Next v3.5.0 release](https://github.com/KernelSU-Next/KernelSU-Next/releases/tag/v3.5.0)
- [KernelSU-Next compatibility and installation documentation](https://github.com/KernelSU-Next/KernelSU-Next)
- [YAAP Cancunf device tree](https://github.com/yaap/device_motorola_cancunf)
- [DragonHeart Cancunf AnyKernel3 installer](https://github.com/cyberknight777/anykernel3/tree/cancunf)
- [Linux Operating Performance Points documentation](https://docs.kernel.org/power/opp.html)
- [BakaSU build guide](https://bakasu.org/guide/build/)
- [Motorola kernel source repository](https://github.com/MotorolaMobilityLLC/kernel-mtk)
