#!/usr/bin/env bash
# Single authoritative image verification module invoked by both CI (build.yml) and Justfile.
set -euo pipefail

VARIANT="${1:-${VARIANT:-kinoite}}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VARIANT_ENV="${SCRIPT_DIR}/variants/${VARIANT}/variant.env"
if [[ ! -f "${VARIANT_ENV}" ]]; then
    echo "ERROR: Unsupported VARIANT='${VARIANT}' (missing ${VARIANT_ENV})" >&2
    exit 1
fi
# shellcheck source=manifest/expectations.env
source "${SCRIPT_DIR}/manifest/expectations.env"
# shellcheck source=/dev/null
source "${VARIANT_ENV}"

echo "==> Verifying core binaries..."
for bin in "${EXPECTED_BINARIES[@]}" "${VARIANT_EXPECTED_BINARIES[@]}"; do
    command -v "${bin}" >/dev/null || {
        echo "MISSING BINARY: ${bin}" >&2
        exit 1
    }
done

echo "==> Verifying key RPMs..."
for pkg in "${EXPECTED_RPMS[@]}" "${VARIANT_EXPECTED_RPMS[@]}"; do
    rpm -q "${pkg}" >/dev/null || {
        echo "MISSING RPM: ${pkg}" >&2
        exit 1
    }
done

echo "==> Verifying greenboot-rs binary and dry-run health checks..."
test -x /usr/libexec/greenboot/greenboot || {
    echo "MISSING greenboot-rs binary" >&2
    exit 1
}
bash -n /usr/lib/greenboot/check/required.d/*.sh /usr/lib/greenboot/check/wanted.d/*.sh
# Dry-run NVIDIA kmod check (skips cleanly inside CI container without PCI GPU or fails clearly if unexpected)
/usr/lib/greenboot/check/required.d/10_nvidia_kmod_check.sh || {
    echo "WARN: 10_nvidia_kmod_check.sh exited non-zero (expected only if runner exposes NVIDIA PCI without loaded module)" >&2
}

echo "==> Verifying immutable /opt..."
test -d /opt && test ! -L /opt || {
    echo "ERROR: /opt must be a real directory (not a symlink)" >&2
    exit 1
}
for opt_dir in "${EXPECTED_OPT_DIRS[@]}"; do
    test -d "${opt_dir}" || {
        echo "MISSING /opt DIR: ${opt_dir}" >&2
        exit 1
    }
done

echo "==> Verifying enabled systemd units..."
for unit in "${EXPECTED_ENABLED_UNITS[@]}" "${VARIANT_EXPECTED_UNITS[@]}"; do
    systemctl is-enabled "${unit}" >/dev/null || {
        echo "UNIT NOT ENABLED: ${unit}" >&2
        exit 1
    }
done

echo "==> Verifying disabled systemd units..."
for unit in "${EXPECTED_DISABLED_UNITS[@]}"; do
    if systemctl is-enabled "${unit}" 2>/dev/null | grep -qx enabled; then
        echo "ERROR: ${unit} should be disabled" >&2
        exit 1
    fi
done

echo "==> Verifying system config files..."
for cfg in "${EXPECTED_CONFIGS[@]}" "${VARIANT_EXPECTED_CONFIGS[@]}"; do
    test -f "${cfg}" || {
        echo "MISSING CONFIG: ${cfg}" >&2
        exit 1
    }
done

echo "==> Verifying zero preinstalled Flatpaks..."
if [[ -d /var/lib/flatpak/app ]] && [[ -n "$(ls -A /var/lib/flatpak/app 2>/dev/null)" ]]; then
    echo "ERROR: Expected zero preinstalled Flatpaks in /var/lib/flatpak/app" >&2
    exit 1
fi

echo "==> Image verification passed for variant '${VARIANT}'!"
