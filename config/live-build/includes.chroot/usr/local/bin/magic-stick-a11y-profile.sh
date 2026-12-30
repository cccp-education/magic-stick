#!/usr/bin/env bash
set -euo pipefail

PROFILE="high-contrast"
PROFILE_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/magic-stick/a11y"
FALLBACK_DIR="/etc/skel/.config/magic-stick/a11y"

case "${1:-}" in
    ""|--list)
        echo "Available profiles:"
        for f in "${PROFILE_DIR}"/*.conf "${FALLBACK_DIR}"/*.conf; do
            [[ -f "$f" ]] || continue
            base="$(basename "$f" .conf)"
            echo "  - ${base}"
        done
        exit 0
        ;;
    -h|--help)
        echo "Usage: magic-stick-a11y-profile.sh <high-contrast|large-font>"
        exit 0
        ;;
    *)
        PROFILE="$1"
        ;;
esac

PROFILE_FILE="${PROFILE_DIR}/${PROFILE}.conf"
if [[ ! -f "${PROFILE_FILE}" && -f "${FALLBACK_DIR}/${PROFILE}.conf" ]]; then
    PROFILE_FILE="${FALLBACK_DIR}/${PROFILE}.conf"
fi

if [[ ! -f "${PROFILE_FILE}" ]]; then
    echo "ERROR: unknown accessibility profile '${PROFILE}'" >&2
    exit 2
fi

# shellcheck disable=SC1090
source "${PROFILE_FILE}"

if ! command -v xfconf-query >/dev/null 2>&1; then
    echo "ERROR: xfconf-query not available (run inside an XFCE session)" >&2
    exit 1
fi

xfconf_set() {
    local channel="$1"
    local prop="$2"
    local value="$3"
    local type="${4:-string}"
    xfconf-query -c "${channel}" -p "${prop}" -n -t "${type}" -s "${value}" 2>/dev/null \
        || xfconf-query -c "${channel}" -p "${prop}" -t "${type}" -s "${value}"
}

xfconf_set xsettings /Net/ThemeName "${A11Y_GTK_THEME}"
xfconf_set xsettings /Net/IconThemeName "${A11Y_ICON_THEME}"
xfconf_set xsettings /Gtk/FontName "${A11Y_FONT}"
xfconf_set xsettings /Gtk/MonospaceFontName "${A11Y_MONO_FONT}"
xfconf_set xsettings /Xft/DPI "${A11Y_DPI}" int
xfconf_set xsettings /Gtk/CursorThemeSize "${A11Y_CURSOR_SIZE}" int
xfconf_set xfwm4 /general/theme "${A11Y_XFWM_THEME}"

echo "Applied accessibility profile: ${A11Y_PROFILE_NAME}"
