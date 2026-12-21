#!/usr/bin/env bash
set -euo pipefail

: "${KERNEL_DIR:?KERNEL_DIR is required}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

case "${KERNEL_DIR}" in
  /*) ;;
  *) KERNEL_DIR="${REPO_ROOT}/${KERNEL_DIR}" ;;
esac

DROIDSPACES_DIR="${DROIDSPACES_DIR:-${REPO_ROOT}/Droidspaces-OSS}"
patch_root="${DROIDSPACES_DIR}/Documentation/resources/kernel-patches/GKI"
local_patch_dir="${REPO_ROOT}/patches/droidspaces"

cd "${KERNEL_DIR}"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

apply_droidspaces_patch() {
  local patch_file="$1"
  [ -f "${patch_file}" ] || die "Droidspaces patch not found: ${patch_file}"
  echo "Applying ${patch_file}"
  patch -p1 --batch --forward < "${patch_file}"
}

version="$(sed -n 's/^VERSION = //p' Makefile)"
patchlevel="$(sed -n 's/^PATCHLEVEL = //p' Makefile)"
if ! [[ "${version}" =~ ^[0-9]+$ && "${patchlevel}" =~ ^[0-9]+$ ]]; then
  die "could not parse kernel version from Makefile (version='${version}', patchlevel='${patchlevel}')"
fi
kernel_series="${version}.${patchlevel}"

if [ "${version}" -gt 6 ] || { [ "${version}" -eq 6 ] && [ "${patchlevel}" -ge 12 ]; }; then
  apply_droidspaces_patch "${patch_root}/kernel-6.12/001.GKI-6.12-or-above-fix_sysvipc_kabi.patch"
else
  apply_droidspaces_patch "${patch_root}/below-kernel-6.12/001.GKI-below-6.12-fix_sysvipc_kabi_6_7_8.patch"
  if [ "${version}" -lt 5 ] || { [ "${version}" -eq 5 ] && [ "${patchlevel}" -le 10 ]; }; then
    apply_droidspaces_patch "${patch_root}/below-kernel-6.12/002.5.10_or_lower_use_android_abi_padding_for_posix_mqueue.patch"
  fi
fi

if [ "${kernel_series}" = "5.10" ]; then
  apply_droidspaces_patch "${local_patch_dir}/fix_anon_dev_order_5.10.patch"
  for src in ipc/mqueue.c drivers/base/devtmpfs.c; do
    grep -q 'FS_ANON_DEV_HIGH' "${src}" || die "expected FS_ANON_DEV_HIGH after Droidspaces anon-dev patch in ${src}"
  done
else
  echo "WARNING: no anon-dev-order patch for kernel ${kernel_series}; skipping" >&2
fi

# Keep stock anonymous-dev numbering when these filesystems were already
# enabled by the base defconfig or another user config.
resolve_kernel_file() {
  local entry="$1" config_first="$2"
  if [[ "${entry}" == /* ]]; then
    printf '%s\n' "${entry#/}"
  elif [ "${config_first}" = "true" ] && [ -f "arch/arm64/configs/${entry}" ]; then
    printf '%s\n' "arch/arm64/configs/${entry}"
  elif [ -f "${entry}" ]; then
    printf '%s\n' "${entry}"
  elif [ -f "arch/arm64/configs/${entry}" ]; then
    printf '%s\n' "arch/arm64/configs/${entry}"
  fi
}

config_enables() {
  local option="$1" cfg resolved
  for cfg in ${DEFCONFIG:-}; do
    resolved="$(resolve_kernel_file "${cfg}" true)"
    if [ -n "${resolved}" ] && [ -f "${resolved}" ] && grep -Fqx "${option}" "${resolved}"; then
      return 0
    fi
  done
  for cfg in ${DEFCONFIG_FRAGS:-}; do
    case "${cfg}" in
      /droidspaces_defconfig.fragment|/droidspaces-ipc.fragment|/droidspaces-limits.fragment|droidspaces_defconfig.fragment|droidspaces-ipc.fragment|droidspaces-limits.fragment)
        continue
        ;;
    esac
    resolved="$(resolve_kernel_file "${cfg}" false)"
    if [ -n "${resolved}" ] && [ -f "${resolved}" ] && grep -Fqx "${option}" "${resolved}"; then
      return 0
    fi
  done
  return 1
}

if config_enables 'CONFIG_POSIX_MQUEUE=y'; then
  sed -i 's/FS_USERNS_MOUNT | FS_ANON_DEV_HIGH,/FS_USERNS_MOUNT,/' ipc/mqueue.c
  if grep -q 'FS_ANON_DEV_HIGH' ipc/mqueue.c; then
    die "failed to neutralize FS_ANON_DEV_HIGH in ipc/mqueue.c"
  fi
fi
if config_enables 'CONFIG_DEVTMPFS=y'; then
  sed -i '/^[[:space:]]*\.fs_flags = FS_ANON_DEV_HIGH,$/d' drivers/base/devtmpfs.c
  if grep -q 'FS_ANON_DEV_HIGH' drivers/base/devtmpfs.c; then
    die "failed to neutralize FS_ANON_DEV_HIGH in drivers/base/devtmpfs.c"
  fi
fi

echo "Droidspaces patches applied for kernel ${kernel_series}"
