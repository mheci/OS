#!/usr/bin/env bash
# Rebuild reproducible initramfs for the OGC kernel + NVIDIA drivers and clean up for bootc.
set -euox pipefail

echo "::group::06 — Rebuild initramfs & cleanup"
trap 'echo "::endgroup::"' EXIT

QUALIFIED_KERNEL="$(
    dnf5 repoquery \
        --installed \
        --queryformat='%{evr}.%{arch}' \
        kernel
)"
INITRAMFS="/usr/lib/modules/${QUALIFIED_KERNEL}/initramfs.img"

# Preserve clean os-release inside initramfs
OS_RELEASE="/usr/lib/os-release"
TMP_OS_RELEASE="$(mktemp --tmpdir 'os-release-XXXXXXXXXX')"
cp "${OS_RELEASE}" "${TMP_OS_RELEASE}"
sed -Ei -e '/^((OSTREE_)?(IMAGE_)?VERSION|PRETTY_NAME|BUILD_ID|BOOTLOADER_NAME|IMAGE_ID)=/d' "${OS_RELEASE}"

DRACUT_NO_XATTR=1 /usr/bin/dracut \
    --no-hostonly \
    --kver "${QUALIFIED_KERNEL}" \
    --reproducible \
    -v \
    --add ostree \
    --add fido2 \
    -f "${INITRAMFS}"

cp "${TMP_OS_RELEASE}" "${OS_RELEASE}"
rm -f "${TMP_OS_RELEASE}"
chmod 0600 "${INITRAMFS}"

# Cleanup temporary/state dirs for bootc container lint
rm -rf /tmp/* || true
rm -rf /var/tmp/* || true
mkdir -p /var/tmp
chmod 1777 /var/tmp
