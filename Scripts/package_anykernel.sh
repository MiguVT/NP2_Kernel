#!/usr/bin/env bash
set -euo pipefail

: "${KERNEL_DIR:?KERNEL_DIR is required}"
: "${ANYKERNEL_DIR:?ANYKERNEL_DIR is required}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE="${KERNEL_DIR}/out/arch/arm64/boot/Image"
if [ ! -s "${IMAGE}" ]; then
  echo "ERROR: kernel Image not found or empty: ${IMAGE}" >&2
  exit 1
fi

cp "${IMAGE}" "${ANYKERNEL_DIR}/Image"
if [ -f "${KERNEL_DIR}/out/arch/arm64/boot/Image.gz" ]; then
  cp "${KERNEL_DIR}/out/arch/arm64/boot/Image.gz" "${ANYKERNEL_DIR}/Image.gz"
else
  rm -f "${ANYKERNEL_DIR}/Image.gz"
fi

cp "${SCRIPT_DIR}/anykernel.sh" "${ANYKERNEL_DIR}/anykernel.sh"

if [ ! -s "${ANYKERNEL_DIR}/anykernel.sh" ]; then
  echo "ERROR: failed to stage anykernel.sh in ${ANYKERNEL_DIR}" >&2
  exit 1
fi

# The CI upload step uploads this directory itself, so the resulting
# downloaded artifact is the flashable AnyKernel3 zip with no nested archive.
echo "Staged AnyKernel3 files in ${ANYKERNEL_DIR} ($(du -sh "${ANYKERNEL_DIR}" | cut -f1))"
