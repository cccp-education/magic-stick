#!/usr/bin/env bash
set -euo pipefail

MARKER_SYSTEM="/etc/magic-stick/a11y-enabled"
MARKER_USER="${XDG_CONFIG_HOME:-$HOME/.config}/magic-stick/a11y/enabled"

enabled=false

if [[ -f "${MARKER_SYSTEM}" || -f "${MARKER_USER}" ]]; then
    enabled=true
fi

if [[ "${enabled}" == "false" ]] && grep -qwE 'magic-stick-a11y|accessibility' /proc/cmdline 2>/dev/null; then
    enabled=true
fi

if [[ "${enabled}" != "true" ]]; then
    exit 0
fi

if ! command -v orca >/dev/null 2>&1; then
    echo "WARNING: orca not installed" >&2
    exit 0
fi

exec orca --replace
