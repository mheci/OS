#!/usr/bin/env bash
# Install NVIDIA Open drivers, CUDA runtime libs, NVIDIA Container Toolkit (CDI), and 32-bit multilib.
set -euox pipefail

echo "::group::02 — Install NVIDIA Open drivers & CDI"
trap 'echo "::endgroup::"' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-build.sh
source "${SCRIPT_DIR}/lib-build.sh"

# Remove firmware/ROCm packages that conflict with NVIDIA drivers if present
for pkg in nvidia-gpu-firmware rocm-opencl rocm-clinfo rocm-smi; do
    if rpm --query "${pkg}" >/dev/null 2>&1; then
        dnf5 -y remove "${pkg}"
    fi
done

# Ensure negativo17 fedora-multimedia is reachable before nvidia-install.sh;
# otherwise skip_if_unavailable silently falls back to Fedora mesa (epoch 0) and conflicts with base mesa (epoch 1).
require_repo fedora-multimedia 5

# Run uBlue's official NVIDIA akmods installer (IMAGE_NAME=base skips supergfxctl, which we replace with cardwire)
IMAGE_NAME="base" \
    AKMODNV_PATH="/tmp/rpms/nvidia" \
    MULTILIB=1 \
    /tmp/rpms/nvidia/ublue-os/nvidia-install.sh

# Remove Nouveau Vulkan ICDs to prevent conflicts with NVIDIA Vulkan
rm -f /usr/share/vulkan/icd.d/nouveau_icd.*.json

# Ensure libnvidia-ml.so symlink exists for CUDA/nvidia-smi consumers
if [[ -f /usr/lib64/libnvidia-ml.so.1 && ! -e /usr/lib64/libnvidia-ml.so ]]; then
    ln -sf libnvidia-ml.so.1 /usr/lib64/libnvidia-ml.so
fi

# Strip nvidia_peermem from dracut config (prevents initramfs failures on desktop kernels)
if [[ -f /usr/lib/dracut/dracut.conf.d/99-nvidia.conf ]]; then
    sed -i 's/ nvidia_peermem\b//' /usr/lib/dracut/dracut.conf.d/99-nvidia.conf
fi

# Ensure early modeset modprobe config is in /usr/lib/modprobe.d
if [[ -f /etc/modprobe.d/nvidia-modeset.conf ]]; then
    mkdir -p /usr/lib/modprobe.d
    cp -f /etc/modprobe.d/nvidia-modeset.conf /usr/lib/modprobe.d/nvidia-modeset.conf
fi
