#!/usr/bin/env bash
# Apply overlay configs, wire ujust custom recipes, and enable system services.
set -euox pipefail

echo "::group::05 — Configure system files & services"
trap 'echo "::endgroup::"' EXIT

# Copy system_files overlay onto root filesystem
cp -avf /ctx/system_files/. /

# Wire custom ujust recipes into global uBlue justfile
if [[ -f /usr/share/ublue-os/justfile ]]; then
    if ! grep -q '60-custom.just' /usr/share/ublue-os/justfile; then
        printf '\nimport "/usr/share/ublue-os/just/60-custom.just"\n' >> /usr/share/ublue-os/justfile
    fi
fi

# Enable system services
systemctl enable podman.socket
systemctl enable scx_loader.service
systemctl enable lactd.service
systemctl enable cardwired.service
systemctl enable libvirtd.service
systemctl enable earlyoom.service
systemctl enable greenboot-healthcheck.service
systemctl enable greenboot-set-rollback-trigger.service
systemctl enable mheci-bees-autodetect.service
systemctl enable mheci-flathub-tools.service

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

# Allow KDE Connect through firewalld by default
if command -v firewall-offline-cmd >/dev/null 2>&1; then
    firewall-offline-cmd --add-service=kdeconnect || true
fi

# Ensure Rex network services stay disabled (local-only Unix socket via `ujust setup-rex-local`)
for svc in rex.service rex-login-server.service; do
    if systemctl list-unit-files "${svc}" >/dev/null 2>&1; then
        systemctl disable "${svc}" || true
    fi
done

# Clear temporary build versionlocks
dnf5 versionlock clear
