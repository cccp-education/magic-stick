#!/usr/bin/env bash
set -euo pipefail

in_container() {
    [[ -f /.dockerenv ]] || grep -qE '(docker|lxc)' /proc/1/cgroup 2>/dev/null
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="${PROJECT_DIR}/build"
DOCKER_IMAGE="magic-stick:builder"

TOTAL=0
PASS=0
FAIL=0

check() {
    local label="$1"
    shift
    TOTAL=$((TOTAL + 1))
    if "$@" >/dev/null 2>&1; then
        echo "  [PASS] ${label}"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] ${label}"
        FAIL=$((FAIL + 1))
    fi
}

has_line() {
    local file="$1"
    local pattern="$2"
    [[ -f "$file" ]] && grep -qE "${pattern}" "$file"
}

static_checks() {
    local root="$1"
    local lists="${root}/config/live-build/package-lists/a11y.list.chroot"
    local skel="${root}/config/live-build/includes.chroot/etc/skel"
    local bin="${root}/config/live-build/includes.chroot/usr/local/bin"
    local autostart="${root}/config/live-build/includes.chroot/etc/xdg/autostart"
    local hook="${root}/config/live-build/hooks/070-configure-xfce.chroot"
    local shortcuts="${skel}/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml"
    local docs="${root}/docs/ACCESSIBILITE.adoc"

    echo ">>> Accessibility stack (source configuration)"
    check "package list a11y.list.chroot present" test -f "${lists}"
    check "orca in package list" has_line "${lists}" '^orca$'
    check "brltty in package list" has_line "${lists}" '^brltty$'
    check "espeak-ng in package list" has_line "${lists}" '^espeak-ng$'
    check "speech-dispatcher in package list" has_line "${lists}" '^speech-dispatcher$'

    echo ""
    echo ">>> XFCE profiles and autostart"
    check "high-contrast profile present" test -f "${skel}/.config/magic-stick/a11y/high-contrast.conf"
    check "large-font profile present" test -f "${skel}/.config/magic-stick/a11y/large-font.conf"
    check "high-contrast theme configured" has_line "${skel}/.config/magic-stick/a11y/high-contrast.conf" 'A11Y_GTK_THEME="HighContrast"'
    check "large-font size configured" has_line "${skel}/.config/magic-stick/a11y/large-font.conf" 'A11Y_FONT="Noto Sans 16"'
    check "accessibility profile script present" test -x "${bin}/magic-stick-a11y-profile.sh"
    check "orca autostart wrapper present" test -x "${bin}/magic-stick-a11y-orca.sh"
    check "orca autostart entry present" test -f "${autostart}/magic-stick-orca.desktop"
    check "orca autostart calls wrapper" has_line "${autostart}/magic-stick-orca.desktop" 'Exec=/usr/local/bin/magic-stick-a11y-orca.sh'
    check "hook copies a11y profiles" has_line "${hook}" '/etc/skel/.config/magic-stick/a11y'

    echo ""
    echo ">>> Keyboard navigation"
    check "menu shortcut present" has_line "${shortcuts}" 'xfce4-appfinder'
    check "terminal shortcut present" has_line "${shortcuts}" 'xfce4-terminal'
    check "window cycling shortcut present" has_line "${shortcuts}" 'cycle_windows_key'

    echo ""
    echo ">>> Documentation and validation"
    check "accessibility documentation present" test -f "${docs}"
    check "limits declared in documentation" has_line "${docs}" 'Limites'
    check "bash syntax test-a11y.sh" bash -n "${root}/scripts/test-a11y.sh"
    check "bash syntax a11y-profile.sh" bash -n "${bin}/magic-stick-a11y-profile.sh"
    check "bash syntax a11y-orca.sh" bash -n "${bin}/magic-stick-a11y-orca.sh"
}

squashfs_checks() {
    local squash_dir="$1"
    local status="${squash_dir}/var/lib/dpkg/status"
    local skel="${squash_dir}/etc/skel"
    local bin="${squash_dir}/usr/local/bin"
    local autostart="${squash_dir}/etc/xdg/autostart"
    local shortcuts="${skel}/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-keyboard-shortcuts.xml"

    echo ">>> Binaries in squashfs"
    check "orca binary" test -x "${squash_dir}/usr/bin/orca"
    check "brltty binary" bash -c 'test -x "'"${squash_dir}"'/usr/sbin/brltty" || test -x "'"${squash_dir}"'/sbin/brltty" || test -x "'"${squash_dir}"'/usr/bin/brltty"'
    check "espeak-ng binary" test -x "${squash_dir}/usr/bin/espeak-ng"

    echo ""
    echo ">>> Packages installed"
    check "package orca installed" has_line "${status}" '^Package: orca$'
    check "package brltty installed" has_line "${status}" '^Package: brltty$'
    check "package espeak-ng installed" has_line "${status}" '^Package: espeak-ng$'
    check "package speech-dispatcher installed" has_line "${status}" '^Package: speech-dispatcher$'

    echo ""
    echo ">>> Runtime configuration in squashfs"
    check "orca autostart entry" test -f "${autostart}/magic-stick-orca.desktop"
    check "accessibility profile script" test -x "${bin}/magic-stick-a11y-profile.sh"
    check "orca autostart wrapper" test -x "${bin}/magic-stick-a11y-orca.sh"
    check "high-contrast profile in skel" test -f "${skel}/.config/magic-stick/a11y/high-contrast.conf"
    check "large-font profile in skel" test -f "${skel}/.config/magic-stick/a11y/large-font.conf"
    check "keyboard shortcuts configured" has_line "${shortcuts}" 'xfce4-appfinder'
}

if [[ "${1:-}" == "--static" ]]; then
    echo "=== Magic Stick Accessibility Verification (static) ==="
    echo ""
    static_checks "${PROJECT_DIR}"
    echo ""
    echo "=== Accessibility verification complete ==="
    echo "Total: ${TOTAL}, Pass: ${PASS}, Fail: ${FAIL}"
    if [[ ${FAIL} -gt 0 ]]; then
        echo "ERROR: ${FAIL} accessibility checks failed"
        exit 1
    fi
    echo "OK: All static accessibility checks passed"
    exit 0
fi

ISO_FILE="${1:-}"
if [[ -z "$ISO_FILE" ]]; then
    ISO_FILE=$(ls -t "${BUILD_DIR}"/magic-stick_*.iso 2>/dev/null | head -1 || true)
fi

if [[ -z "$ISO_FILE" ]] || [[ ! -f "$ISO_FILE" ]]; then
    echo "ERROR: No ISO file found"
    echo "Run scripts/build.sh first, or use --static for source checks."
    exit 1
fi

if ! in_container; then
    echo "=== Magic Stick Accessibility Test (via Docker) ==="
    exec docker run --rm --privileged \
        -v "${PROJECT_DIR}:/magic-stick" \
        "${DOCKER_IMAGE}" \
        "/magic-stick/scripts/test-a11y.sh" "/magic-stick/build/$(basename "$ISO_FILE")"
fi

echo "=== Magic Stick Accessibility Verification ==="
echo "ISO: ${ISO_FILE}"
echo ""

MOUNT_DIR=$(mktemp -d)
SQUASH_DIR=$(mktemp -d)

cleanup() {
    umount "${SQUASH_DIR}" 2>/dev/null || true
    umount "${MOUNT_DIR}" 2>/dev/null || true
    rm -rf "${SQUASH_DIR}" "${MOUNT_DIR}"
}
trap cleanup EXIT

echo "[1/3] Mounting ISO..."
mount -o loop,ro "${ISO_FILE}" "${MOUNT_DIR}"

echo "[2/3] Extracting squashfs..."
SQUASHFS_FILE="${MOUNT_DIR}/live/filesystem.squashfs"
if [[ ! -f "${SQUASHFS_FILE}" ]]; then
    SQUASHFS_FILE="${MOUNT_DIR}/casper/filesystem.squashfs"
fi
unsquashfs -q -d "${SQUASH_DIR}" "${SQUASHFS_FILE}"

echo "[3/3] Checking accessibility stack..."
echo ""
squashfs_checks "${SQUASH_DIR}"

echo ""
echo "=== Accessibility verification complete ==="
echo "Total: ${TOTAL}, Pass: ${PASS}, Fail: ${FAIL}"

if [[ ${FAIL} -gt 0 ]]; then
    echo "ERROR: ${FAIL} accessibility checks failed"
    exit 1
fi
echo "OK: All accessibility checks passed"
