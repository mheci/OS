#!/usr/bin/env bash
# Shared build-time helpers for resilient dnf5 operations, repo lifecycle, and verified downloads.
# Sourced by 01-kernel-akmods.sh through 04-binaries.sh.

DNF5_RETRY_ATTEMPTS="${DNF5_RETRY_ATTEMPTS:-3}"
DNF5_TIMEOUT="${DNF5_TIMEOUT:-60}"
DNF5_MINRATE="${DNF5_MINRATE:-100}"
REPO_SNAPSHOT_FILE="${REPO_SNAPSHOT_FILE:-/tmp/build-repos.before}"

dnf5_retry() {
    local attempt
    for ((attempt = 1; attempt <= DNF5_RETRY_ATTEMPTS; attempt++)); do
        if dnf5 --setopt="timeout=${DNF5_TIMEOUT}" --setopt="minrate=${DNF5_MINRATE}" "$@"; then
            return 0
        fi
        if [[ "${attempt}" -eq "${DNF5_RETRY_ATTEMPTS}" ]]; then
            echo "ERROR: dnf5 failed after ${attempt} attempts: dnf5 $*" >&2
            return 1
        fi
        echo "WARN: dnf5 attempt ${attempt} failed; retrying in $((attempt * 15))s..." >&2
        sleep "$((attempt * 15))"
    done
}

# Require an enabled repo to be reachable and refresh its metadata strictly (no skip_if_unavailable fallback).
require_repo() {
    local repo_id="$1"
    local max_attempts="${2:-5}"
    if ! dnf5 repolist --enabled | awk '{print $1}' | grep -qx "${repo_id}"; then
        return 0
    fi
    local attempt
    for ((attempt = 1; attempt <= max_attempts; attempt++)); do
        if dnf5 \
            --setopt="${repo_id}.skip_if_unavailable=0" \
            --setopt="${repo_id}.metadata_expire=0" \
            --setopt="timeout=${DNF5_TIMEOUT}" \
            --setopt="minrate=${DNF5_MINRATE}" \
            --repo="${repo_id}" \
            makecache; then
            return 0
        fi
        if [[ "${attempt}" -eq "${max_attempts}" ]]; then
            echo "ERROR: repo '${repo_id}' unreachable after ${attempt} attempts." >&2
            return 1
        fi
        echo "WARN: repo '${repo_id}' attempt ${attempt} failed; retrying in $((attempt * 15))s..." >&2
        sleep "$((attempt * 15))"
    done
}

# Snapshot existing /etc/yum.repos.d/*.repo files before registering build-only third-party repos.
snapshot_repos() {
    find /etc/yum.repos.d -maxdepth 1 -type f -name '*.repo' | sort >"${REPO_SNAPSHOT_FILE}"
}

# Deterministically disable every repo file added since snapshot_repos ran.
disable_added_repos() {
    if [[ ! -f "${REPO_SNAPSHOT_FILE}" ]]; then
        return 0
    fi
    local current_file
    current_file="$(mktemp)"
    find /etc/yum.repos.d -maxdepth 1 -type f -name '*.repo' | sort >"${current_file}"
    local repo
    while IFS= read -r repo; do
        if [[ -n "${repo}" && -f "${repo}" ]]; then
            sed -i 's/^enabled=1/enabled=0/g' "${repo}"
        fi
    done < <(comm -13 "${REPO_SNAPSHOT_FILE}" "${current_file}")
    rm -f "${current_file}" "${REPO_SNAPSHOT_FILE}"
}

# Download a URL with retries and timeouts.
fetch_url() {
    local url="$1"
    local out_path="$2"
    curl -fsSL \
        --retry 3 \
        --retry-delay 5 \
        --retry-all-errors \
        --connect-timeout 30 \
        --max-time 600 \
        -o "${out_path}" \
        "${url}"
}

# Resolve latest GitHub release tag (supports slash tags like browserclaw/v0.52.0) without hitting api.github.com.
resolve_github_latest_tag() {
    local repo="$1"
    local url tag
    url="$(curl -fsSLI --retry 3 --retry-delay 5 -o /dev/null -w '%{url_effective}' "https://github.com/${repo}/releases/latest")"
    tag="${url#*"/releases/tag/"}"
    if [[ -z "${tag}" || "${tag}" == "${url}" || "${tag}" == "latest" ]]; then
        echo "ERROR: Could not resolve latest release tag for ${repo}" >&2
        return 1
    fi
    printf '%s\n' "${tag}"
}

# Print "<download_url> <sha256>" for the first asset matching regex in GitHub's expanded_assets HTML (no API rate limit).
resolve_github_asset() {
    local repo="$1"
    local tag="$2"
    local regex="$3"
    local html_file href digest
    html_file="$(mktemp)"
    fetch_url "https://github.com/${repo}/releases/expanded_assets/${tag}" "${html_file}"
    href="$(grep -oE 'href="/[^"]*/releases/download/[^"]+"' "${html_file}" | sed -E 's/^href="([^"]+)"$/\1/' | grep -E "${regex}" | head -n 1 || true)"
    if [[ -z "${href}" ]]; then
        rm -f "${html_file}"
        echo "ERROR: Could not find asset matching '${regex}' in ${repo}@${tag}" >&2
        return 1
    fi
    local asset_name
    asset_name="$(basename "${href}")"
    digest="$(grep -oE "aria-label=\"Copy to clipboard digest for ${asset_name}\"[^>]*value=\"sha256:[0-9a-f]{64}\"" "${html_file}" | grep -oE '[0-9a-f]{64}' | head -n 1 || true)"
    rm -f "${html_file}"
    printf '%s %s\n' "https://github.com${href}" "${digest}"
}

# Extract an AppImage natively into /opt/<opt_name>, symlink /usr/bin/<bin_name>, and copy icon if present.
extract_appimage_to_opt() {
    local appimage_path="$1"
    local opt_name="$2"
    local bin_name="$3"
    local extract_dir="/tmp/${opt_name}-extract"
    local opt_dir="/opt/${opt_name}"

    chmod +x "${appimage_path}"
    rm -rf "${extract_dir}" "${opt_dir}"
    mkdir -p "${extract_dir}" "${opt_dir}"
    (
        cd "${extract_dir}" || exit 1
        timeout 90 "${appimage_path}" --appimage-extract >/dev/null
    )
    cp -a "${extract_dir}/squashfs-root/." "${opt_dir}/"
    # Strip non-English Chromium/Electron locale packs (keep en-US.pak)
    find "${opt_dir}" -type f -path '*/locales/*.pak' ! -name 'en-US.pak' -delete
    chmod -R a+rX "${opt_dir}"
    chmod 0755 "${opt_dir}/AppRun"
    ln -sf "${opt_dir}/AppRun" "/usr/bin/${bin_name}"

    local icon
    icon="$(find "${opt_dir}" -maxdepth 2 -type f \( -name '*.png' -o -name '*.svg' \) | head -n 1 || true)"
    if [[ -n "${icon}" ]]; then
        mkdir -p /usr/share/pixmaps
        cp -f "${icon}" "/usr/share/pixmaps/${opt_name}.${icon##*.}"
    fi
    rm -rf "${extract_dir}" "${appimage_path}"
}
