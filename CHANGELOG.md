# Changelog

## v3.0.6 - Stock GKI support & workflow fixes (Dec.20 2026)

### New
- Added **NothingStock** GKI target (Android Common Kernel `android12-5.10-2026-04_r3`, `gki_defconfig`, AOSP clang `r416183b` / 12.0.5) for stock Nothing OS. Local verification against the stock `Pong_B4.1-260818-1726` kernel config and `vendor_boot` modules matched all exported symbol CRCs (including `__stack_chk_guard`).
- Reworked **NothingOSS** target to use the stock GKI build configuration (`gki_defconfig` only, no vendor fragments, AOSP clang 12, SUSFS `gki-android12-5.10`, Droidspaces enabled). Locally verified with NothingOSS `sm8475/b/mr` at 5.10.252 against the stock `Pong_B4.1-260818-1726` vendor modules: 0 CRC mismatches and global `__stack_chk_guard` present.
- Added **Droidspaces-OSS support** (`droidspaces_support`, default enabled; optional `droidspaces_ref`): applies the GKI kABI IPC/mqueue patches, Droidspaces namespace/IPC/network config fragments, and the 5.10 anonymous-device numbering fix. Verified on ACK/NothingStock: stock module CRCs remain unchanged (0 mismatches) with Droidspaces enabled. Set `droidspaces_support: false` to disable.
- Added `toolchain` input (`system` or `aosp-clang-r416183b`, validated against an allowlist), plus optional `bakasu_ref`, `anykernel3_ref`, and `bbg_ref` pinning inputs.
- Added build script syntax check, config option verification, missing-fragment failures, and global `__stack_chk_guard` assertion for AOSP clang stock builds.
- Pin GitHub-hosted builds to `ubuntu-24.04` (clang 18) while keeping the Forgejo runner on `ubuntu-latest`: `ubuntu-latest` moved to Ubuntu 26.04/clang 21 and its full-LTO kernel link exhausted memory and killed the hosted runner.
- Build warnings remain visible without failing older kernel trees under newer compilers (`KCFLAGS=-Wno-error`), and the AOSP clang toolchain is verified via extracted binary hashes because Gitiles archive checksums change on each request.
- Split checkout and artifact upload actions per server (GitHub uses current versions; Forgejo mirror uses `actions/checkout@v3` and a local composite action wrapping `actions/upload-artifact@v3`, since GitHub preflights every direct action reference in a job even when its step is skipped).
- GitHub jobs use `actions/checkout@v7` and `actions/upload-artifact@v7` (Node 24) to clear Node 20 deprecation annotations, and stage `kernel/out/.config` as `config.txt` before upload to avoid hidden-file warnings and missing-path annotations.

### Fixed
- Fixed GitHub Actions workflow parse failure caused by dynamic `uses: ${{ env.UPLOAD_ARTIFACT_ACTION }}`; uploads now use literal `actions/upload-artifact@v4` on GitHub and `@v3` on Forgejo.
- Fixed stock Nothing OS bootloops caused by vendor-config/GKI ABI mismatch and `CONFIG_STACKPROTECTOR_PER_TASK=y` removing `__stack_chk_guard`.
- Reduced workflow permissions to `contents: read`, made patch application fail correctly, fixed `/`-prefixed config fragment paths, and made per-target debug artifact names unique.
- Fixed `package_anykernel.sh` to resolve files relative to the script, reject empty images/zips, and remove stale output archives.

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