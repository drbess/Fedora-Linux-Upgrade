#!/bin/sh
# Shared helpers for the Fedora upgrade/rollback scripts. POSIX sh.
# Source this file; do not run it.

# Repo root: two levels above this file (scripts/lib/common.sh).
if [ -z "${REPO_ROOT:-}" ]; then
    REPO_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
    while [ "$REPO_ROOT" != "/" ] && [ ! -f "$REPO_ROOT/releases.conf" ]; do
        REPO_ROOT=$(dirname -- "$REPO_ROOT")
    done
fi

if [ ! -f "$REPO_ROOT/releases.conf" ]; then
    printf '[ERROR] Cannot find releases.conf. Run this from inside the repository.\n' >&2
    exit 1
fi
# shellcheck source=/dev/null
. "$REPO_ROOT/releases.conf"

if [ -t 1 ]; then
    C_RED=$(printf '\033[0;31m'); C_GRN=$(printf '\033[0;32m')
    C_YEL=$(printf '\033[1;33m'); C_BLU=$(printf '\033[1;34m'); C_OFF=$(printf '\033[0m')
else
    C_RED=''; C_GRN=''; C_YEL=''; C_BLU=''; C_OFF=''
fi

log()   { printf '%s[%s]%s %s\n' "$C_GRN" "$(date '+%H:%M:%S')" "$C_OFF" "$*"; }
info()  { printf '%s[INFO]%s %s\n' "$C_BLU" "$C_OFF" "$*"; }
warn()  { printf '%s[WARNING]%s %s\n' "$C_YEL" "$C_OFF" "$*" >&2; }
error() { printf '%s[ERROR]%s %s\n' "$C_RED" "$C_OFF" "$*" >&2; }
die()   { error "$*"; exit 1; }

# DRY_RUN=1 prints commands instead of running them.
run() {
    if [ "${DRY_RUN:-0}" = "1" ]; then
        printf '  [dry-run] %s\n' "$*"
        return 0
    fi
    "$@"
}

is_integer() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

# Path to os-release. Tests override this with FEDORA_OS_RELEASE.
OS_RELEASE_FILE=${FEDORA_OS_RELEASE:-/etc/os-release}

os_release_field() {
    sed -n "s/^$1=//p" "$OS_RELEASE_FILE" | head -n 1 | tr -d '"'
}

require_fedora() {
    [ -r "$OS_RELEASE_FILE" ] || die "Cannot read $OS_RELEASE_FILE"
    [ "$(os_release_field ID)" = "fedora" ] || die "This system is not Fedora (ID=$(os_release_field ID))."
    RUNNING_RELEASE=$(os_release_field VERSION_ID)
    is_integer "$RUNNING_RELEASE" || die "Could not read the Fedora version (VERSION_ID=$RUNNING_RELEASE)."
    VARIANT_ID=$(os_release_field VARIANT_ID)
}

require_root() {
    [ "${DRY_RUN:-0}" = "1" ] && return 0
    [ "$(id -u)" -eq 0 ] || die "Run this as root, for example: sudo $0"
}

# Image-based variants (Silverblue, Kinoite, CoreOS, atomic desktops) use rpm-ostree, not dnf.
is_atomic() {
    [ -e /run/ostree-booted ] && return 0
    case "${VARIANT_ID:-}" in
        silverblue|kinoite|sericea|onyx|cosmic-atomic|coreos|iot) return 0 ;;
    esac
    return 1
}

oldest_rollback() { echo $((CURRENT_RELEASE - ROLLBACK_DEPTH)); }

check_disk_space() {
    # $1 = minimum free GiB on /
    avail_kb=$(df -Pk / | awk 'NR==2 {print $4}')
    avail_gb=$((avail_kb / 1024 / 1024))
    if [ "$avail_gb" -lt "$1" ]; then
        warn "Only ${avail_gb} GiB free on /. At least $1 GiB is recommended."
        confirm "Continue anyway?" || die "Stopped: not enough free disk space."
    else
        log "Disk space OK: ${avail_gb} GiB free on /"
    fi
}

# confirm "question"  -> returns 0 on yes. ASSUME_YES=1 skips the prompt.
confirm() {
    [ "${ASSUME_YES:-0}" = "1" ] && return 0
    printf '%s [y/N]: ' "$1"
    read -r reply || return 1
    case "$reply" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# Print what snapshot tooling exists so the user can take one before acting.
snapshot_hint() {
    if command -v snapper >/dev/null 2>&1; then
        info "Snapper found. Take a snapshot first:  sudo snapper create -d 'before Fedora $1'"
    elif command -v timeshift >/dev/null 2>&1; then
        info "Timeshift found. Take a snapshot first:  sudo timeshift --create --comments 'before Fedora $1'"
    elif [ "$(findmnt -n -o FSTYPE / 2>/dev/null)" = "btrfs" ]; then
        info "Root is Btrfs. Install snapper (sudo dnf install snapper) to take snapshots you can boot back into."
    else
        warn "No snapshot tool found. Make a backup before continuing (see REQUIREMENTS.md)."
    fi
}
