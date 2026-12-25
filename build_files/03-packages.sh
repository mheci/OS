#!/usr/bin/env bash
# Install all native RPM packages from Fedora, Negativo17 fedora-multimedia, Terra, Brave, UnityHub, Rex Rune, and OpenRazer.
# Non-RPM host binary fetches live in 04-binaries.sh.
set -euox pipefail

echo "::group::03 — Install native RPM packages"
trap 'echo "::endgroup::"' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-build.sh
source "${SCRIPT_DIR}/lib-build.sh"

FEDORA_VER="$(rpm -E %fedora)"
VARIANT="${VARIANT:-kinoite}"
VARIANT_ENV="${SCRIPT_DIR}/variants/${VARIANT}/variant.env"
if [[ ! -f "${VARIANT_ENV}" ]]; then
    echo "ERROR: Unsupported VARIANT='${VARIANT}' (missing ${VARIANT_ENV})" >&2
    exit 1
fi
# shellcheck source=/dev/null
source "${VARIANT_ENV}"

# Lock qt6-* on variants that require it (Kinoite) so third-party repos cannot partially upgrade Plasma/SDDM/KWin
if [[ "${VARIANT_LOCK_QT6:-0}" -eq 1 ]]; then
    dnf5 versionlock add "qt6-*"
fi

snapshot_repos

DNF_SLIM_OPTS=(
    --setopt=install_weak_deps=False
    --setopt=tsflags=nodocs
)

# 1. Enable Terra (f45) + Terra Extras
dnf5_retry -y "${DNF_SLIM_OPTS[@]}" install --nogpgcheck \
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
fetch_url "https://pkg.shuv.dev/rex-linux-archive-key.asc" /tmp/rex-linux-archive-key.asc
rpm --import /tmp/rex-linux-archive-key.asc
rm -f /tmp/rex-linux-archive-key.asc
fetch_url "https://pkg.shuv.dev/rpm/dnf/rex-rune.repo" /etc/yum.repos.d/rex-rune.repo

# 4b. Add OpenRazer OBS repo for Fedora 45 (userspace daemon/python libs; kmod comes from akmods:ogc-45)
dnf5 config-manager addrepo --overwrite \
    --from-repofile="https://download.opensuse.org/repositories/hardware:/razer/Fedora_${FEDORA_VER}/hardware:razer.repo"

# 5. Install Terra packages (prefer Terra over COPR/Fedora where Terra tracks fresher upstream releases)
# Explicitly exclude gamemode, Fedora mangohud, and Fedora gamescope (weak deps of faugus-launcher)
dnf5_retry -y "${DNF_SLIM_OPTS[@]}" install --exclude=gamemode --exclude=gamemode-devel --exclude=mangohud --exclude=gamescope \
    scx-scheds \
    scx-tools \
    lact \
    polychromatic \
    ScopeBuddy \
    bun \
    deno \
    steam \
    faugus-launcher \
    heroic-games-launcher \
    terra-gamescope \
    terra-gamescope-libs.x86_64 \
    terra-gamescope-libs.i686 \
    terra-mangohud.x86_64 \
    terra-mangohud.i686 \
    protonplus \
    zen-browser \
    android-studio \
    android-udev-rules \
    mise \
    starship \
    jetbrainsmono-nerd-fonts \
    firacode-nerd-fonts \
    cascadiacode-nerd-fonts \
    geistmono-nerd-fonts \
    hack-nerd-fonts \
    meslo-nerd-fonts \
    nerdfontssymbolsonly-nerd-fonts

# 5b. Swap switcheroo-control for OpenGamingCollective cardwire (eBPF LSM GPU manager) and remove supergfxctl
if rpm --query supergfxctl >/dev/null 2>&1; then
    dnf5 -y remove supergfxctl
fi
if rpm --query switcheroo-control >/dev/null 2>&1; then
    dnf5_retry -y "${DNF_SLIM_OPTS[@]}" swap --repo terra switcheroo-control cardwire
else
    dnf5_retry -y "${DNF_SLIM_OPTS[@]}" install --repo terra cardwire
fi
dnf5_retry -y "${DNF_SLIM_OPTS[@]}" install --repo terra cardwire-gui

# 6. Install Brave Origin, UnityHub, Rex Rune, and OpenRazer userspace daemon from their official repos
dnf5_retry -y "${DNF_SLIM_OPTS[@]}" install \
    brave-origin \
    unityhub \
    rex-rune \
    openrazer-daemon \
    python3-openrazer

# 7. Install Fedora + Negativo17 fedora-multimedia packages:
#    Variant desktop stack, terminals, multimedia (MPV, Lollypop),
#    KeePassXC, codecs, .NET SDK, Android dev, native Rust/Iced/Flutter dev libs, containers.dev, and KVM/libvirt.
#    Note: flatpak binary is kept available with zero preinstalled Flatpak packages.
dnf5_retry -y "${DNF_SLIM_OPTS[@]}" install --allowerasing --exclude=gamemode --exclude=mangohud --exclude=gamescope \
    "${VARIANT_RPMS[@]}" \
    kitty \
    lollypop \
    keepassxc \
    bees \
    compsize \
    earlyoom \
    greenboot \
    greenboot-default-health-checks \
    fuse \
    fuse-libs \
    blender \
    obs-studio \
    obs-studio-plugin-vkcapture \
    obs-studio-plugin-vkcapture-hook-libs.x86_64 \
    obs-studio-plugin-vkcapture-hook-libs.i686 \
    fcitx5 \
    minisign \
    zstd \
    ffmpeg \
    webp-pixbuf-loader \
    gstreamer1-plugins-good \
    gstreamer1-plugins-bad \
    gstreamer1-plugins-ugly \
    gstreamer1-plugin-libav \
    gstreamer1-vaapi \
    libheif-tools \
    steam-devices \
    dotnet-sdk-10.0 \
    android-tools \
    scrcpy \
    java-25-openjdk-devel \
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
    nodejs \
    npm \
    uv \
    fastfetch \
    curl \
    aria2 \
    mpv \
    wl-clipboard \
    ydotool \
    jq \
    yq \
    bat \
    eza \
    fzf \
    zoxide \
    btop \
    tree \
    bc \
    socat \
    rsync \
    7zip \
    lsof \
    strace \
    bind-utils \
    nmap-ncat \
    sqlite \
    poppler-utils \
    ImageMagick \
    ShellCheck \
    hyperfine \
    podman-docker \
    distrobox \
    ripgrep \
    fd-find \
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

# Ensure gamemode and base-image Firefox packages are absent
for pkg in gamemode firefox firefox-langpacks; do
    if rpm --query "${pkg}" >/dev/null 2>&1; then
        dnf5 -y remove "${pkg}"
    fi
done

# Deterministically disable every third-party repo added during this step
disable_added_repos
