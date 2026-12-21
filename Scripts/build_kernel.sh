#!/usr/bin/env bash
set -euo pipefail

: "${KERNEL_DIR:?KERNEL_DIR is required}"
: "${MAKE_ARGS:?MAKE_ARGS is required}"

cd "${KERNEL_DIR}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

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

make ${MAKE_ARGS} "${defconfig_targets[0]}"

merge_frags=()
if [ "${#defconfig_paths[@]}" -gt 1 ]; then
  merge_frags+=("${defconfig_paths[@]:1}")
fi
if [ "${#frags[@]}" -gt 0 ]; then
  merge_frags+=("${frags[@]}")
fi

if [ "${#merge_frags[@]}" -gt 0 ]; then
  if [ ! -x "scripts/kconfig/merge_config.sh" ]; then
    die "scripts/kconfig/merge_config.sh not found or not executable"
  fi
  scripts/kconfig/merge_config.sh -m -O out out/.config "${merge_frags[@]}"
fi

SUSFS_SUPPORT="${SUSFS_SUPPORT:-false}"
BBG_SUPPORT="${BBG_SUPPORT:-false}"
DROIDSPACES_SUPPORT="${DROIDSPACES_SUPPORT:-false}"
DROIDSPACES_LIMITS_SUPPORT="${DROIDSPACES_LIMITS_SUPPORT:-false}"

if [ "${DROIDSPACES_LIMITS_SUPPORT}" = "true" ] && [ "${DROIDSPACES_SUPPORT}" != "true" ]; then
  die "DROIDSPACES_LIMITS_SUPPORT=true requires DROIDSPACES_SUPPORT=true"
fi

if [ ! -x "scripts/config" ]; then
  die "scripts/config not found or not executable"
fi

requested_configs=("CONFIG_KSU=y")
scripts/config --file out/.config --enable KSU

if [ "${SUSFS_SUPPORT}" = "true" ]; then
  scripts/config --file out/.config --enable KSU_SUSFS
  requested_configs+=("CONFIG_KSU_SUSFS=y")
fi

if [ "${BBG_SUPPORT}" = "true" ]; then
  scripts/config --file out/.config --enable BBG
  requested_configs+=("CONFIG_BBG=y")
fi

if [ "${DROIDSPACES_SUPPORT}" = "true" ]; then
  requested_configs+=(
    "CONFIG_SYSVIPC=y"
    "CONFIG_POSIX_MQUEUE=y"
    "CONFIG_IPC_NS=y"
    "CONFIG_PID_NS=y"
    "CONFIG_USER_NS=y"
    "CONFIG_DEVTMPFS=y"
    "CONFIG_BINFMT_MISC=y"
    "CONFIG_BINFMT_SCRIPT=y"
    "CONFIG_BINFMT_ELF=y"
    "CONFIG_OVERLAY_FS=y"
    "CONFIG_TMPFS_POSIX_ACL=y"
    "CONFIG_TMPFS_XATTR=y"
    "CONFIG_NETFILTER_XT_MATCH_ADDRTYPE=y"
    "CONFIG_IP6_NF_NAT=y"
    "CONFIG_IP6_NF_TARGET_MASQUERADE=y"
    "CONFIG_MACVLAN=y"
    "CONFIG_IP_NF_TARGET_REJECT=y"
    "CONFIG_IP6_NF_TARGET_REJECT=y"
    "CONFIG_NETFILTER_XT_TARGET_LOG=y"
    "CONFIG_NETFILTER_XT_MATCH_RECENT=y"
    "CONFIG_IP_SET=y"
    "CONFIG_IP_SET_HASH_IP=y"
    "CONFIG_IP_SET_HASH_NET=y"
    "CONFIG_NETFILTER_XT_SET=y"
  )
fi

if [ "${DROIDSPACES_LIMITS_SUPPORT}" = "true" ]; then
  echo "WARNING: Droidspaces CPU/PID limits enabled (CONFIG_CFS_BANDWIDTH/CONFIG_CGROUP_PIDS); this changes the GKI kABI and requires every vendor module to be rebuilt with the same config or the device will bootloop" >&2
  scripts/config --file out/.config --enable CFS_BANDWIDTH
  scripts/config --file out/.config --enable CGROUP_PIDS
  requested_configs+=("CONFIG_CFS_BANDWIDTH=y" "CONFIG_CGROUP_PIDS=y")
fi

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
