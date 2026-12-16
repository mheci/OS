#!/usr/bin/env bash
# Install all native OS packages from Fedora, Negativo17 fedora-multimedia, Terra, Brave, UnityHub, Rex, and Rex Rune.
set -euox pipefail

echo "::group::03 — Install native packages"
trap 'echo "::endgroup::"' EXIT

FEDORA_VER="$(rpm -E %fedora)"

# Lock qt6-* during build so third-party repos cannot partially upgrade Plasma/SDDM/KWin
dnf5 versionlock add "qt6-*"

# 1. Enable Terra (f45) + Terra Extras
dnf5 -y install --nogpgcheck \
    --repofrompath "terra,https://repos.fyralabs.com/terra${FEDORA_VER}" \
    terra-release \
    terra-release-extras

# 2. Add Brave Browser repo (for brave-origin)
dnf5 config-manager addrepo --overwrite --from-repofile="https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo"

# 3. Add UnityHub official RPM repo
cat <<'EOF' > /etc/yum.repos.d/unityhub.repo
[unityhub]
name=Unity Hub
baseurl=https://hub.unity3d.com/linux/repos/rpm/stable
enabled=1
gpgcheck=1
gpgkey=https://hub.unity3d.com/linux/repos/rpm/stable/repodata/repomd.xml.key
repo_gpgcheck=1
EOF

# 4. Add Rex Rune signed RPM repo (native Linux GUI client for Rex)
curl -fsSLo /tmp/rex-linux-archive-key.asc https://pkg.shuv.dev/rex-linux-archive-key.asc
rpm --import /tmp/rex-linux-archive-key.asc
curl -fsSLo /etc/yum.repos.d/rex-rune.repo https://pkg.shuv.dev/rpm/dnf/rex-rune.repo

# 5. Install Terra packages (prefer Terra over COPR/Fedora where Terra tracks fresher upstream releases)
# Explicitly exclude gamemode, Fedora mangohud, and Fedora gamescope (weak deps of faugus-launcher)
dnf5 -y install --exclude=gamemode --exclude=gamemode-devel --exclude=mangohud --exclude=gamescope \
    scx-scheds \
    scx-tools \
    steam \
    faugus-launcher \
    heroic-games-launcher \
    terra-gamescope \
    terra-mangohud \
    protonplus \
    zen-browser \
    vesktop \
    android-studio \
    android-udev-rules \
    mise \
    starship

# 6. Install Brave Origin, UnityHub, and Rex Rune from their official repos
dnf5 -y install \
    brave-origin \
    unityhub \
    rex-rune

# 7. Install official Superlogical Rex server/CLI package (local Unix socket use; no remote daemon enabled)
curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh

# 8. Install Fedora + Negativo17 fedora-multimedia packages:
#    Desktop, browsers, terminals, Superwhisper KDE deps (fcitx5 + minisign), codecs & thumbnailers,
#    gaming udev, .NET SDK, Android dev, native Rust/Iced/Flutter dev libs, containers.dev, and KVM/libvirt.
dnf5 -y install --exclude=gamemode --exclude=mangohud --exclude=gamescope \
    firefox \
    kitty \
    blender \
    obs-studio \
    fcitx5 \
    fcitx5-qt \
    minisign \
    zstd \
    ffmpeg \
    ffmpegthumbs \
    kdegraphics-thumbnailers \
    kimageformats \
    qt6-qtimageformats \
    webp-pixbuf-loader \
    gstreamer1-plugins-good \
    gstreamer1-plugins-bad-free \
    gstreamer1-plugins-ugly-free \
    gstreamer1-plugin-libav \
    gstreamer1-vaapi \
    libheif-tools \
    steam-devices \
    dotnet-sdk-9.0 \
    android-tools \
    scrcpy \
    java-17-openjdk-devel \
    java-21-openjdk-devel \
    gcc \
    gcc-c++ \
    clang \
    mold \
    cmake \
    ninja-build \
    pkgconf-pkg-config \
    wayland-devel \
    libxkbcommon-devel \
    vulkan-loader-devel \
    mesa-libGL-devel \
    fontconfig-devel \
    openssl-devel \
    gtk3-devel \
    xz-devel \
    git \
    gh \
    podman-docker \
    distrobox \
    ripgrep \
    fd-find \
    jq \
    tmux \
    unzip \
    qemu-kvm \
    libvirt \
    libvirt-daemon-kvm \
    virt-manager \
    edk2-ovmf \
    swtpm \
    swtpm-tools \
    virt-install

# Ensure gamemode is absent
if rpm --query gamemode >/dev/null 2>&1; then
    dnf5 -y remove gamemode
fi

# Disable third-party build repos so the final bootc runtime has a clean repo config
for repo in /etc/yum.repos.d/terra*.repo /etc/yum.repos.d/brave-browser.repo /etc/yum.repos.d/unityhub.repo /etc/yum.repos.d/rex-rune.repo /etc/yum.repos.d/rex*.repo; do
    if [[ -f "${repo}" ]]; then
        sed -i 's/^enabled=1/enabled=0/g' "${repo}"
    fi
done
