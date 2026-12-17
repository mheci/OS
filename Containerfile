ARG FEDORA_VERSION=45
ARG BASE_IMAGE=ghcr.io/ublue-os/kinoite-main
ARG VARIANT=kinoite

# Build context (scripts & overlay configs) — never baked directly into final layers
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

# Pre-compiled OGC kernel, common/extra kmods, and matching NVIDIA open kmods
FROM ghcr.io/ublue-os/akmods:ogc-${FEDORA_VERSION} AS akmods
FROM ghcr.io/ublue-os/akmods-extra:ogc-${FEDORA_VERSION} AS akmods-extra
FROM ghcr.io/ublue-os/akmods-nvidia-open:ogc-${FEDORA_VERSION} AS akmods-nvidia

# Official llama.cpp CUDA binaries + minimal CUDA runtime libraries
FROM ghcr.io/ggml-org/llama.cpp:full-cuda AS llama-cpp

# Base Image: Universal Blue Fedora Kinoite (primary) or base-main (Sway secondary)
FROM ${BASE_IMAGE}:${FEDORA_VERSION}

ARG VARIANT=kinoite

# Make /opt immutable so native RPMs installing to /opt (Heroic, UnityHub, Brave Origin) persist under bootc
RUN rm /opt && mkdir /opt

# Run modular OS build pipeline with bind-mounted artifact stages
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=akmods,source=/kernel-rpms,target=/tmp/kernel-rpms \
    --mount=type=bind,from=akmods,source=/rpms,target=/tmp/rpms/akmods \
    --mount=type=bind,from=akmods-extra,source=/rpms,target=/tmp/rpms/akmods-extra \
    --mount=type=bind,from=akmods-nvidia,source=/rpms,target=/tmp/rpms/nvidia \
    --mount=type=bind,from=llama-cpp,source=/app,target=/tmp/llama-cpp/app \
    --mount=type=bind,from=llama-cpp,source=/usr/local/cuda/lib64,target=/tmp/llama-cpp/cuda-lib64 \
    --mount=type=bind,from=llama-cpp,source=/usr/lib/x86_64-linux-gnu,target=/tmp/llama-cpp/ubuntu-lib \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    VARIANT="${VARIANT}" /ctx/build.sh

# Verify final bootc container image
RUN bootc container lint
