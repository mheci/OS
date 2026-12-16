#!/usr/bin/env bash
# Install multi-stage llama.cpp CUDA binaries + minimal CUDA/NCCL runtime libs, and Godot desktop icon.
set -euox pipefail

echo "::group::04 — Install native llama.cpp CUDA"
trap 'echo "::endgroup::"' EXIT

# --- Native llama.cpp CUDA (from ghcr.io/ggml-org/llama.cpp:full-cuda) ---
mkdir -p /usr/lib64/llama-cpp

# Copy llama.cpp shared libraries
cp -av /tmp/llama-cpp/app/lib*.so* /usr/lib64/llama-cpp/

# Copy minimal CUDA & NCCL runtime shared libraries (cudart, cublas, cublasLt, nccl)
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

# Copy llama.cpp ELF executables into /usr/bin
for bin in /tmp/llama-cpp/app/llama-*; do
    if [[ -f "${bin}" && -x "${bin}" && "${bin}" != *.sh && "${bin}" != *.py ]]; then
        install -m 0755 "${bin}" "/usr/bin/$(basename "${bin}")"
    fi
done

# Register private library dir with ldconfig
printf '%s\n' '/usr/lib64/llama-cpp' > /etc/ld.so.conf.d/llama-cpp.conf
ldconfig

# Hard check: fail CI immediately if llama-server or libggml-cuda has unresolved shared libraries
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

# Fetch official Godot icon for the mise-backed Godot desktop entry
mkdir -p /usr/share/icons/hicolor/scalable/apps
curl -fsSLo /usr/share/icons/hicolor/scalable/apps/godot.svg \
    https://raw.githubusercontent.com/godotengine/godot/master/editor/icons/Godot.svg

# --- SCSKiller (Shader Compilation Stutter Killer) ---
# Extract official Linux AppImage into immutable /opt/scskiller (runs natively without FUSE overhead)
echo "==> Downloading & extracting SCSKiller..."
curl -fsSLo /tmp/SCSKiller-x86_64.AppImage \
    https://github.com/BlueHeisenberg/SCSKiller/releases/latest/download/SCSKiller-x86_64.AppImage
chmod +x /tmp/SCSKiller-x86_64.AppImage
mkdir -p /tmp/scskiller-extract /opt/scskiller
(
    cd /tmp/scskiller-extract
    timeout 60 /tmp/SCSKiller-x86_64.AppImage --appimage-extract >/dev/null
)
cp -a /tmp/scskiller-extract/squashfs-root/. /opt/scskiller/
chmod -R a+rX /opt/scskiller
chmod 0755 /opt/scskiller/AppRun
ln -sf /opt/scskiller/AppRun /usr/bin/scskiller

# Install SCSKiller icon if bundled in the AppImage
SCS_ICON="$(find /opt/scskiller -maxdepth 2 -type f \( -name '*.png' -o -name '*.svg' \) | head -n 1 || true)"
if [[ -n "${SCS_ICON}" ]]; then
    mkdir -p /usr/share/pixmaps
    cp -f "${SCS_ICON}" "/usr/share/pixmaps/scskiller.${SCS_ICON##*.}"
fi

# --- XERJ (local hybrid search & AI agent memory Rust binary) ---
echo "==> Downloading & verifying XERJ..."
XERJ_TAG="$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/xerj-org/xerj/releases/latest | awk -F/ '{print $NF}')"
if [[ -z "${XERJ_TAG}" || "${XERJ_TAG}" == "latest" ]]; then
    echo "ERROR: Could not resolve latest XERJ release tag" >&2
    exit 1
fi
XERJ_VER="${XERJ_TAG#v}"
XERJ_ARCHIVE="xerj-${XERJ_VER}-x86_64-unknown-linux-musl.tar.gz"
XERJ_BASE_URL="https://github.com/xerj-org/xerj/releases/download/${XERJ_TAG}"
curl -fsSLo "/tmp/${XERJ_ARCHIVE}" "${XERJ_BASE_URL}/${XERJ_ARCHIVE}"
curl -fsSLo "/tmp/${XERJ_ARCHIVE}.sha256" "${XERJ_BASE_URL}/${XERJ_ARCHIVE}.sha256"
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
/usr/bin/xerj --version

# Refresh font cache for newly installed Nerd Fonts
fc-cache -f || true
