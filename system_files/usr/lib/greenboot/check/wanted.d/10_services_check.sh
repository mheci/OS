#!/usr/bin/env bash
# Non-fatal Greenboot wanted check: report health of key desktop daemons without forcing a rollback.
set -euo pipefail

DAEMON_LIST="/usr/share/mheci-os/core-daemons.list"
if [[ ! -f "${DAEMON_LIST}" ]]; then
    echo "WARNING: Missing ${DAEMON_LIST}; cannot verify core daemons." >&2
    exit 1
fi

FAILED=()
while IFS= read -r svc; do
    [[ -z "${svc}" || "${svc}" == \#* ]] && continue
    if ! systemctl is-active --quiet "${svc}"; then
        FAILED+=("${svc}")
    fi
done <"${DAEMON_LIST}"

if [[ "${#FAILED[@]}" -gt 0 ]]; then
    echo "WARNING: Inactive background services: ${FAILED[*]}" >&2
    exit 1
fi

echo "All key background services are active."
