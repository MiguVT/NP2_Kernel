# AGENTS.md

Repo is **build automation only** for NP² Kernel (Nothing Phone 2 / sm8475, device `Pong`) with BakaSU + SUSFS. No kernel source is checked in; CI clones the upstream kernel at build time. Full usage docs live at https://bakasu.org (project: https://github.com/Baka-SU/BakaSU).

## Layout

- `.github/workflows/build.yml` — the actual reusable build pipeline (`workflow_dispatch` + `workflow_call`). Entry point for everything.
- `.github/workflows/build-all.yml` — manual matrix test of the three targets: `PongDevelopment16` (`Pong-Development/kernel_nothing_sm8475`, branch `16`, Android 16, SUSFS enabled), `PongDevelopment17` (same repo, branch `17`, Android 17, SUSFS enabled via a rebased patch + pre-patch dropping BakaSU manual hooks), and `NothingStock` (ACK `android12-5.10-2026-04_r3` GKI build for stock Nothing OS). Android 15 is intentionally not built. Add new targets here.
- `Scripts/build_kernel.sh` — defconfig merging + config fragment append + kernel `Image` build. Contracted via env: `KERNEL_DIR`, `DEFCONFIG` (space-separated; `/name` = kernel-root path, else `arch/arm64/configs/name`), `DEFCONFIG_FRAGS`, `SUSFS_SUPPORT`, `BBG_SUPPORT`, `DROIDSPACES_SUPPORT`, `DROIDSPACES_LIMITS_SUPPORT`, `MAKE_ARGS`. It auto-merges the repo-local Droidspaces fragments, verifies their requested options and `CONFIG_KSU_MANUAL_HOOK` when a base defconfig requests it, and rejects SUSFS plus manual-hook configs together.
- `Scripts/apply_droidspaces.sh` — applies the Droidspaces GKI kABI patches, the 5.10 anon-dev numbering patch, and the stock anon-dev neutralization for user-enabled mqueue/devtmpfs configs. Contracted via env: `KERNEL_DIR`, `DEFCONFIG`, `DEFCONFIG_FRAGS`, optional `DROIDSPACES_DIR` (default repo-root `Droidspaces-OSS`).
- `Scripts/package_anykernel.sh` — stages `Image`/`Image.gz` + `Scripts/anykernel.sh` in cloned `ANYKERNEL_DIR`; the workflow uploads that directory so the downloaded artifact zip is the flashable AnyKernel3 zip directly (no nested zip). Env: `KERNEL_DIR`, `ANYKERNEL_DIR`.
- `Scripts/anykernel.sh` — AnyKernel3 ramdisk script installed into the ZIP; device check is `Pong`, supported Android 13–17.
- `README.md` — user install/FAQ docs; do not confuse its manual-hook guide (for porting BakaSU to arbitrary kernels) with this repo's CI.

## Build pipeline behavior (non-obvious)

- Order in `build.yml`: clone kernel + AnyKernel3 → clone SUSFS at pinned commit → clone Droidspaces → run BakaSU `setup.sh` via curl at v1.0.0 → apply `extra_patches_dir` → apply SUSFS kernel patches → apply BBG → apply Droidspaces patches via `Scripts/apply_droidspaces.sh` → build → stage AnyKernel3. Order matters: BakaSU setup runs before SUSFS/BBG/external/Droidspaces patches.
- SUSFS copy/patch paths are hardcoded to `../susfs4ksu/kernel_patches/...` and `50_add_susfs_in_<susfs_branch>.patch`; branch input must match a supported pinned branch (see below). `susfs_patch_override` (repo-local path) replaces the pinned branch patch for kernels with conflicts; `PongDevelopment17` uses `patches/pong17-susfs/pre` in `extra_patches_dir` to drop branch 17's BakaSU manual hooks and `CONFIG_KSU_MANUAL_HOOK=y` before applying its rebased SUSFS patch.
- `extra_patches_dir` is **repo-local**; all `*.patch`/`*.diff` directly inside (maxdepth 1) are applied sorted with `patch -p1` inside the kernel tree. Missing dir fails the job.
- Constant per-build configs are appended in `build_kernel.sh`: `CONFIG_KSU=y`, plus `CONFIG_KSU_SUSFS=y` when `SUSFS_SUPPORT=true`, `CONFIG_BBG=y` when `BBG_SUPPORT=true`. Droidspaces options live only in `patches/droidspaces/*.fragment`; `build_kernel.sh` auto-merges them when `DROIDSPACES_SUPPORT=true` (and limits fragment only when `DROIDSPACES_LIMITS_SUPPORT=true`) and verifies them from the fragments. `BBG_SUPPORT` defaults off (may bootloop with BakaSU/SUSFS).
- `MAKE_ARGS` uses Clang/LLVM (`LLVM=1 LLVM_IAS=1`, `O=out`, arm64 cross). `scripts/setlocalversion` is patched to drop `-dirty`. Build parallelism is `nproc/2`.
- Workflow also runs on Forgejo (`git.miguvt.com`); it switches `upload-artifact` to v3 there. Don't hardcode v4.
- BakaSU is pinned to `v1.0.0` (tag commit `5a0e8dd`); SUSFS is fetched at the exact commit pinned per supported branch in `Clone SUSFS`. Supported `susfs_branch` values: `gki-android12-5.10` (`6f9968f`), `gki-android13-5.10` (`86dbc94`), `gki-android14-5.15` (`4a8bc82`), `gki-android14-6.1` (`a660a45`), `gki-android15-6.6` (`5391c3b`), `gki-android16-6.12` (`89d77f3`). Unsupported branches fail the build. Keep the Manager APK aligned with BakaSU v1.0.0. KPM support was dropped in v3.0.5 and must not be re-added.

## Verification

- No local test/lint suite. Minimum before committing script edits: `bash -n Scripts/*.sh` and YAML sanity for workflows.
- Real verification is running the `Build NP2 Kernel` workflow (GitHub Actions or Forgejo Actions); local builds require manually cloning the kernel, installing the toolchain deps listed in `build.yml`, and exporting the script env vars above.
- Kernel build failures produce `.rej`/`.config` artifacts automatically; keep those upload steps on failure.
- Known issue: builds bootloop on stock Nothing OS due to AVB verification (documented in README); don't treat it as a regression in this repo.

## Conventions

- Keep README build/install sections aligned with the workflows and `Scripts/` when inputs, defaults, or outputs change.
- Record user-visible/workflow changes in `CHANGELOG.md` under the current version.
- Default target branches used for releases: `main` is stable; other branches are testing.

## OpenCode workflow fit

- No project-local `opencode.json`/`.opencode/` exists; rely on the global agents and instructions as-is. No repo-specific agent override is justified for this small repo.
- `quick` is appropriate for README/CHANGELOG edits and isolated script tweaks. Changes to `.github/workflows/build.yml`, patch application logic, or kernel config handling are security-sensitive (kernel-level root, SUSFS/BBG, upstream `curl | bash` setup scripts): get `reviewer` review and real CI verification, not just `bash -n`.
- Never add secrets or credentials to workflows; runner-provided `GITHUB_TOKEN`/defaults only. Do not weaken TLS/verification or remove AVB/security docs.
