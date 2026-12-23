# Changelog

## v4.1.0 - SUSFS for PongDevelopment17 (Dec.23 2026)

### New
- Enabled **SUSFS** on **PongDevelopment17** (Android 17, kernel branch `17`, Linux 5.10.276), matching PongDevelopment16: `susfs_support: true`, `susfs_branch: gki-android12-5.10` (pinned SUSFS commit `6f9968f`), Droidspaces retained.
- Added `patches/pong17-susfs/pre/0001-pong17-drop-bakasu-manual-hooks.patch`: removes branch 17's pre-integrated BakaSU manual hooks and `CONFIG_KSU_MANUAL_HOOK=y` from `gki_defconfig`, allowing BakaSU's `KSU_SUSFS` hook method to be selected.
- Added `patches/pong17-susfs/50_add_susfs_in_gki-android12-5.10-pong17.patch`: rebased SUSFS patch resolving the two branch-17 conflicts (`fs/exec.c` manual-hook context and the 5.10.276 `vfs_statx` error-path change in `fs/stat.c`).
- Added `susfs_patch_override` workflow input (repo-local path) to replace the pinned SUSFS branch patch when a kernel needs a rebased patch.

### Fixed
- PongDevelopment17 now uses the same hook method/hiding stack as PongDevelopment16 (`KSU_SUSFS` + Droidspaces) instead of manual hooks with SUSFS disabled. `susfs_patch_override` is passed via step env and rejects absolute/`..` paths.

## v4.0.0 - Stock GKI support & workflow fixes (Dec.20 2026)

### New
- Reworked the build matrix around LineageOS-based ROMs and stock Nothing OS: added **PongDevelopment16** (`Pong-Development/kernel_nothing_sm8475` branch `16`, Android 16, SUSFS `gki-android12-5.10`) and **PongDevelopment17** (branch `17`, Android 17, BakaSU manual hooks with SUSFS off), kept **NothingStock** as the stock Nothing OS GKI target, and removed the standalone `LineageOS` and `NothingOSS` matrix entries. Android 15 is intentionally not built (EOL).
- Added **PongDevelopment** target for [Pong-Development/kernel_nothing_sm8475](https://github.com/Pong-Development/kernel_nothing_sm8475) branch `17`: `gki_defconfig` plus the ROM's vendor fragments (`vendor/waipio_GKI.config`, `vendor/nothing/waipio_GKI.config`, `vendor/debugfs.config`), system clang, BakaSU manual hooks, and Droidspaces enabled. SUSFS is disabled for this target because branch 17 already integrates BakaSU manual hooks and the pinned SUSFS patch conflicts with those hunks and newer 5.10.276 `fs/stat.c` fixes. `build_kernel.sh` now verifies `CONFIG_KSU_MANUAL_HOOK=y` survives `olddefconfig` when the base defconfig requests it and fails early if SUSFS is enabled at the same time.
- Added **NothingStock** GKI target (Android Common Kernel `android12-5.10-2026-04_r3`, `gki_defconfig`, AOSP clang `r416183b` / 12.0.5) for stock Nothing OS. Local verification against the stock `Pong_B4.1-260818-1726` kernel config and `vendor_boot` modules matched all exported symbol CRCs (including `__stack_chk_guard`).
- Reworked **NothingOSS** target to use the stock GKI build configuration (`gki_defconfig` only, no vendor fragments, AOSP clang 12, SUSFS `gki-android12-5.10`, Droidspaces enabled). Locally verified with NothingOSS `sm8475/b/mr` at 5.10.252 against the stock `Pong_B4.1-260818-1726` vendor modules: 0 CRC mismatches and global `__stack_chk_guard` present.
- Added **Droidspaces-OSS support** (`droidspaces_support`, default enabled; optional `droidspaces_ref`): applies the GKI kABI IPC/mqueue patches, Droidspaces namespace/IPC/network config fragments, and the 5.10 anonymous-device numbering fix. Verified on ACK/NothingStock: stock module CRCs remain unchanged (0 mismatches) with Droidspaces enabled. Set `droidspaces_support: false` to disable.
- Added `toolchain` input (`system` or `aosp-clang-r416183b`, validated against an allowlist), plus optional `bakasu_ref`, `anykernel3_ref`, and `bbg_ref` pinning inputs.
- Pinned **BakaSU to v1.0.0** (`5a0e8dd`) and locked each supported SUSFS branch (`gki-android12-5.10`, `gki-android13-5.10`, `gki-android14-5.15`, `gki-android14-6.1`, `gki-android15-6.6`, `gki-android16-6.12`) to the exact commit from BakaSU v1.0.0; unsupported `susfs_branch` values now fail. Documented the v1.0.0 arm64 Manager APK download link and the SUSFS branch/commit table.
- Added optional `droidspaces_limits_support` (default disabled) and `patches/droidspaces/droidspaces-limits.fragment` for `CONFIG_CFS_BANDWIDTH`/`CONFIG_CGROUP_PIDS` (`--cpus` and `--pids-limit`). Verified on ACK 5.10.252 that they break the GKI kABI (725 of 3,453 stock module symbols mismatch; 5,169 exported symbols changed); since the workflow builds only the kernel `Image`, the default stays off on every target (including LineageOS) to avoid bootloops unless all vendor modules are rebuilt. Documented the Linux 5.12+ requirement for owner-mapped bind mounts.
- Cleaned up workflow structure: match `workflow_call` input descriptions with `workflow_dispatch`, move Droidspaces patch/neutralization logic into `Scripts/apply_droidspaces.sh`, make Droidspaces config fragments the single source of truth (auto-merged by `build_kernel.sh`), pass `droidspaces_limits_support` explicitly in the matrix, mark scripts executable in git instead of a late chmod step, and align GitHub `.rej` artifact retention with Forgejo.
- Added build script syntax check, config option verification, missing-fragment failures, and global `__stack_chk_guard` assertion for AOSP clang stock builds.
- Pin GitHub-hosted builds to `ubuntu-24.04` (clang 18) while keeping the Forgejo runner on `ubuntu-latest`: `ubuntu-latest` moved to Ubuntu 26.04/clang 21 and its full-LTO kernel link exhausted memory and killed the hosted runner.
- Build warnings remain visible without failing older kernel trees under newer compilers (`KCFLAGS=-Wno-error`), and the AOSP clang toolchain is verified via extracted binary hashes because Gitiles archive checksums change on each request.
- Split checkout and artifact upload actions per server (GitHub uses current versions; Forgejo mirror uses `actions/checkout@v3` and a local composite action wrapping `actions/upload-artifact@v3`, since GitHub preflights every direct action reference in a job even when its step is skipped).
- GitHub jobs use `actions/checkout@v7` and `actions/upload-artifact@v7` (Node 24) to clear Node 20 deprecation annotations, and stage `kernel/out/.config` as `config.txt` before upload to avoid hidden-file warnings and missing-path annotations.

### Fixed
- Fixed AnyKernel3 installs on Android 17: bumped `supported.versions` from `13 - 16` to `13 - 17` so PongDevelopment17 zips are accepted on Android 17 ROMs such as crDroid 13.x.
- Aligned the manual `Build NP2 Kernel` workflow defaults with the current PongDevelopment17 target (Pong-Development kernel branch `17`, SUSFS off, `gki-android12-5.10`), replacing the removed standalone LineageOS `lineage-23.2` defaults.
- Fixed GitHub Actions workflow parse failure caused by dynamic `uses: ${{ env.UPLOAD_ARTIFACT_ACTION }}`; uploads now use literal `actions/upload-artifact@v4` on GitHub and `@v3` on Forgejo.
- Fixed stock Nothing OS bootloops caused by vendor-config/GKI ABI mismatch and `CONFIG_STACKPROTECTOR_PER_TASK=y` removing `__stack_chk_guard`.
- Reduced workflow permissions to `contents: read`, made patch application fail correctly, fixed `/`-prefixed config fragment paths, and made per-target debug artifact names unique.
- Fixed `package_anykernel.sh` to resolve files relative to the script and reject empty images.
- Changed AnyKernel3 artifact uploads to upload the staged `AnyKernel3` directory directly instead of a prebuilt zip, so the downloaded artifact zip is the flashable AnyKernel3 package with no nested zip.

## v3.0.5 - The architecture update (Jul.1 2026)

## New
- Better build all system on the workflow
- Improvements on anykernel3 script

## Changes
- Removed KPM Support (Dropped by BakaSU and the patching was tricky)

> Updates not listed here are because there wasn't changes on the workflow, only updated upstream.

## v3.0.4 - The BakaSU Improvement (May.1 2026)

### New
- Fully support KPM
- Made the workflow be able to build any GKI-based kernel, feel free to fork it for your own device/kernel. (Supports custom patches too in case your kernel requires themeeeeee, just put them in the `patches/your_device` folder and pass it to the workflow input)
- Added BaseBandGuard support, allowing to have root while preventing apps and modules touch critical files (Think it like an AppArmor for android).

### Fixed
- Root detection on some banking apps (e.g. Revolut) due to some manual hooks and configs.