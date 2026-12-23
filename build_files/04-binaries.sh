#!/usr/bin/env bash
# Install all non-RPM host binaries, verified native release RPMs, and official AppImages extracted to /opt.
set -euox pipefail

echo "::group::04 — Install host binaries & desktop apps"
trap 'echo "::endgroup::"' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib-build.sh
source "${SCRIPT_DIR}/lib-build.sh"

# --- Native llama.cpp CUDA (from ghcr.io/ggml-org/llama.cpp:full-cuda) ---
mkdir -p /usr/lib64/llama-cpp

cp -av /tmp/llama-cpp/app/lib*.so* /usr/lib64/llama-cpp/

shopt -s nullglob
CUDA_LIBS=(
    /tmp/llama-cpp/cuda-lib64/libcudart.so*
    /tmp/llama-cpp/cuda-lib64/libcublas.so*
    /tmp/llama-cpp/cuda-lib64/libcublasLt.so*
    /tmp/llama-cpp/cuda-lib64/libnccl.so*
    /tmp/llama-cpp/ubuntu-lib/libnccl.so*
)
shopt -u nullglob
cp -av "${CUDA_LIBS[@]}" /usr/lib64/llama-cpp/

for bin in /tmp/llama-cpp/app/llama-*; do
    if [[ -f "${bin}" && -x "${bin}" && "${bin}" != *.sh && "${bin}" != *.py ]]; then
        install -m 0755 "${bin}" "/usr/bin/$(basename "${bin}")"
    fi
done

printf '%s\n' '/usr/lib64/llama-cpp' > /etc/ld.so.conf.d/llama-cpp.conf
ldconfig

echo "==> Verifying llama.cpp & CUDA backend shared library resolution..."
for target in /usr/bin/llama-server /usr/lib64/llama-cpp/libggml-cuda.so; do
    if [[ -e "${target}" ]]; then
        ldd "${target}"
        if ldd "${target}" | grep -q "not found"; then
            echo "ERROR: Unresolved shared libraries in ${target}!" >&2
            exit 1
        fi
    fi
done

# --- Official Superlogical Rex server/CLI (local Unix socket use; no remote daemon enabled) ---
echo "==> Installing Superlogical Rex CLI/server..."
fetch_url "https://pkgs.superlogical.com/rex/install.sh" /tmp/rex-install.sh
sh /tmp/rex-install.sh
rm -f /tmp/rex-install.sh

# --- Godot icon for the mise-backed Godot desktop entry ---
mkdir -p /usr/share/icons/hicolor/scalable/apps
fetch_url "https://raw.githubusercontent.com/godotengine/godot/master/editor/icons/Godot.svg" \
    /usr/share/icons/hicolor/scalable/apps/godot.svg

# --- SCSKiller (official Linux AppImage, SHA-256 verified, extracted into /opt/scskiller) ---
echo "==> Downloading & verifying SCSKiller..."
SCS_TAG="$(resolve_github_latest_tag BlueHeisenberg/SCSKiller)"
SCS_BASE="https://github.com/BlueHeisenberg/SCSKiller/releases/download/${SCS_TAG}"
fetch_url "${SCS_BASE}/SCSKiller-x86_64.AppImage" /tmp/SCSKiller-x86_64.AppImage
fetch_url "${SCS_BASE}/SHA256SUMS-linux.txt" /tmp/scskiller-SHA256SUMS.txt
(
    cd /tmp
    grep 'SCSKiller-x86_64.AppImage$' scskiller-SHA256SUMS.txt | sha256sum -c -
)
extract_appimage_to_opt /tmp/SCSKiller-x86_64.AppImage scskiller scskiller
rm -f /tmp/scskiller-SHA256SUMS.txt

# --- XERJ (local hybrid search & AI agent memory static Rust binary, SHA-256 verified) ---
echo "==> Downloading & verifying XERJ..."
XERJ_TAG="$(resolve_github_latest_tag xerj-org/xerj)"
XERJ_VER="${XERJ_TAG#v}"
XERJ_ARCHIVE="xerj-${XERJ_VER}-x86_64-unknown-linux-musl.tar.gz"
XERJ_BASE_URL="https://github.com/xerj-org/xerj/releases/download/${XERJ_TAG}"
fetch_url "${XERJ_BASE_URL}/${XERJ_ARCHIVE}" "/tmp/${XERJ_ARCHIVE}"
fetch_url "${XERJ_BASE_URL}/${XERJ_ARCHIVE}.sha256" "/tmp/${XERJ_ARCHIVE}.sha256"
(
    cd /tmp
    sha256sum -c "${XERJ_ARCHIVE}.sha256"
)
mkdir -p /tmp/xerj-extract
tar -xzf "/tmp/${XERJ_ARCHIVE}" -C /tmp/xerj-extract
XERJ_BIN="$(find /tmp/xerj-extract -type f -name 'xerj' | head -n 1)"
if [[ -z "${XERJ_BIN}" ]]; then
    echo "ERROR: Could not locate xerj binary after extraction" >&2
    exit 1
fi
install -m 0755 "${XERJ_BIN}" /usr/bin/xerj
rm -rf /tmp/xerj-extract "/tmp/${XERJ_ARCHIVE}" "/tmp/${XERJ_ARCHIVE}.sha256"
/usr/bin/xerj --version

# --- OpenCode Desktop (official native RPM, SHA-256 verified) ---
echo "==> Downloading & installing OpenCode Desktop RPM..."
OPENCODE_TAG="$(resolve_github_latest_tag anomalyco/opencode)"
OPENCODE_BASE="https://github.com/anomalyco/opencode/releases/download/${OPENCODE_TAG}"
OPENCODE_RPM="opencode-desktop-linux-x86_64.rpm"
fetch_url "${OPENCODE_BASE}/${OPENCODE_RPM}" "/tmp/${OPENCODE_RPM}"
fetch_url "${OPENCODE_BASE}/SHA256SUMS" /tmp/opencode-SHA256SUMS
(
    cd /tmp
    grep " ${OPENCODE_RPM}\$" opencode-SHA256SUMS | sha256sum -c -
)
dnf5_retry -y install "/tmp/${OPENCODE_RPM}"
if ! command -v opencode-desktop >/dev/null 2>&1; then
    OPENCODE_BIN="$(rpm -qlp "/tmp/${OPENCODE_RPM}" | grep -E '^/usr/bin/' | head -n 1 || true)"
    if [[ -n "${OPENCODE_BIN}" ]]; then
        ln -sf "${OPENCODE_BIN}" /usr/bin/opencode-desktop
    fi
fi
rm -f "/tmp/${OPENCODE_RPM}" /tmp/opencode-SHA256SUMS

# --- BrowserOS (official Linux AppImage, SHA-256 verified, extracted into /opt/browseros) ---
echo "==> Downloading & verifying BrowserOS..."
BROWSEROS_META="/tmp/browseros-release.json"
fetch_url "https://api.github.com/repos/browseros-ai/BrowserOS/releases/latest" "${BROWSEROS_META}"
BROWSEROS_URL="$(jq -r '.assets[] | select(.name | test("x64\\.AppImage$")) | .browser_download_url' "${BROWSEROS_META}" | head -n 1)"
BROWSEROS_NAME="$(jq -r '.assets[] | select(.name | test("x64\\.AppImage$")) | .name' "${BROWSEROS_META}" | head -n 1)"
BROWSEROS_SUMS_URL="$(jq -r '.assets[] | select(.name == "SHA256SUMS.txt") | .browser_download_url' "${BROWSEROS_META}" | head -n 1)"
if [[ -z "${BROWSEROS_URL}" || "${BROWSEROS_URL}" == "null" ]]; then
    echo "ERROR: Could not locate BrowserOS x64 AppImage in latest release" >&2
    exit 1
fi
fetch_url "${BROWSEROS_URL}" "/tmp/${BROWSEROS_NAME}"
if [[ -n "${BROWSEROS_SUMS_URL}" && "${BROWSEROS_SUMS_URL}" != "null" ]]; then
    fetch_url "${BROWSEROS_SUMS_URL}" /tmp/browseros-SHA256SUMS.txt
    if grep -q "${BROWSEROS_NAME}" /tmp/browseros-SHA256SUMS.txt; then
        (
            cd /tmp
            grep "${BROWSEROS_NAME}" browseros-SHA256SUMS.txt | sha256sum -c -
        )
    fi
    rm -f /tmp/browseros-SHA256SUMS.txt
fi
extract_appimage_to_opt "/tmp/${BROWSEROS_NAME}" browseros browseros
rm -f "${BROWSEROS_META}"

# --- T3 Code Desktop (official Linux AppImage, SHA-256 verified, extracted into /opt/t3code) ---
echo "==> Downloading & verifying T3 Code Desktop..."
T3_TAG="$(resolve_github_latest_tag pingdotgg/t3code)"
T3_BASE="https://github.com/pingdotgg/t3code/releases/download/${T3_TAG}"
fetch_url "${T3_BASE}/T3-Code-x86_64.AppImage" /tmp/T3-Code-x86_64.AppImage
fetch_url "${T3_BASE}/SHA256SUMS" /tmp/t3-SHA256SUMS
(
    cd /tmp
    grep 'T3-Code-x86_64.AppImage$' t3-SHA256SUMS | sha256sum -c -
)
extract_appimage_to_opt /tmp/T3-Code-x86_64.AppImage t3code t3code
rm -f /tmp/t3-SHA256SUMS

# Refresh font cache for newly installed Nerd Fonts
fc-cache -f || true
