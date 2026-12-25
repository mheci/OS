#!/usr/bin/env bash
# Apply overlay configs, wire ujust custom recipes, publish shared daemon list, and enable system services.
set -euox pipefail

echo "::group::05 — Configure system files & services"
trap 'echo "::endgroup::"' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VARIANT="${VARIANT:-kinoite}"
VARIANT_DIR="${SCRIPT_DIR}/variants/${VARIANT}"
VARIANT_ENV="${VARIANT_DIR}/variant.env"
if [[ ! -f "${VARIANT_ENV}" ]]; then
    echo "ERROR: Unsupported VARIANT='${VARIANT}' (missing ${VARIANT_ENV})" >&2
    exit 1
fi
# shellcheck source=/dev/null
source "${VARIANT_ENV}"
# shellcheck source=manifest/expectations.env
source "${SCRIPT_DIR}/manifest/expectations.env"

# Copy shared system_files overlay onto root filesystem
cp -avf "${SCRIPT_DIR}/system_files/." /

# Copy variant-specific overlay if the adapter provides one
if [[ -d "${VARIANT_DIR}/overlay" ]]; then
    cp -avf "${VARIANT_DIR}/overlay/." /
fi

# Ensure /efi exists on read-only composefs root so systemd-gpt-auto-generator's efi.automount succeeds
mkdir -p /efi

# Publish canonical core-daemon list and variant metadata for greenboot, doctor, and VM boot tests
mkdir -p /usr/share/mheci-os
printf '%s\n' "${CORE_DAEMONS[@]}" > /usr/share/mheci-os/core-daemons.list
printf '%s\n' "${VARIANT}" > /usr/share/mheci-os/variant
chmod 0755 /usr/libexec/mheci-verify-boot /usr/libexec/bees-autodetect
systemctl enable mheci-smoke-boot.service

# Wire custom ujust recipes into global uBlue justfile
if [[ -f /usr/share/ublue-os/justfile ]]; then
    if ! grep -q '60-custom.just' /usr/share/ublue-os/justfile; then
        printf '\nimport "/usr/share/ublue-os/just/60-custom.just"\n' >> /usr/share/ublue-os/justfile
    fi
fi

# Enable common system units from the shared manifest
for unit in "${EXPECTED_ENABLED_UNITS[@]}"; do
    systemctl enable "${unit}"
done

# Weekly OS update check only (overrides ublue-os-update-services daily timer via zz-weekly-updates.conf)
if systemctl list-unit-files bootc-fetch-apply-updates.timer >/dev/null 2>&1; then
    systemctl disable bootc-fetch-apply-updates.timer || true
fi

# Enable variant-specific systemd units
for unit in "${VARIANT_ENABLE_UNITS[@]}"; do
    systemctl enable "${unit}"
done

if [[ "${VARIANT_SET_GRAPHICAL_TARGET:-0}" -eq 1 ]]; then
    systemctl set-default graphical.target
fi

# Enable ydotool daemon (user unit on Fedora, fallback to system unit if packaged there)
if [[ -f /usr/lib/systemd/user/ydotool.service ]]; then
    systemctl --global enable ydotool.service || true
elif systemctl list-unit-files ydotool.service >/dev/null 2>&1; then
    systemctl enable ydotool.service || true
fi

# Disable systemd-oomd so it does not conflict with earlyoom
systemctl disable systemd-oomd.service systemd-oomd.socket || true

if systemctl list-unit-files nvidia-powerd.service >/dev/null 2>&1; then
    systemctl enable nvidia-powerd.service || true
fi

# Enable variant-specific firewalld services
if [[ "${#VARIANT_FIREWALL_SERVICES[@]}" -gt 0 ]] && command -v firewall-offline-cmd >/dev/null 2>&1; then
    for fw_svc in "${VARIANT_FIREWALL_SERVICES[@]}"; do
        firewall-offline-cmd --add-service="${fw_svc}" || true
    done
fi

# Ensure Rex network services stay disabled (local-only Unix socket via `ujust setup-rex-local`)
for svc in rex.service rex-login-server.service; do
    if systemctl list-unit-files "${svc}" >/dev/null 2>&1; then
        systemctl disable "${svc}" || true
    fi
done

# Clear temporary build versionlocks
dnf5 versionlock clear
