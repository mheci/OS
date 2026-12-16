# mheci/OS user-layer setup & maintenance recipes (runtime-updatable without rebooting)

# Run all recommended mheci/OS first-boot user-layer setups
setup-all:
    ujust setup-virt-groups
    ujust setup-ai-tools
    ujust setup-superwhisper
    ujust setup-android-sdk
    ujust setup-rex-local
    ujust setup-cuda-distrobox

# Install/update runtime-updatable AI coding agents, editors, and dev runtimes in user-space
setup-ai-tools:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "==> Configuring mise global runtimes & CLIs (node, bun, rust, java, flutter, gradle, kotlin, godot, ruff, ty, opencode, codex, t3code, devcontainer)..."
    mise use -g \
        node@lts \
        bun@latest \
        rust@latest \
        java@temurin-21 \
        flutter@latest \
        gradle@latest \
        kotlin@latest \
        godot@latest \
        ruff@latest \
        ty@latest \
        shfmt@latest \
        npm:@devcontainers/cli@latest \
        npm:@openai/codex@latest \
        npm:opencode-ai@latest \
        npm:t3@latest
    echo "==> Installing Claude Code (native self-updating user binary)..."
    curl -fsSL https://claude.ai/install.sh | bash
    echo "==> Installing Zed (native self-updating ~/.local build)..."
    curl -f https://zed.dev/install.sh | sh
    echo "==> Google Antigravity: download latest Linux x64 tarball from https://antigravity.google/download or run 'ujust setup-antigravity <tarball_path>'"

# Install or update Google Antigravity into ~/.local/share/antigravity from a downloaded Linux tarball
setup-antigravity tarball:
    #!/usr/bin/env bash
    set -euo pipefail
    if [[ ! -f "{{ tarball }}" ]]; then
        echo "Tarball not found: {{ tarball }}" >&2
        exit 1
    fi
    DEST="${HOME}/.local/share/antigravity"
    mkdir -p "${DEST}" "${HOME}/.local/bin" "${HOME}/.local/share/applications"
    rm -rf "${DEST:?}/"*
    tar -xzf "{{ tarball }}" -C "${DEST}" --strip-components=1
    ln -sf "${DEST}/antigravity" "${HOME}/.local/bin/antigravity"
    cat <<EOF > "${HOME}/.local/share/applications/antigravity.desktop"
    [Desktop Entry]
    Name=Google Antigravity
    Comment=Agent-first development platform
    Exec=${DEST}/antigravity %F
    Terminal=false
    Type=Application
    Categories=Development;IDE;
    StartupNotify=true
    EOF
    echo "Installed Google Antigravity into ${DEST}"

# Install official Superwhisper for Linux in user-space (uses pre-baked fcitx5 on KDE Plasma)
setup-superwhisper:
    #!/usr/bin/env bash
    set -euo pipefail
    curl -fsSL https://tux.superwhisper.com/install.sh | sh

# Bootstrap writable Android SDK (cmdline-tools, platform-tools, NDK, CMake) into ~/Android/Sdk
setup-android-sdk:
    #!/usr/bin/env bash
    set -euo pipefail
    SDK_DIR="${HOME}/Android/Sdk"
    mkdir -p "${SDK_DIR}/cmdline-tools"
    if [[ ! -x "${SDK_DIR}/cmdline-tools/latest/bin/sdkmanager" ]]; then
        echo "==> Fetching latest Android command-line tools..."
        URL="$(curl -fsSL https://developer.android.com/studio | grep -oE 'https://dl\.google\.com/android/repository/commandlinetools-linux-[0-9]+_latest\.zip' | head -n 1)"
        TMPZIP="$(mktemp --suffix=.zip)"
        TMPDIR="$(mktemp -d)"
        trap 'rm -rf "${TMPZIP}" "${TMPDIR}"' EXIT
        curl -fsSLo "${TMPZIP}" "${URL}"
        unzip -q "${TMPZIP}" -d "${TMPDIR}"
        rm -rf "${SDK_DIR}/cmdline-tools/latest"
        mv "${TMPDIR}/cmdline-tools" "${SDK_DIR}/cmdline-tools/latest"
    fi
    export ANDROID_HOME="${SDK_DIR}"
    yes | "${SDK_DIR}/cmdline-tools/latest/bin/sdkmanager" --licenses || true
    "${SDK_DIR}/cmdline-tools/latest/bin/sdkmanager" \
        "platform-tools" \
        "platforms;android-35" \
        "build-tools;35.0.0" \
        "cmake;3.31.5" \
        "ndk;27.2.12479018"

# Create a CUDA nvcc development Distrobox with NVIDIA GPU passthrough
setup-cuda-distrobox:
    #!/usr/bin/env bash
    set -euo pipefail
    if distrobox list --no-color | awk '{print $3}' | grep -qx 'cuda-dev'; then
        echo "Distrobox 'cuda-dev' already exists. Enter with: distrobox enter cuda-dev"
        exit 0
    fi
    distrobox create \
        --name cuda-dev \
        --image docker.io/nvidia/cuda:12.8.1-devel-ubuntu24.04 \
        --nvidia \
        --yes
    echo "Created 'cuda-dev'. Enter with: distrobox enter cuda-dev"

# Add current user to libvirt, kvm, plugdev, and input groups (KVM, OpenRazer, ydotool/dotool)
setup-virt-groups:
    #!/usr/bin/env bash
    set -euo pipefail
    sudo usermod -aG libvirt,kvm,plugdev,input "${USER}"
    systemctl --user enable --now openrazer-daemon.service || true
    echo "Added ${USER} to libvirt, kvm, plugdev, and input groups. Log out and back in to apply."

# Install Warehouse and Gear Lever from Flathub (also auto-installed on first online boot)
setup-flatpak-tools:
    #!/usr/bin/env bash
    set -euo pipefail
    flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    flatpak install --system --noninteractive -y flathub io.github.flattool.Warehouse it.mijorus.gearlever

# Show automated beesd Btrfs deduplication timer status and configs
bees-status:
    #!/usr/bin/env bash
    set -euo pipefail
    systemctl list-timers 'beesd@*' --all
    ls -la /etc/bees/ 2>/dev/null || echo "No /etc/bees configs yet."

# Download XERJ local neural query model bundle (~390 MiB) into ~/.local/share/xerj/model
setup-xerj-model:
    #!/usr/bin/env bash
    set -euo pipefail
    curl -fsSL https://xerj.org/get | sh -s -- --with-model

# Configure local-only Rex user server (Unix socket only; no remote listeners)
setup-rex-local:
    #!/usr/bin/env bash
    set -euo pipefail
    rex server install
    echo "Rex local user server configured. Launch Rex Rune from your application menu."

# Update all runtime-updatable user-layer tools without rebooting
update-user-tools:
    #!/usr/bin/env bash
    set -euo pipefail
    mise upgrade
    if command -v claude >/dev/null 2>&1; then
        claude update || true
    fi
    if command -v superwhisper >/dev/null 2>&1; then
        superwhisper update apply || true
    fi
