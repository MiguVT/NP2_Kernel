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

cd "${ANYKERNEL_DIR}"
KERNEL_TYPE="${KERNEL_TYPE:-LineageOS}"
ZIP_NAME="kernel-${KERNEL_TYPE}-NP2-BakaSU.zip"
OUTPUT_DIR="$(cd .. && pwd)"
ZIP_PATH="${OUTPUT_DIR}/${ZIP_NAME}"
rm -f "${ZIP_PATH}"
zip -r9 "${ZIP_PATH}" ./* >/dev/null
if [ ! -s "${ZIP_PATH}" ]; then
  echo "ERROR: failed to create ${ZIP_NAME}" >&2
  exit 1
fi
echo "Created ${ZIP_NAME} ($(du -h "${ZIP_PATH}" | cut -f1))"
