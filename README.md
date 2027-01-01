# Profiler X for Motorola moto g54 5G (cancunf)

Profiler X is an experimental Cancunf kernel build based on the DragonHeart Linux 5.10.276 source, with KernelSU-Next v3.5.0 built in. GitHub Actions produces separate Android 15, Android 16, and Android 17 build packages. This is an independent community project, not an official Motorola or Lunaris release.

> **Experimental only.** None of the builds has been boot-tested on hardware. A release's Android-version check is an installer guard, not proof that its kernel ABI, vendor image, module set, DTB/DTBO, or ramdisk matches a particular ROM. No phone is flashed or modified by this project. The workflow does not create `boot.img` because it has no verified base image from the exact target ROM.

## Project status

| Item | Status |
|---|---|
| Device | Motorola moto g54 5G (`cancunf`) |
| Android packages | Android 15, 16, and 17 variants built by a CI matrix |
| Kernel source | DragonHeart `android12-5.10`, Linux `5.10.276` |
| Kernel product name | Profiler X; source attribution to DragonHeart is retained |
| Root integration | KernelSU-Next `v3.5.0`, commit `11c5ff88ed5da6dde1ffef055335352a37c36ae6`, built in (`CONFIG_KSU=y`) |
| Lunaris compatibility | Not verified against a particular installed Lunaris build, fingerprint, vendor image, or module ABI |
| Hardware validation | Not performed |

The source branch name `android12-5.10` describes the kernel source line. It does not set the Android version of the ROM. Lunaris builds for this device have been advertised for Android 16, but the installed build must be identified independently. Android 15/16/17 labels in this repository do not claim that every ROM based on those Android releases is compatible.

## Android build profiles

The workflow builds one release package per Android target. Each kernel build gets a distinct `ProfilerX-Android<version>` kernel release string and installer version check. Its module-load lists are pinned to a Cancunf device-tree snapshot:

| Android target | YAAP Cancunf device-tree commit | Snapshot selection |
|---|---|---|
| 15 | `b35b995c6e44aecc0fd6da1b89e0903e150b381b` | `fifteen` |
| 16 | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` | `sixteen` |
| 17 | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` | `seventeen` |

At the time these pins were checked, the YAAP `sixteen` and `seventeen` branches pointed to the same commit, so their module lists are identical. This is the best pinned device-tree input located for those variants; it is not evidence that Android 16 and 17 Lunaris releases use the same vendor modules. The Android 15 list comes from a separate, older device-tree snapshot. A matching ROM-specific build and module ABI still need validation.

The pinned Cancunf AnyKernel3 source declares Android 17. During packaging, the build changes its `supported.versions` gate to the selected target and verifies that the installer still requires `cancunf`. The resulting installer therefore refuses other device codenames and other Android major versions. This reduces accidental cross-version installation; it does not validate any ROM-specific partition layout or guarantee safe installation.

The device-specific installer writes the kernel to `boot`, processes `vendor_boot`, updates `dtbo`, and, when the packaged payload is present, replaces the module contents in `vendor_dlkm`. These are sensitive partition operations. Do not install a build based only on its Android label.

## What each release contains

A successful Android-target build produces:

- `Image.gz`, the compressed kernel image, with a target-specific kernel release string.
- `mt6855.dtb` and `dtbo.img`.
- A Profiler X Cancunf AnyKernel3 ZIP whose installer checks both device codename and Android release.
- Kernel configuration, `System.map`, module-load lists, build metadata, and SHA-256 checksums.

There is intentionally no `boot.img`. `Image.gz` is only the kernel payload. A complete boot image requires the matching ROM's base image and verified header version, command line, offsets, compression, and ramdisk. The required Lunaris base image and validated repacking inputs are not available here.

## KernelSU-Next, BakaSU, and ReSukiSU

The current packages contain **KernelSU-Next only**. BakaSU is a separate KernelSU downstream; if “ReKiSu” meant ReSukiSU, do not treat it as an extra toggle or assume its manager APK works with the current KernelSU-Next integration.

A BakaSU build is technically possible as a separate kernel flavor, but this Cancunf tree is a non-GKI Linux 5.10 kernel. BakaSU's integration guide says the default tracepoint hook mode is guaranteed only for GKI 2.0 on 5.10+, while non-GKI kernels need the manual-hook integration and its kernel source patches. That changes the root implementation and requires separate integration, compilation, and validation; it is not enabled in these builds. See the [BakaSU build guide](https://bakasu.org/guide/build/) and [manual integration guide](https://bakasu.org/guide/manual-integrate/).

## Stability and performance policy

The existing device configuration already enables key facilities used by Android and KernelSU-Next, including Kprobes, Kretprobes, loadable modules, module versioning, Binder, OverlayFS, FUSE, PSI, and ZRAM. This project does not add speculative scheduler, voltage, thermal, or frequency tweaks: without measurements on representative hardware, such changes can reduce stability, battery life, or peripheral compatibility. Device-specific tuning should be introduced one change at a time and kept only after testing against a baseline.

## Pinned build inputs

| Component | Revision |
|---|---|
| DragonHeart Cancunf source | `36e76c28ca905ea5d279300c5b7999cade83088e` |
| KernelSU-Next | `11c5ff88ed5da6dde1ffef055335352a37c36ae6` (`v3.5.0`) |
| Android Clang r416183b | `54220fd601050b350b2af7adc913089ebf0e7aed` |
| YAAP Cancunf Android 15 module lists | `b35b995c6e44aecc0fd6da1b89e0903e150b381b` |
| YAAP Cancunf Android 16/17 module lists | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` |
| Cancunf AnyKernel3 installer base | `9edff93e6b126fbc9c42cab9b2199fb19b579d5d` |

Pins make the inputs repeatable; they do not prove compatibility with every ROM build. The source branch contains the upstream license files and notices.

## Automated builds and releases

GitHub Actions is configured in `.github/workflows/kernel.yml`:

- Every branch push and pull request runs three build jobs, one each for Android 15, 16, and 17.
- Every successful push to `main` publishes three separate nightly prereleases, each with its own Android-version gate and assets.
- Pushing a `v*` tag builds and publishes one stable release per Android target.
- A manual workflow run can build all three targets and optionally publish them.

Only a successful build reaches the release step. The workflow uses the repository `GITHUB_TOKEN` with `contents: write` permission.

### Run builds from GitHub CLI

```sh
gh workflow run kernel.yml \
  --repo katakishi0/cancunf-kernel-kernelsu-next \
  --ref main \
  -f publish_release=true
```

Use `-f publish_release=false` to build without publishing. Check runs with:

```sh
gh run list --repo katakishi0/cancunf-kernel-kernelsu-next --workflow kernel.yml
```

Stable tag builds create target-specific release tags such as `v1.0.0-android15`, `v1.0.0-android16`, and `v1.0.0-android17`.

## Build locally

Use Linux x86-64 with sufficient memory and free disk space. Install the equivalents of `bc`, `bison`, `build-essential`, `cpio`, `curl`, `flex`, `git`, `kmod`, `libelf-dev`, `liblz4-tool`, `libncurses-dev`, `libssl-dev`, `lz4`, `python3`, `zip`, `xz-utils`, and AArch64/ARM cross-binutils.

Select one variant with `ANDROID_TARGET_VERSION`:

```sh
ANDROID_TARGET_VERSION=16 JOBS=2 bash scripts/build-release.sh
```

The value must be `15`, `16`, or `17`. Outputs are written to `dist/`. The script exits on missing module-list entries or failed build steps rather than silently omitting them.

## Safety and compatibility limits

Compilation is not a boot, stability, peripheral, root-manager, module-ABI, or recovery test. A matching Android major version does not establish that the ROM's vendor modules, partition layout, DTB/DTBO, kernel ABI, or boot headers match this build. The AnyKernel3 ZIP is experimental and has not been tested on hardware.

Before any eventual installation, identify the exact ROM fingerprint/build ID and firmware base, compare module ABI and partition layout, and ensure a recovery path known to work for that exact device. No flashing or phone changes are performed by this repository or its workflows.

## References

- [DragonHeart Cancunf kernel source](https://github.com/cyberknight777/dragonheart_kernel_motorola_cancunf)
- [KernelSU-Next v3.5.0](https://github.com/KernelSU-Next/KernelSU-Next/releases/tag/v3.5.0)
- [YAAP Cancunf device tree](https://github.com/yaap/device_motorola_cancunf)
- [DragonHeart Cancunf AnyKernel3 installer](https://github.com/cyberknight777/anykernel3/tree/cancunf)
- [BakaSU build guide](https://bakasu.org/guide/build/)
- [Motorola kernel source repository](https://github.com/MotorolaMobilityLLC/kernel-mtk)
