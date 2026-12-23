#!/usr/bin/env bash
# Install all native OS packages from Fedora, Negativo17 fedora-multimedia, Terra, Brave, UnityHub, Rex, and Rex Rune.
set -euox pipefail

echo "::group::03 — Install native packages"
trap 'echo "::endgroup::"' EXIT

FEDORA_VER="$(rpm -E %fedora)"
VARIANT="${VARIANT:-kinoite}"

# Retry transient repo metadata/download failures (e.g. Terra CDN timeouts) with relaxed timeout/minrate.
dnf5_retry() {
    local attempt
    for attempt in 1 2 3; do
        if dnf5 --setopt=timeout=60 --setopt=minrate=100 "$@"; then
            return 0
        fi
        if [[ "${attempt}" -eq 3 ]]; then
            echo "ERROR: dnf5 failed after ${attempt} attempts: dnf5 $*" >&2
            return 1
        fi
        echo "WARN: dnf5 attempt ${attempt} failed; retrying in $((attempt * 15))s..." >&2
        sleep "$((attempt * 15))"
    done
}

# Lock qt6-* during Kinoite builds so third-party repos cannot partially upgrade Plasma/SDDM/KWin
if [[ "${VARIANT}" == "kinoite" ]]; then
    dnf5 versionlock add "qt6-*"
fi

# 1. Enable Terra (f45) + Terra Extras
dnf5_retry -y install --nogpgcheck \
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

# 4b. Add OpenRazer OBS repo for Fedora 45 (userspace daemon/python libs; kmod comes from akmods:ogc-45)
dnf5 config-manager addrepo --overwrite \
    --from-repofile="https://download.opensuse.org/repositories/hardware:/razer/Fedora_${FEDORA_VER}/hardware:razer.repo"

# 5. Install Terra packages (prefer Terra over COPR/Fedora where Terra tracks fresher upstream releases)
# Explicitly exclude gamemode, Fedora mangohud, and Fedora gamescope (weak deps of faugus-launcher)
dnf5_retry -y install --exclude=gamemode --exclude=gamemode-devel --exclude=mangohud --exclude=gamescope \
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
    vesktop \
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
    dnf5_retry -y swap --repo terra switcheroo-control cardwire
else
    dnf5_retry -y install --repo terra cardwire
fi
dnf5_retry -y install --repo terra cardwire-gui

# 6. Install Brave Origin, UnityHub, Rex Rune, and OpenRazer userspace daemon from their official repos
dnf5_retry -y install \
    brave-origin \
    unityhub \
    rex-rune \
    openrazer-daemon \
    python3-openrazer

# 7. Install official Superlogical Rex server/CLI package (local Unix socket use; no remote daemon enabled)
curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh

# 8. Install Fedora + Negativo17 fedora-multimedia packages:
#    Common browsers, terminals, codecs, gaming udev, .NET SDK, Android dev, native Rust/Iced/Flutter dev libs,
#    containers.dev, and KVM/libvirt.
VARIANT_PKGS=()
if [[ "${VARIANT}" == "kinoite" ]]; then
    VARIANT_PKGS=(
        kde-connect
        fcitx5-qt
        ffmpegthumbs
        kdegraphics-thumbnailers
        kf6-kimageformats
        qt6-qtimageformats
    )
elif [[ "${VARIANT}" == "sway" ]]; then
    VARIANT_PKGS=(
        sway
        swaybg
        swayidle
        swaylock
        xorg-x11-server-Xwayland
        waybar
        mako
        fuzzel
        grim
        slurp
        kanshi
        brightnessctl
        playerctl
        pavucontrol
        network-manager-applet
        blueman
        polkit
        mate-polkit
        greetd
        tuigreet
        xdg-desktop-portal
        xdg-desktop-portal-wlr
        xdg-desktop-portal-gtk
        pipewire
        pipewire-pulseaudio
        wireplumber
        pipewire-alsa
        thunar
        gvfs
        fcitx5-gtk
    )
else
    echo "ERROR: Unsupported VARIANT='${VARIANT}' (expected 'kinoite' or 'sway')" >&2
    exit 1
fi

dnf5_retry -y install --allowerasing --exclude=gamemode --exclude=mangohud --exclude=gamescope \
    "${VARIANT_PKGS[@]}" \
    firefox \
    kitty \
    flatseal \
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

# Ensure gamemode is absent
if rpm --query gamemode >/dev/null 2>&1; then
    dnf5 -y remove gamemode
fi

# Disable third-party build repos so the final bootc runtime has a clean repo config
for repo in /etc/yum.repos.d/terra*.repo /etc/yum.repos.d/brave-browser.repo /etc/yum.repos.d/unityhub.repo /etc/yum.repos.d/rex-rune.repo /etc/yum.repos.d/rex*.repo /etc/yum.repos.d/hardware*razer*.repo; do
    if [[ -f "${repo}" ]]; then
        sed -i 's/^enabled=1/enabled=0/g' "${repo}"
    fi
done
