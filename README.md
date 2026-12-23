# mheci/OS

[![Build container image](https://github.com/mheci/OS/actions/workflows/build.yml/badge.svg)](https://github.com/mheci/OS/actions/workflows/build.yml)
[![Cleanup old GHCR images](https://github.com/mheci/OS/actions/workflows/clean.yml/badge.svg)](https://github.com/mheci/OS/actions/workflows/clean.yml)

Custom [bootc](https://github.com/bootc-dev/bootc) desktop OS image built on **Universal Blue Fedora Kinoite 45 (KDE Plasma)** with the **Open Gaming Collective (OGC)** kernel, **NVIDIA Open** drivers, hybrid **CUDA / `llama.cpp`**, native gaming/dev/Android/AI agent toolchains, and fully autonomous CI.

- **OCI Images:**
  - Primary (KDE Plasma): `ghcr.io/mheci/os:latest` (`ghcr.io/ublue-os/kinoite-main:45`)
  - Secondary (SwayWM): `ghcr.io/mheci/os-sway:latest` (`ghcr.io/ublue-os/base-main:45` + SwayWM, `greetd`/`tuigreet`, `waybar`, `mako`, `fuzzel`, `xdg-desktop-portal-wlr`)
- **Build & Update Cadence:** Daily CI rebuilds (10:05 UTC) + push to `main`, rechunked via `chunkah`, signed and verified with Cosign (`cosign.pub`); desktop automatic OS update checks are capped to **weekly** (Sundays 04:00 local time via `rpm-ostreed-automatic.timer.d/zz-weekly-updates.conf`)

---

## Integrations & Stack

### Base, Kernel, GPU & Display
- **Base OS:** `ghcr.io/ublue-os/kinoite-main:45` (immutable `/opt` enabled for `/opt`-installing native RPMs)
- **Kernel & Kmods:** `ublue-os/akmods:ogc-45` + `akmods-extra:ogc-45` (`openrazer`, `v4l2loopback`, `xone`, `kvmfr`, `zenergy`, `nct6687d`, `ryzen_smu`, `gcadapter_oc`, `new-lg4ff`)
- **NVIDIA & Multi-GPU:**
  - `ublue-os/akmods-nvidia-open:ogc-45` (matched `nvidia-open` driver, CUDA runtime libs, NVIDIA Container Toolkit / CDI, 32-bit multilib, `libva-nvidia-driver`)
  - [cardwire](https://github.com/OpenGamingCollective/cardwire) + `cardwire-gui` (`cardwired.service`, replacing `switcheroo-control` & `supergfxctl`)
  - **LACT** (`lact` + `lactd.service`) for GPU fan/power/clock control
  - **HDR & VRR:** Native KDE Plasma 6 Wayland HDR/VRR + `ENABLE_HDR_WSI=1` + [ScopeBuddy](https://github.com/OpenGamingCollective/ScopeBuddy) (`scopebuddy` / `scb`, `SCB_AUTO_RES=1`, `SCB_AUTO_HDR=1`, `SCB_AUTO_VRR=1`)
  - **Shader Caching & HW Decode:** System-wide VA-API (`LIBVA_DRIVER_NAME=nvidia`, `NVD_BACKEND=direct`, `MOZ_DISABLE_RDD_SANDBOX=1`), 100 GiB NVIDIA (`__GL_SHADER_DISK_CACHE_SIZE=107374182400`) and Mesa (`100G`) persistent shader caches
- **CPU Scheduler:** `scx-scheds` + `scx-tools` (Terra) with `scx_loader.service` defaulting to **`scx_lavd`**
- **Kernel Arguments (`10-nvidia-kargs.toml`):** `nvidia-drm.modeset=1`, `nvidia-drm.fbdev=1`, `processor.max_cstate=1`, `nvme_core.default_ps_max_latency_us=0` (NVMe APST disabled)

### System Reliability & Storage Automation
- **Automatic Boot Health & Rollback (`greenboot-rs`):** Fedora `greenboot` + `greenboot-default-health-checks` with `greenboot-healthcheck.service` & `greenboot-set-rollback-trigger.service` enabled, offline-safe desktop config (`01_repository_dns_check.sh` disabled), a required NVIDIA kernel-module check (`10_nvidia_kmod_check.sh`) that rolls back failed GPU/kernel updates automatically, and a non-fatal service-status check (`10_services_check.sh`)
- **OOM Handling:** **`earlyoom`** (replacing `systemd-oomd`) + **16 GB `zstd` zram** (`zram-generator.conf`), tuned for 32 GB RAM with `AND` thresholds (`1.6 GB` SIGTERM / `800 MB` SIGKILL), protecting Plasma/Wayland/PipeWire/terminals/daemons while sacrificing runaway compilers, browser tabs, Gradle, or `llama-server` first
- **Btrfs Deduplication (`bees`):** Automated `bees-autodetect.service` + daily `beesd@.timer` (30m timeout, idle I/O, bounded RAM guard) to deduplicate Wine/Proton prefixes on Btrfs `/` and `/var/home`, plus `compsize`
- **Sysctls (`99-desktop-tuning.conf`):** `vm.max_map_count=2147483642`, high `inotify` watches (`524288`), zram-optimal `vm.swappiness=100` / `vm.page-cluster=0`

### Hybrid CUDA & Local AI
- **Host Native `llama.cpp` CUDA:** Multi-stage extraction from `ghcr.io/ggml-org/llama.cpp:full-cuda` into `/usr/bin/llama-*` + `/usr/lib64/llama-cpp/` (bundling `libcudart`, `libcublas`, `libcublasLt`, `libnccl`), verified with `ldd` in CI
- **XERJ ([xerj.org](https://xerj.org)):** Static Rust hybrid search & persistent AI agent memory binary installed natively at `/usr/bin/xerj` (plus `ujust setup-xerj-model` for the optional local neural query model bundle)
- **Full `nvcc` CUDA Dev:** Containerized via Podman CDI + `ujust setup-cuda-distrobox`

### Gaming, Capture & Peripherals
- **Launchers & Layers (Terra / Fedora native RPMs, no GameMode):** `steam`, `faugus-launcher`, `heroic-games-launcher`, `lutris`, `terra-gamescope` (+ `x86_64`/`i686` libs), `terra-mangohud` (`x86_64`/`i686`), `ScopeBuddy`, `protonplus`, `steam-devices`
- **Shader Pre-compilation:** [SCSKiller](https://github.com/BlueHeisenberg/SCSKiller) (official Linux AppImage, SHA-256 verified, extracted natively into `/opt/scskiller`)
- **Capture & Creative:** `obs-studio` (NVENC) + [OBS VkCapture](https://github.com/nowrep/obs-vkcapture) (`obs-studio-plugin-vkcapture` + 64/32-bit hook libs), `blender`, `vesktop`
- **Peripherals:** Signed `kmod-openrazer` + `openrazer-daemon` + `python3-openrazer` + `polychromatic`

### Game Dev, Android Dev, Native Runtimes & Agent CLI Tools
- **Game & Android Dev (Host):** `unityhub` (official RPM repo), `.NET 10 SDK` (`dotnet-sdk-10.0`), `android-studio`, `android-tools` (`adb`/`fastboot`), `android-udev-rules`, `scrcpy`, OpenJDK 25, global `ANDROID_HOME=~/Android/Sdk`, KVM/QEMU + `libvirt` + `virt-manager` + `edk2-ovmf` + `swtpm`
- **Native Runtimes (on `/usr/bin` for non-interactive agent tool calls):** `bun`, `deno`, `nodejs`/`npm`/`npx`, `uv`/`uvx`
- **C/C++/Rust/Iced/Flutter Build Headers & `containers.dev`:** `gcc`, `g++`, `clang`, `mold`, `cmake`, `ninja-build`, `pkgconf`, Wayland/Vulkan/xkbcommon/fontconfig/OpenSSL/GTK3/xz `-devel`, `podman-docker` + `podman.socket`, `distrobox`
- **CLI & Scripting Suite:** `mise`, `starship`, `fastfetch`, `curl`, `aria2` (`aria2c`), `mpv`, `wl-clipboard`, `ydotool` (+ `/dev/uinput` udev rule), `jq`, `yq`, `ripgrep`, `fd-find`, `bat`, `eza`, `fzf`, `zoxide`, `btop`, `tree`, `bc`, `socat`, `rsync`, `7zip`, `lsof`, `strace`, `bind-utils`, `nmap-ncat`, `sqlite`, `poppler-utils`, `ImageMagick`, `ShellCheck`, `hyperfine`, `git`, `gh`, `tmux`

### Desktop, Browsers, Media, Security & Fonts
- **Browsers:** Native `firefox`, `zen-browser` (Terra), `brave-origin` (Brave RPM repo), **BrowserOS** (official AppImage, SHA-256 verified, extracted to `/opt/browseros`)
- **AI Desktop Clients (native-first):** **OpenCode Desktop** (official SHA-256 verified RPM), **T3 Code Desktop** (official SHA-256 verified AppImage extracted to `/opt/t3code`), **Rex** + [Rex Rune](https://github.com/shuv1337/rex-rune) (local-only Unix socket)
- **Multimedia & Security (native RPMs):** `mpv`, `strawberry`, `lollypop`, `keepassxc` (plus `ujust setup-keepassxc-brave` for Brave-Origin native messaging)
- **Terminals & Prompt:** `kitty`, `starship`
- **Nerd Fonts (Terra):** JetBrainsMono, FiraCode, CascadiaCode, GeistMono, Hack, Meslo, and NerdFontsSymbolsOnly
- **Desktop & Codecs:** `kde-connect` (firewalld service enabled), full Negativo17 codecs (`ffmpeg`, GStreamer `good`/`bad`/`ugly`/`libav`/`vaapi`) & KDE thumbnailers (`ffmpegthumbs`, `kdegraphics-thumbnailers`, `kf6-kimageformats`, `qt6-qtimageformats`), `fcitx5` + `fcitx5-qt` + `minisign` (Superwhisper KDE Plasma prerequisites)
- **Flatpak Policy:** `flatpak` binary is shipped available with **zero preinstalled Flatpak packages** (no `flathub-tools.service` or `flatseal`)

### Runtime-Updatable User Layer (`ujust` + `mise`)
Managed in `system_files/usr/share/ublue-os/just/60-custom.just` so fast-moving tools update without OS rebuilds or reboots:
- **`mise` globals:** `node@lts`, `bun`, `rust`, `java@temurin-21`, `flutter`, `gradle`, `kotlin`, `godot` (standard GDScript), `ruff`, `ty`, `shfmt`, `opencode`, `codex`, `t3code`, `@devcontainers/cli`
- **Self-updating native `~/.local` apps:** `claude-code`, `zed`, `superwhisper` (official Linux installer), `antigravity` helper (`ujust setup-antigravity <tarball>`)
- **Writable SDKs & Containers:** Android cmdline-tools/NDK/CMake into `~/Android/Sdk`, `cuda-dev` Distrobox (`nvidia/cuda:12.8.1-devel-ubuntu24.04`), `ujust setup-unsloth` (Python 3.13 + `uv` inside `cuda-dev`), local `rex server install`, `ujust setup-keepassxc-brave`, and user groups (`libvirt`, `kvm`, `plugdev`, `input`)
- **Diagnostics & Workload Modes:** `ujust doctor` (GPU, core daemons, `greenboot`, `beesd`, shader caches, Flatpak policy, KeePassXC bridge) and `ujust gpu-mode <game|ai|status>` (stops `llama-server`/`unsloth` to free VRAM and switches `scxctl` profile)

---

## Install & First Boot

### Switch from an Existing Fedora Atomic / uBlue System
```bash
# Primary KDE Plasma image:
sudo bootc switch ghcr.io/mheci/os:latest

# Or secondary SwayWM image:
sudo bootc switch ghcr.io/mheci/os-sway:latest

systemctl reboot
```

### First-Boot Setup
```bash
# If Secure Boot is enabled:
ujust enroll-secure-boot-key

# Provision user-layer AI agents, mise runtimes, Superwhisper, Android SDK, Rex local server, CUDA Distrobox, and groups:
ujust setup-all

# Update all user-layer tools anytime without rebooting:
ujust update-user-tools
```

### Verify Image Signature
```bash
cosign verify --new-bundle-format=false --key cosign.pub ghcr.io/mheci/os:latest
```

---

## Autonomous CI

- **Pre-flight `lint` job:** Runs `just lint` (`just check`, `shellcheck` across all scripts including extensionless `bees-autodetect`, and `actionlint`) before any container build.
- **Build, Lint & Smoke Test (`build.yml`):** Builds the image, runs `bootc container lint`, invokes the shared `just smoke-test` (`build_files/verify-image.sh` + `build_files/manifest/expectations.env` + variant adapters) including a `greenboot` dry-run and zero-preinstalled-Flatpaks assertion, skips `chunkah` rechunking on PRs, and verifies the published Cosign signature against `cosign.pub`.
- **Weekly QEMU Smoke-Boot (`smoke-boot.yml`):** Builds a `qcow2` via `bootc-image-builder` every Sunday at 06:30 UTC (or on `workflow_dispatch`) and boots it headlessly in QEMU to verify kernel and systemd startup without panics or emergency mode.
- **Self-Closing Failure Alerts:** Scheduled daily build failures automatically open/update a single `ci-failure` GitHub Issue and close it on the next passing `main` build.
- **Dependency Automation (`renovate.json5`):** Mend Renovate groups GitHub Actions and `cosign-release` updates into one weekly auto-merging PR (`ci(deps):`), keeps `Containerfile` floating tags unpinned, and opens a manual-review PR only on major `FEDORA_VERSION` upgrades.
- **GHCR Retention (`clean.yml`):** Weekly pruning removes untagged/orphaned artifacts and images older than 30 days across `os` and `os-sway` while keeping at least the last 14 tagged builds per image for `bootc` rollbacks.
- **Bare-Metal ISO (`build-disk.yml`):** Trigger manually via `workflow_dispatch` to generate `qcow2` and KDE `anaconda-iso` artifacts wired to `ghcr.io/mheci/os:latest` (`disk_config/iso.toml`).
