#!/usr/bin/env bash
# Install NVIDIA Open drivers, CUDA runtime libs, NVIDIA Container Toolkit (CDI), and 32-bit multilib.
set -euox pipefail

echo "::group::02 — Install NVIDIA Open drivers & CDI"
trap 'echo "::endgroup::"' EXIT

# Remove firmware/ROCm packages that conflict with NVIDIA drivers if present
for pkg in nvidia-gpu-firmware rocm-opencl rocm-clinfo rocm-smi; do
    if rpm --query "${pkg}" >/dev/null 2>&1; then
        dnf5 -y remove "${pkg}"
    fi
done

# Ensure negativo17 fedora-multimedia is reachable before nvidia-install.sh;
# otherwise skip_if_unavailable silently falls back to Fedora mesa (epoch 0) and conflicts with base mesa (epoch 1).
if dnf5 repolist --enabled | awk '{print $1}' | grep -qx 'fedora-multimedia'; then
    for attempt in 1 2 3 4 5; do
        if dnf5 --setopt=fedora-multimedia.skip_if_unavailable=0 \
            --setopt=fedora-multimedia.metadata_expire=0 \
            --setopt=timeout=60 \
            --setopt=minrate=100 \
            --repo=fedora-multimedia \
            makecache; then
            break
        fi
        if [[ "${attempt}" -eq 5 ]]; then
            echo "ERROR: fedora-multimedia repo unreachable after ${attempt} attempts; refusing to fall back to Fedora mesa." >&2
            exit 1
        fi
        echo "WARN: fedora-multimedia attempt ${attempt} failed; retrying in $((attempt * 15))s..." >&2
        sleep "$((attempt * 15))"
    done
fi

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
