#!/usr/bin/env bash
set -euox pipefail

bash /ctx/01-kernel-akmods.sh
bash /ctx/02-nvidia.sh
bash /ctx/03-packages.sh
bash /ctx/04-binaries.sh
bash /ctx/05-system-config.sh
bash /ctx/06-initramfs-cleanup.sh
