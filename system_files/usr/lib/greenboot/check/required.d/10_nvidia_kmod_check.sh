#!/usr/bin/env bash
# Required Greenboot check: if an NVIDIA PCI GPU is present, verify the nvidia kernel module loaded.
set -euo pipefail

HAS_NVIDIA=0
for vendor in /sys/bus/pci/devices/*/vendor; do
    if [[ -r "${vendor}" ]] && [[ "$(cat "${vendor}")" == "0x10de" ]]; then
        HAS_NVIDIA=1
        break
    fi
done

if [[ "${HAS_NVIDIA}" -eq 0 ]]; then
    echo "No NVIDIA PCI GPU detected (e.g. VM); skipping NVIDIA kmod check."
    exit 0
fi

if [[ ! -d /sys/module/nvidia ]]; then
    echo "ERROR: NVIDIA GPU detected but nvidia kernel module is not loaded!" >&2
    exit 1
fi

echo "NVIDIA kernel module loaded successfully."
