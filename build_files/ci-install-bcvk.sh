#!/usr/bin/env bash
# Install pinned bcvk release binary (SHA-256 verified) and configure KVM/virtiofsd on Ubuntu CI runners.
set -euo pipefail

BCVK_VER="${BCVK_VER:-v0.22.0}"
BCVK_TAR="bcvk-x86_64-unknown-linux-gnu.tar.gz"
BCVK_URL="https://github.com/bootc-dev/bcvk/releases/download/${BCVK_VER}"

sudo apt-get update
sudo apt-get install -y qemu-system-x86 qemu-utils virtiofsd ovmf
sudo sed -i -e 's,^\* hard nofile 65536,* hard nofile 524288,' /etc/security/limits.conf || true

if [[ -e /dev/kvm ]]; then
    echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' \
        | sudo tee /etc/udev/rules.d/99-kvm4all.rules >/dev/null
    sudo udevadm control --reload-rules
    sudo udevadm trigger --name-match=kvm
    ls -l /dev/kvm
fi

curl -fsSLo "/tmp/${BCVK_TAR}" "${BCVK_URL}/${BCVK_TAR}"
curl -fsSLo "/tmp/${BCVK_TAR}.sha256" "${BCVK_URL}/${BCVK_TAR}.sha256"
(
    cd /tmp
    sha256sum -c "${BCVK_TAR}.sha256"
)
rm -rf /tmp/bcvk-extract
mkdir -p /tmp/bcvk-extract
tar -xzf "/tmp/${BCVK_TAR}" -C /tmp/bcvk-extract
BCVK_BIN="$(find /tmp/bcvk-extract -type f -name 'bcvk*' | head -n 1)"
if [[ -z "${BCVK_BIN}" ]]; then
    echo "ERROR: Could not locate bcvk binary after extraction" >&2
    exit 1
fi
sudo install -m 0755 "${BCVK_BIN}" /usr/local/bin/bcvk
rm -rf /tmp/bcvk-extract "/tmp/${BCVK_TAR}" "/tmp/${BCVK_TAR}.sha256"
bcvk --version
