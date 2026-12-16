#!/usr/bin/env bash
# Install multi-stage llama.cpp CUDA binaries + minimal CUDA runtime libs, and latest Godot .NET.
set -euox pipefail

echo "::group::04 — Install native llama.cpp CUDA & Godot .NET"
trap 'echo "::endgroup::"' EXIT

# --- 1. Native llama.cpp CUDA (from ghcr.io/ggml-org/llama.cpp:full-cuda) ---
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

# --- 2. Godot .NET (latest stable upstream release via redirect — avoids api.github.com 403 rate limits) ---
GODOT_TAG="$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/godotengine/godot/releases/latest | awk -F/ '{print $NF}')"
if [[ -z "${GODOT_TAG}" || "${GODOT_TAG}" == "latest" ]]; then
    echo "ERROR: Could not resolve latest Godot release tag" >&2
    exit 1
fi
GODOT_URL="https://github.com/godotengine/godot/releases/download/${GODOT_TAG}/Godot_v${GODOT_TAG}_mono_linux_x86_64.zip"

echo "==> Downloading Godot .NET from ${GODOT_URL}"
curl -fsSLo /tmp/godot-dotnet.zip "${GODOT_URL}"
mkdir -p /tmp/godot-extract /usr/lib/godot-dotnet
unzip -q /tmp/godot-dotnet.zip -d /tmp/godot-extract

# Move extracted top-level directory contents into /usr/lib/godot-dotnet
GODOT_DIR="$(find /tmp/godot-extract -mindepth 1 -maxdepth 1 -type d | head -n 1)"
cp -a "${GODOT_DIR}/." /usr/lib/godot-dotnet/

GODOT_BIN="$(find /usr/lib/godot-dotnet -maxdepth 1 -type f -name 'Godot_*_mono_linux.x86_64' | head -n 1)"
if [[ -z "${GODOT_BIN}" ]]; then
    echo "ERROR: Could not locate Godot .NET executable after extraction" >&2
    exit 1
fi
chmod 0755 "${GODOT_BIN}"
ln -sf "${GODOT_BIN}" /usr/bin/godot
ln -sf "${GODOT_BIN}" /usr/bin/godot-dotnet

# Fetch official Godot icon for KDE menu
mkdir -p /usr/share/icons/hicolor/scalable/apps
curl -fsSLo /usr/share/icons/hicolor/scalable/apps/godot.svg \
    https://raw.githubusercontent.com/godotengine/godot/master/icon.svg
