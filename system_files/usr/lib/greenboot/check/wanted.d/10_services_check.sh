#!/usr/bin/env bash
# Non-fatal Greenboot wanted check: report health of key desktop daemons without forcing a rollback.
set -euo pipefail

FAILED=()
for svc in earlyoom.service scx_loader.service lactd.service cardwired.service; do
    if ! systemctl is-active --quiet "${svc}"; then
        FAILED+=("${svc}")
    fi
done

if [[ "${#FAILED[@]}" -gt 0 ]]; then
    echo "WARNING: Inactive background services: ${FAILED[*]}" >&2
    exit 1
fi

echo "All key background services are active."
