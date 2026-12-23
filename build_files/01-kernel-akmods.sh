#!/usr/bin/env bash
# Swap stock Fedora kernel for uBlue OGC kernel and install matching common/extra kmods.
set -euox pipefail

echo "::group::01 — Install OGC kernel & akmods"
trap 'echo "::endgroup::"' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-build.sh
source "${SCRIPT_DIR}/lib-build.sh"

# Bypass dracut/rpm-ostree triggers during kernel swap; initramfs is rebuilt cleanly in step 06
pushd /usr/lib/kernel/install.d
    mv -f 05-rpmostree.install 05-rpmostree.install.bak
    mv -f 50-dracut.install 50-dracut.install.bak
    printf '%s\n' '#!/bin/sh' 'exit 0' > 05-rpmostree.install
    printf '%s\n' '#!/bin/sh' 'exit 0' > 50-dracut.install
    chmod +x 05-rpmostree.install 50-dracut.install
popd

KERNEL_PACKAGES=(
    kernel
    kernel-core
    kernel-modules
    kernel-modules-core
    kernel-modules-extra
    kernel-tools-libs
    kernel-tools
)

for pkg in "${KERNEL_PACKAGES[@]}"; do
    if rpm --query "${pkg}" >/dev/null 2>&1; then
        rpm --erase "${pkg}" --nodeps
    fi
done

rm -rf /usr/lib/modules

dnf5_retry -y install \
    /tmp/kernel-rpms/kernel-[0-9]*.rpm \
    /tmp/kernel-rpms/kernel-core-*.rpm \
    /tmp/kernel-rpms/kernel-modules-*.rpm \
    /tmp/kernel-rpms/kernel-devel-*.rpm

dnf5 versionlock add \
    kernel \
    kernel-devel \
    kernel-devel-matched \
    kernel-core \
    kernel-modules \
    kernel-modules-core \
    kernel-modules-extra

# Install useful common & extra OGC kmods when present in the akmods OCI images
shopt -s nullglob
KMOD_RPMS=(
    /tmp/rpms/akmods/common/*openrazer*.rpm
    /tmp/rpms/akmods/kmods/*openrazer*.rpm
    /tmp/rpms/akmods/common/*v4l2loopback*.rpm
    /tmp/rpms/akmods/kmods/*v4l2loopback*.rpm
    /tmp/rpms/akmods/common/*xone*.rpm
    /tmp/rpms/akmods/kmods/*xone*.rpm
    /tmp/rpms/akmods/common/*kvmfr*.rpm
    /tmp/rpms/akmods/kmods/*kvmfr*.rpm
    /tmp/rpms/akmods/common/*zenergy*.rpm
    /tmp/rpms/akmods/kmods/*zenergy*.rpm
    /tmp/rpms/akmods/common/*nct6687d*.rpm
    /tmp/rpms/akmods/kmods/*nct6687d*.rpm
    /tmp/rpms/akmods-extra/extra/*ryzen_smu*.rpm
    /tmp/rpms/akmods-extra/kmods/*ryzen_smu*.rpm
    /tmp/rpms/akmods-extra/extra/*gcadapter*.rpm
    /tmp/rpms/akmods-extra/kmods/*gcadapter*.rpm
    /tmp/rpms/akmods-extra/extra/*new-lg4ff*.rpm
    /tmp/rpms/akmods-extra/kmods/*new-lg4ff*.rpm
)
shopt -u nullglob

if [[ "${#KMOD_RPMS[@]}" -gt 0 ]]; then
    dnf5_retry -y install "${KMOD_RPMS[@]}"
fi

pushd /usr/lib/kernel/install.d
    mv -f 05-rpmostree.install.bak 05-rpmostree.install
    mv -f 50-dracut.install.bak 50-dracut.install
popd
