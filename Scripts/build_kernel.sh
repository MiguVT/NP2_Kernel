#!/usr/bin/env bash
set -euo pipefail

: "${KERNEL_DIR:?KERNEL_DIR is required}"
: "${MAKE_ARGS:?MAKE_ARGS is required}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${KERNEL_DIR}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

SUSFS_SUPPORT="${SUSFS_SUPPORT:-false}"
BBG_SUPPORT="${BBG_SUPPORT:-false}"
DROIDSPACES_SUPPORT="${DROIDSPACES_SUPPORT:-false}"
DROIDSPACES_LIMITS_SUPPORT="${DROIDSPACES_LIMITS_SUPPORT:-false}"

if [ "${DROIDSPACES_LIMITS_SUPPORT}" = "true" ] && [ "${DROIDSPACES_SUPPORT}" != "true" ]; then
  die "DROIDSPACES_LIMITS_SUPPORT=true requires DROIDSPACES_SUPPORT=true"
fi

defconfig_targets=()
defconfig_paths=()
if [ -n "${DEFCONFIG:-}" ]; then
  for def in ${DEFCONFIG}; do
    case "${def}" in
      /*) def_path="${def#/}" ;;
      *)
        if [ -f "arch/arm64/configs/${def}" ]; then
          def_path="arch/arm64/configs/${def}"
        elif [ -f "${def}" ]; then
          def_path="${def}"
        else
          die "Defconfig path not found: ${def}"
        fi
        ;;
    esac

    if [ ! -f "${def_path}" ]; then
      die "Defconfig path not found: ${def_path}"
    fi

    def_target="$(basename "${def_path}")"
    if [ "${def_path}" != "arch/arm64/configs/${def_target}" ]; then
      cp "${def_path}" "arch/arm64/configs/${def_target}"
    fi

    defconfig_targets+=("${def_target}")
    defconfig_paths+=("arch/arm64/configs/${def_target}")
  done
fi

if [ "${#defconfig_targets[@]}" -lt 1 ]; then
  die "No defconfig provided (set DEFCONFIG)"
fi

frags=()
if [ -n "${DEFCONFIG_FRAGS:-}" ]; then
  for frag in ${DEFCONFIG_FRAGS}; do
    case "${frag}" in
      /*) frag_path="${frag#/}" ;;
      *)
        if [ -f "${frag}" ]; then
          frag_path="${frag}"
        elif [ -f "arch/arm64/configs/${frag}" ]; then
          frag_path="arch/arm64/configs/${frag}"
        else
          die "Defconfig fragment not found: ${frag}"
        fi
        ;;
    esac

    if [ ! -f "${frag_path}" ]; then
      die "Defconfig fragment not found: ${frag_path}"
    fi
    frags+=("${frag_path}")
  done
fi

droidspaces_frags=()
if [ "${DROIDSPACES_SUPPORT}" = "true" ]; then
  for frag in \
    "${REPO_ROOT}/patches/droidspaces/droidspaces_defconfig.fragment" \
    "${REPO_ROOT}/patches/droidspaces/droidspaces-ipc.fragment"; do
    [ -f "${frag}" ] || die "Droidspaces fragment not found: ${frag}"
    droidspaces_frags+=("${frag}")
  done
  if [ "${DROIDSPACES_LIMITS_SUPPORT}" = "true" ]; then
    frag="${REPO_ROOT}/patches/droidspaces/droidspaces-limits.fragment"
    [ -f "${frag}" ] || die "Droidspaces fragment not found: ${frag}"
    droidspaces_frags+=("${frag}")
  fi
fi

make ${MAKE_ARGS} "${defconfig_targets[0]}"

merge_frags=()
if [ "${#defconfig_paths[@]}" -gt 1 ]; then
  merge_frags+=("${defconfig_paths[@]:1}")
fi
if [ "${#frags[@]}" -gt 0 ]; then
  merge_frags+=("${frags[@]}")
fi
if [ "${#droidspaces_frags[@]}" -gt 0 ]; then
  merge_frags+=("${droidspaces_frags[@]}")
fi

if [ "${#merge_frags[@]}" -gt 0 ]; then
  if [ ! -x "scripts/kconfig/merge_config.sh" ]; then
    die "scripts/kconfig/merge_config.sh not found or not executable"
  fi
  scripts/kconfig/merge_config.sh -m -O out out/.config "${merge_frags[@]}"
fi

if [ ! -x "scripts/config" ]; then
  die "scripts/config not found or not executable"
fi

requested_configs=("CONFIG_KSU=y")
scripts/config --file out/.config --enable KSU

# Keep BakaSU manual hooks when the base defconfig requests them (e.g. kernels
# with pre-integrated hooks); they are a Kconfig choice mutually exclusive with
# KSU_SUSFS, so fail early instead of silently dropping the hook selection.
manual_hook_requested=false
for defcfg in "${defconfig_paths[@]}"; do
  if grep -Fqx "CONFIG_KSU_MANUAL_HOOK=y" "${defcfg}"; then
    manual_hook_requested=true
    break
  fi
done
if [ "${manual_hook_requested}" = "true" ]; then
  if [ "${SUSFS_SUPPORT}" = "true" ]; then
    die "SUSFS_SUPPORT=true conflicts with CONFIG_KSU_MANUAL_HOOK=y in the base defconfig"
  fi
  scripts/config --file out/.config --enable KSU_MANUAL_HOOK
  requested_configs+=("CONFIG_KSU_MANUAL_HOOK=y")
fi

if [ "${SUSFS_SUPPORT}" = "true" ]; then
  scripts/config --file out/.config --enable KSU_SUSFS
  requested_configs+=("CONFIG_KSU_SUSFS=y")
fi

if [ "${BBG_SUPPORT}" = "true" ]; then
  scripts/config --file out/.config --enable BBG
  requested_configs+=("CONFIG_BBG=y")
fi

if [ "${DROIDSPACES_LIMITS_SUPPORT}" = "true" ]; then
  echo "WARNING: Droidspaces CPU/PID limits enabled (CONFIG_CFS_BANDWIDTH/CONFIG_CGROUP_PIDS); this changes the GKI kABI and requires every vendor module to be rebuilt with the same config or the device will bootloop" >&2
fi

# Verify every option declared by the merged Droidspaces fragments so the
# fragments remain the single source of truth.
for frag in "${droidspaces_frags[@]}"; do
  while IFS= read -r line || [ -n "${line}" ]; do
    if [[ "${line}" =~ ^CONFIG_[A-Za-z0-9_]+=y$ ]]; then
      requested_configs+=("${line}")
    fi
  done < "${frag}"
done

make ${MAKE_ARGS} olddefconfig

require_config() {
  local expected="$1"
  if ! grep -Fqx "${expected}" out/.config; then
    echo "Requested configuration options:" >&2
    printf '  %s\n' "${requested_configs[@]}" >&2
    die "Required config not set after olddefconfig: ${expected}"
  fi
}

for requested in "${requested_configs[@]}"; do
  require_config "${requested}"
done

if [ -f scripts/setlocalversion ]; then
  sed -i 's/-dirty//g' scripts/setlocalversion
fi

if [ -n "${BUILD_JOBS:-}" ]; then
  JOBS="${BUILD_JOBS}"
else
  JOBS=$(( $(nproc 2>/dev/null || echo 2) / 2 ))
fi
if [ "${JOBS}" -lt 1 ]; then
  JOBS=1
fi

KERNEL_KCFLAGS="${KCFLAGS:+${KCFLAGS} }-Wno-error"
make -j"${JOBS}" ${MAKE_ARGS} KCFLAGS="${KERNEL_KCFLAGS}" Image

IMAGE_PATH="out/arch/arm64/boot/Image"
if [ ! -s "${IMAGE_PATH}" ]; then
  die "Kernel build did not produce ${IMAGE_PATH}"
fi

if [ "${REQUIRE_GLOBAL_STACK_GUARD:-false}" = "true" ]; then
  if ! grep -Fqx "CONFIG_STACKPROTECTOR=y" out/.config; then
    die "CONFIG_STACKPROTECTOR=y is required for the stock GKI ABI check"
  fi
  if grep -Fqx "CONFIG_STACKPROTECTOR_PER_TASK=y" out/.config; then
    die "CONFIG_STACKPROTECTOR_PER_TASK=y removes the global __stack_chk_guard symbol required by stock modules; use the AOSP clang 12 toolchain"
  fi
  SYMVERS="out/vmlinux.symvers"
  [ -f "${SYMVERS}" ] || SYMVERS="out/Module.symvers"
  if [ ! -f "${SYMVERS}" ]; then
    die "Cannot verify __stack_chk_guard: no vmlinux.symvers/Module.symvers generated"
  fi
  if ! grep -Fqw "__stack_chk_guard" "${SYMVERS}"; then
    die "Global __stack_chk_guard export not found in ${SYMVERS}"
  fi
fi

echo "Built ${IMAGE_PATH} ($(du -h "${IMAGE_PATH}" | cut -f1))"
