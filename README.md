# Profiler X for Motorola moto g54 5G (`cancunf`)

Profiler X is an independent community kernel project based on the DragonHeart Linux 5.10.276 Cancunf source. It builds Android 15, 16, and 17 AnyKernel3 ZIPs. The project is not an official Motorola, Lunaris, KernelSU-Next, or BakaSU release.

## Release lines

Successful pushes to `main` build six KernelSU-Next ZIPs and publish **two separate GitHub Releases**:

- **Profiler X V1**, **V2**, and onward: the standard profile, Android 15/16/17.
- **Profiler X 0.1 Optimized**, **0.2 Optimized**, and onward: the separate optimized profile, Android 15/16/17.

Each release contains only its own three ZIP installers. The Optimized profile selects `schedutil` as the default governor; it does not add overclocking, voltage changes, modules, or new frequency tables. See [CHANGELOG.md](CHANGELOG.md) for stable release history.

The experimental **BakaSU** build is a separate, manually dispatched CI workflow. It produces three temporary GitHub Actions artifacts (Android 15/16/17), not a GitHub Release, and is never mixed into either stable release line.

## Build overview

| Item | Details |
|---|---|
| Device | Motorola moto g54 5G (`cancunf`) |
| Kernel source | DragonHeart `android12-5.10`, Linux `5.10.276` |
| Android targets | 15, 16, and 17 |
| Stable root integration | KernelSU-Next v3.5.0, built into the kernel (`CONFIG_KSU=y`) |
| Experimental root integration | BakaSU v1.0.0, built into the kernel; replaces KernelSU-Next in that build |
| Installer | Device- and Android-version-guarded Cancunf AnyKernel3 package |
| Build validation | CI compilation and package checks; hardware/ROM-specific boot validation is not claimed |

The source branch name `android12-5.10` identifies the kernel source line, not the Android version of the installed ROM. The Android number in a ZIP is an installer guard, not proof that the kernel ABI, vendor modules, DTB/DTBO, ramdisk, or partition layout match a particular ROM.

## KernelSU-Next stable profiles

Both stable profiles use the same kernel source and built-in KernelSU-Next v3.5.0 integration. Their only intended configuration difference is the default CPU-frequency governor.

| Profile | Root implementation | Default governor | ZIP suffix |
|---|---|---|---|
| Standard | KernelSU-Next v3.5.0 | DragonHeart defconfig default (`performance`) | `KernelSU` |
| Optimized | KernelSU-Next v3.5.0 | `schedutil` (`performance` remains available) | `Optimized-Schedutil` |

The kernel includes the root implementation, not its Android Manager app. Install the Manager APK separately. The project recommends the standard KernelSU-Next v3.5.0 Manager from the [official v3.5.0 release](https://github.com/KernelSU-Next/KernelSU-Next/releases/tag/v3.5.0): [`KernelSU_Next_v3.5.0_33808-release.apk`](https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v3.5.0/KernelSU_Next_v3.5.0_33808-release.apk). The same upstream release also provides a separate spoofed APK; this project does not recommend it.

## Experimental BakaSU multi-manager variant

BakaSU is integrated into the kernel source for this variant; it is **not a KernelSU module**. It replaces KernelSU-Next as the active root implementation. Do not install it as though it were a second, simultaneous kernel driver.

The build pins [BakaSU v1.0.0](https://github.com/Baka-SU/BakaSU/releases/tag/v1.0.0) and enables `CONFIG_KSU_MULTI_MANAGER_SUPPORT`. The upstream BakaSU manager documentation lists the BakaSU Manager, official KernelSU Manager, and KOWSU Manager signatures among the built-in recognized managers. Therefore, the upstream multi-manager configuration includes support for the **official KernelSU Manager**; the Manager APK is still a separate installation.

BakaSU describes itself as formerly ReSukiSU, but that project history does **not** guarantee that every old ReSukiSU or third-party Manager APK will work automatically with this pinned BakaSU build. BakaSU Manager can configure an additional trusted Manager signature, subject to BakaSU's supported signature rules. Trusting extra Managers expands the attack surface; only add a Manager you trust.

Cancunf is a non-GKI Linux 5.10 device. BakaSU's Tracepoint hook is not the documented guaranteed path for this non-GKI target, so the build selects `CONFIG_KSU_MANUAL_HOOK` and applies the required source hooks for stat, execve, faccessat, and reboot. The hook patch is deliberately pinned to the Cancunf Linux 5.10 source layout; it fails rather than silently applying to an unrecognized layout. Automatic setuid, initrc-read, and input hooks are also enabled in the BakaSU configuration.

This variant is built only with the standard governor profile. It does not alter CPU voltage/frequency tables and is not an overclock build.

## Installer and device safeguards

The AnyKernel3 package checks for `cancunf` and the selected Android major version. It tries standard slot properties, bootconfig, and `bootctl`; if those are unavailable, it reads the AOSP `bootloader_control` record in `misc` and accepts `_a` or `_b` only after validating its magic, version, slot count, and CRC32. The fallback is read-only: it does not write `misc`, guess a slot, or flash both slots. Installation stops if the active slot cannot be determined.

The installer supports execution from recovery. It may update `boot`, process `vendor_boot`, update `dtbo`, and replace the packaged `vendor_dlkm` modules. A matching device name and Android version alone do not establish that the ROM's partition map, kernel ABI, DTB/DTBO, ramdisk, or vendor modules match. Confirm the exact ROM and firmware base and keep a device-appropriate recovery path before installation.

## Android target inputs

Module-load lists are pinned to YAAP Cancunf device-tree snapshots:

| Android target | Device-tree commit | Snapshot label |
|---|---|---|
| 15 | `550bd6eab6803d9abe7b8bbea66c20a381a6220b` | `fifteen` |
| 16 | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` | `sixteen` |
| 17 | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` | `seventeen` |

The Android 16 and 17 pins were identical when checked. This is not evidence that their Lunaris vendor modules are interchangeable. Android 15 uses a separate, older device-tree snapshot.

## GitHub Actions, cache, and dispatch

The workflow is `.github/workflows/kernel.yml`.

- Pull requests build the six stable target/profile combinations and retain ZIP artifacts; they do not publish releases.
- Pushes to `main` build the six combinations and publish the standard and Optimized release lines separately.
- The workflow caches the pinned Clang toolchain and uses `ccache`, with separate ccache keys per root implementation, Android target, and profile.
- Manual dispatch skips the stable matrix and the stable publisher. Select `build_bakasu=true` to build only the three separate BakaSU standard-profile artifacts.
- BakaSU artifacts are retained by GitHub Actions for 30 days. They are not automatically converted to a release.

Run the BakaSU matrix from GitHub CLI:

```sh
gh workflow run kernel.yml \
  --repo katakishi0/cancunf-kernel-kernelsu-next \
  --ref main \
  -f build_bakasu=true
```

List workflow runs and artifacts:

```sh
gh run list --repo katakishi0/cancunf-kernel-kernelsu-next --workflow kernel.yml
```

## Build locally

Use Linux x86-64, adequate memory and disk space, the workflow dependencies, and the pinned Clang r416183b toolchain. Build one Android target at a time:

```sh
ANDROID_TARGET_VERSION=16 BUILD_PROFILE=standard JOBS=2 bash scripts/build-release.sh
ANDROID_TARGET_VERSION=16 BUILD_PROFILE=optimized JOBS=2 bash scripts/build-release.sh
ROOT_IMPL=bakasu ANDROID_TARGET_VERSION=16 BUILD_PROFILE=standard JOBS=2 bash scripts/build-release.sh
```

`ANDROID_TARGET_VERSION` must be `15`, `16`, or `17`. `BUILD_PROFILE` must be `standard` or `optimized`; BakaSU currently supports only `standard`. Set `USE_CCACHE=1` to enable local ccache. Outputs are written to `dist/`.

## Overclock status

No experimental overclock ZIP is included or published. The available device-tree and LK evidence establishes nominal A55/A78 operating points, but no CPU frequency/voltage pair above the nominal limits has been verified in the MT6855 hardware LUT. Raising a software clock ceiling alone would not constitute a validated overclock. The experimental build remains blocked until a real additional frequency/voltage point and its stability/safety can be established.

## Pinned build inputs

| Component | Revision |
|---|---|
| DragonHeart Cancunf kernel source | `36e76c28ca905ea5d279300c5b7999cade83088e` |
| KernelSU-Next stable integration | `11c5ff88ed5da6dde1ffef055335352a37c36ae6` (`v3.5.0`) |
| BakaSU experimental integration | `5a0e8dd6cbfe62690d8060a3c3e98d35fe686eac` (`v1.0.0`) |
| Android Clang r416183b | `54220fd601050b350b2af7adc913089ebf0e7aed` |
| YAAP Cancunf Android 15 module lists | `550bd6eab6803d9abe7b8bbea66c20a381a6220b` |
| YAAP Cancunf Android 16/17 module lists | `43c34e1934bb2e02337f9c41a9f040b14837ecb4` |
| Cancunf AnyKernel3 installer base | `9edff93e6b126fbc9c42cab9b2199fb19b579d5d` |

## References

- [DragonHeart Cancunf kernel source](https://github.com/cyberknight777/dragonheart_kernel_motorola_cancunf)
- [KernelSU-Next v3.5.0 release](https://github.com/KernelSU-Next/KernelSU-Next/releases/tag/v3.5.0)
- [KernelSU-Next documentation](https://github.com/KernelSU-Next/KernelSU-Next)
- [BakaSU v1.0.0 release](https://github.com/Baka-SU/BakaSU/releases/tag/v1.0.0)
- [BakaSU build guide](https://bakasu.org/guide/build/)
- [BakaSU manual integration guide](https://bakasu.org/guide/manual-integrate)
- [BakaSU Manager compatibility guide](https://bakasu.org/pt_BR/difference-with-kernelsu/manager-management)
- [ReSukiSU](https://resukisu.org/)
- [YAAP Cancunf device tree](https://github.com/yaap/device_motorola_cancunf)
- [DragonHeart Cancunf AnyKernel3 installer](https://github.com/cyberknight777/anykernel3/tree/cancunf)
- [Linux Operating Performance Points documentation](https://docs.kernel.org/power/opp.html)
- [Motorola kernel source repository](https://github.com/MotorolaMobilityLLC/kernel-mtk)
