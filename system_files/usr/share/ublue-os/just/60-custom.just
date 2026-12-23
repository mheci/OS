# mheci/OS user-layer setup, diagnostics & maintenance recipes (runtime-updatable without rebooting)

# Run all recommended mheci/OS first-boot user-layer setups
setup-all:
    ujust setup-virt-groups
    ujust setup-ai-tools
    ujust setup-superwhisper
    ujust setup-android-sdk
    ujust setup-rex-local
    ujust setup-keepassxc-brave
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
    echo "==> Note: OpenCode Desktop, BrowserOS, T3 Code Desktop, and Rex are pre-baked natively in the OS image."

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

# Install Unsloth inside the cuda-dev Distrobox (Python 3.13 + CUDA 12.8)
setup-unsloth:
    #!/usr/bin/env bash
    set -euo pipefail
    ujust setup-cuda-distrobox
    distrobox enter cuda-dev -- bash -euo pipefail -c '
        if ! command -v uv >/dev/null 2>&1; then
            curl -LsSf https://astral.sh/uv/install.sh | sh
            export PATH="${HOME}/.local/bin:${PATH}"
        fi
        mkdir -p "${HOME}/.local/share/unsloth"
        uv venv "${HOME}/.local/share/unsloth/venv" --python 3.13
        uv pip install --python "${HOME}/.local/share/unsloth/venv/bin/python" unsloth --torch-backend=auto
        echo "Unsloth installed at ~/.local/share/unsloth/venv (run inside cuda-dev Distrobox)."
    '

# Link KeePassXC browser native-messaging manifest for Brave-Origin (separate config dir from Brave-Browser)
setup-keepassxc-brave:
    #!/usr/bin/env bash
    set -euo pipefail
    SRC="${HOME}/.config/BraveSoftware/Brave-Browser/NativeMessagingHosts/org.keepassxc.keepassxc_browser.json"
    ALT_SRC="/etc/chromium/native-messaging-hosts/org.keepassxc.keepassxc_browser.json"
    DEST_DIR="${HOME}/.config/BraveSoftware/Brave-Origin/NativeMessagingHosts"
    mkdir -p "${DEST_DIR}"
    if [[ -f "${SRC}" ]]; then
        ln -sf "${SRC}" "${DEST_DIR}/org.keepassxc.keepassxc_browser.json"
        echo "Linked KeePassXC native-messaging manifest from ${SRC} -> ${DEST_DIR}/"
    elif [[ -f "${ALT_SRC}" ]]; then
        ln -sf "${ALT_SRC}" "${DEST_DIR}/org.keepassxc.keepassxc_browser.json"
        echo "Linked KeePassXC native-messaging manifest from ${ALT_SRC} -> ${DEST_DIR}/"
    else
        echo "Enable Browser Integration in KeePassXC (for Brave) first, then re-run 'ujust setup-keepassxc-brave'." >&2
        exit 1
    fi

# Add current user to libvirt, kvm, plugdev, and input groups (KVM, OpenRazer, ydotool)
setup-virt-groups:
    #!/usr/bin/env bash
    set -euo pipefail
    sudo usermod -aG libvirt,kvm,plugdev,input "${USER}"
    systemctl --user enable --now openrazer-daemon.service || true
    echo "Added ${USER} to libvirt, kvm, plugdev, and input groups. Log out and back in to apply."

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

# Toggle GPU/scheduler workload mode: game (stops llama-server/unsloth & switches scx to gaming), ai, or status
gpu-mode mode="status":
    #!/usr/bin/env bash
    set -euo pipefail
    MODE="{{ mode }}"
    case "${MODE}" in
        game)
            echo "==> Switching to GAME mode..."
            for proc in llama-server unsloth; do
                if pgrep -f "${proc}" >/dev/null 2>&1; then
                    echo "Stopping ${proc} to free VRAM..."
                    pkill -TERM -f "${proc}" || true
                fi
            done
            if command -v scxctl >/dev/null 2>&1; then
                scxctl switch --sched lavd --mode gaming || true
            fi
            sleep 1
            if command -v nvidia-smi >/dev/null 2>&1; then
                nvidia-smi --query-gpu=name,memory.used,memory.free,power.draw --format=csv,noheader
            fi
            ;;
        ai)
            echo "==> Switching to AI mode..."
            if command -v scxctl >/dev/null 2>&1; then
                scxctl switch --sched lavd --mode auto || true
            fi
            if command -v nvidia-smi >/dev/null 2>&1; then
                nvidia-smi --query-gpu=name,memory.used,memory.free,power.draw --format=csv,noheader
            fi
            ;;
        status)
            if command -v nvidia-smi >/dev/null 2>&1; then
                echo "GPU:"
                nvidia-smi --query-gpu=name,driver_version,memory.used,memory.total,utilization.gpu,power.draw --format=csv,noheader
            fi
            if command -v scxctl >/dev/null 2>&1; then
                echo "Scheduler:"
                scxctl get || true
            fi
            echo "Running AI processes:"
            pgrep -af 'llama-server|unsloth' || echo "  (none)"
            ;;
        *)
            echo "Usage: ujust gpu-mode <game|ai|status>" >&2
            exit 1
            ;;
    esac

# Run unified OS health diagnostics (GPU, daemons, greenboot, beesd, shader cache, Flatpak policy, KeePassXC bridge)
doctor:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "=== mheci/OS doctor ==="
    echo "--- GPU & CUDA ---"
    if command -v nvidia-smi >/dev/null 2>&1; then
        nvidia-smi --query-gpu=name,driver_version,memory.used,memory.total --format=csv,noheader || echo "WARN: nvidia-smi failed"
    else
        echo "MISSING: nvidia-smi"
    fi
    echo "--- Core Daemons ---"
    if [[ -f /usr/share/mheci-os/core-daemons.list ]]; then
        while IFS= read -r svc; do
            [[ -z "${svc}" || "${svc}" == \#* ]] && continue
            state="$(systemctl is-active "${svc}" 2>/dev/null || echo inactive)"
            printf '  %-24s %s\n' "${svc}" "${state}"
        done </usr/share/mheci-os/core-daemons.list
    fi
    echo "--- Greenboot ---"
    if [[ -x /usr/libexec/greenboot/greenboot ]]; then
        echo "  greenboot-rs binary: ok"
        /usr/lib/greenboot/check/required.d/10_nvidia_kmod_check.sh || true
    else
        echo "  MISSING: /usr/libexec/greenboot/greenboot"
    fi
    echo "--- beesd Btrfs Dedup ---"
    systemctl list-timers 'beesd@*' --all --no-pager 2>/dev/null || echo "  (no timers)"
    echo "--- Flatpak Policy (expect 0 preinstalled) ---"
    if command -v flatpak >/dev/null 2>&1; then
        COUNT="$(flatpak list --app --columns=application 2>/dev/null | wc -l || echo 0)"
        echo "  installed flatpak apps: ${COUNT}"
    fi
    echo "--- KeePassXC / Brave-Origin Bridge ---"
    BRIDGE="${HOME}/.config/BraveSoftware/Brave-Origin/NativeMessagingHosts/org.keepassxc.keepassxc_browser.json"
    if [[ -e "${BRIDGE}" ]]; then
        echo "  Brave-Origin native messaging: ok"
    else
        echo "  Brave-Origin native messaging: not linked (run 'ujust setup-keepassxc-brave')"
    fi
    echo "--- Shader Caches ---"
    echo "  __GL_SHADER_DISK_CACHE_SIZE=${__GL_SHADER_DISK_CACHE_SIZE:-unset}"
    echo "  MESA_SHADER_CACHE_MAX_SIZE=${MESA_SHADER_CACHE_MAX_SIZE:-unset}"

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
