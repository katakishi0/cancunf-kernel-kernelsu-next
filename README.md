# DragonHeart Cancunf Kernel with KernelSU-Next

Experimental kernel source and automated build pipeline for the Motorola moto g54 5G (`cancunf`). The project targets the community Android 16 device configuration and integrates KernelSU-Next as a built-in kernel feature. It is not an official Motorola or Lunaris release.

> **Experimental builds only.** The kernel and installer have not been boot-tested on a phone. Compatibility with the Lunaris build installed on any particular device is unknown. The workflow does not generate a `boot.img`: it needs a matching base image and verified boot-header and ramdisk data.

## Project status

| Item | Status |
|---|---|
| Device | Motorola moto g54 5G (`cancunf`) |
| Requested Android target | Android 16; community Cancunf device configuration |
| Kernel source branch | DragonHeart `android12-5.10` |
| Kernel source revision | `36e76c28ca905ea5d279300c5b7999cade83088e` |
| Kernel version | Linux `5.10.276` |
| KernelSU | KernelSU-Next `v3.5.0`, commit `11c5ff88ed5da6dde1ffef055335352a37c36ae6`, built in (`CONFIG_KSU=y`) |
| Hardware validation | Not performed; no phone was flashed or modified |
| Lunaris compatibility | Not verified against an installed ROM fingerprint or build ID |

The source branch name `android12-5.10` identifies the kernel source line. It does not mean that the requested ROM target is Android 12. Community Cancunf Lunaris AOSP 3.13 builds have been advertised for Android 16 QPR2/API 36.1, but the exact Lunaris build installed on a device must be checked separately.

## Source and integration

This repository contains the DragonHeart Cancunf kernel source at the revision listed above. KernelSU-Next's `kernel/` integration source is included under `drivers/kernelsu/` from its pinned commit. The integration adds the KernelSU Kconfig and driver build entries and enables the necessary options during the workflow build.

The workflow also pins these external inputs:

| Component | Revision |
|---|---|
| Android Clang r416183b (LineageOS prebuilt) | `54220fd601050b350b2af7adc913089ebf0e7aed` |
| Cancunf Android 16 module lists (YAAP device tree) | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` |
| Device-specific AnyKernel3 installer | `9edff93e6b126fbc9c42cab9b2199fb19b579d5d` |

These pins make the build inputs repeatable. They do not establish that those module lists or installer operations match every Lunaris release.

## What the build produces

A successful workflow stores build artifacts and, for release-triggering events, attaches these files to a GitHub Release:

- `Image.gz`, the compressed kernel image.
- `mt6855.dtb` and `dtbo.img`.
- A Cancunf-specific AnyKernel3 installer ZIP.
- The effective kernel configuration, `System.map`, selected module-load lists, build metadata, and SHA-256 checksums.

The device-specific AnyKernel3 installer writes the kernel to `boot`, processes `vendor_boot`, and updates `dtbo`. When included, it also replaces modules in `vendor_dlkm`. These operations are device- and ROM-sensitive. The generated ZIP has not been tested on hardware and is not represented as safe for an arbitrary Android 16 or Lunaris build.

### Why there is no `boot.img`

`Image.gz` is a kernel payload, not a complete Android `boot.img`. A correct boot image depends on the exact ROM's base image, header version, command line, offsets, compression, and ramdisk. This project does not contain a verified base `boot.img` for the Lunaris build installed on the target phone, so the workflow deliberately does not invent or publish one. A base image from the exact ROM build and a validated repacking process are prerequisites for adding this output.

## Automated builds and releases

GitHub Actions is configured in `.github/workflows/kernel.yml`:

- Every branch push and pull request runs the build and uploads a 30-day workflow artifact.
- Every successful push to `main` creates or updates a dated **nightly prerelease** with the output files.
- Pushing a `v*` tag runs a build and publishes a non-prerelease release under that tag.
- A manual workflow run can build and optionally publish a release.

Only a successful build reaches the release step. The repository workflow requires `contents: write` for its `GITHUB_TOKEN`; no personal access token or repository secret is needed for GitHub Releases.

### Run a build from the GitHub CLI

Authenticate with GitHub CLI, then run:

```sh
gh workflow run kernel.yml \
  --repo katakishi0/cancunf-kernel-kernelsu-next \
  --ref main \
  -f publish_release=true
```

To build without creating a release, use `-f publish_release=false`. Check the result with:

```sh
gh run list --repo katakishi0/cancunf-kernel-kernelsu-next --workflow kernel.yml
```

### Publish a versioned release

After reviewing a successful build, a maintainer can push a version tag:

```sh
git tag v1.0.0
git push origin v1.0.0
```

That tag triggers a build and a stable GitHub Release. The workflow does not automatically invent stable version numbers; normal pushes to `main` create prereleases.

## Build locally

Use a Linux x86-64 machine with adequate free disk space and memory. The workflow installs the required packages on Ubuntu 24.04. For a local setup, install the equivalents of `bc`, `bison`, `build-essential`, `cpio`, `curl`, `flex`, `git`, `kmod`, `libelf-dev`, `liblz4-tool`, `libncurses-dev`, `libssl-dev`, `lz4`, `python3`, `zip`, `xz-utils`, and the AArch64/ARM cross-binutils packages.

Run:

```sh
JOBS=2 bash scripts/build-release.sh
```

The script downloads the pinned Clang archive, configures `dragonheart_defconfig`, enables KernelSU and its kernel dependencies, builds the kernel, DTB/DTBO and modules, and assembles the AnyKernel3 ZIP. Outputs are written to `dist/`. Set `JOBS` according to available memory. The script exits on missing listed modules or failed build steps rather than silently omitting them.

The earlier experimental local build used native ARM64 Clang/LLD 14.0.6 because the available Android Clang 12 archive was x86-64. This repository's automated build instead uses the pinned Android Clang r416183b archive on an x86-64 runner, closer to the source project's declared toolchain. Those compiler environments are not identical.

## Safety and compatibility limits

No boot, stability, peripheral, KernelSU Manager, module ABI, or recovery test has been performed on a physical Moto G54. The build logs show compilation success only. A matching Android version number does not prove that kernel ABI, module list, partition layout, DTB/DTBO, or boot-header data match a specific ROM build.

Do not install an artifact solely because its filename contains `cancunf` or `Android 16`. Before any installation, verify the full ROM fingerprint and build ID, compare the device's partition layout and module ABI, and prepare a recovery path that is known to work for that exact device. No flashing is performed by this repository or its workflow.

## Licensing and attribution

The kernel source retains its upstream license files and copyright notices. KernelSU-Next and the AnyKernel3 installer retain their respective license files and notices. The device module lists are derived from the pinned YAAP Cancunf device tree. Review the licenses and notices in the source and in each packaged installer before redistribution. Build outputs are provided without warranty.

## References

- [DragonHeart Cancunf kernel source](https://github.com/cyberknight777/dragonheart_kernel_motorola_cancunf)
- [KernelSU-Next v3.5.0](https://github.com/KernelSU-Next/KernelSU-Next/releases/tag/v3.5.0)
- [YAAP Cancunf device tree](https://github.com/yaap/device_motorola_cancunf)
- [DragonHeart Cancunf AnyKernel3 installer](https://github.com/cyberknight777/anykernel3/tree/cancunf)
- [Motorola kernel source repository](https://github.com/MotorolaMobilityLLC/kernel-mtk)
