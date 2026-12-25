#!/bin/sh
#
# fedora-upgrade.sh - upgrade Fedora Workstation to the current release (or a chosen one).
#
# Fedora supports upgrading up to two releases at a time (N -> N+1 or N -> N+2).
# The default target is CURRENT_RELEASE in releases.conf.
#
# Usage: sudo scripts/fedora-upgrade.sh [--target N] [--reboot] [--yes] [--dry-run]
#
# Architect: drbess
set -eu

# shellcheck source=lib/common.sh
. "$(dirname -- "$0")/lib/common.sh"

usage() {
    cat <<USAGE
Usage: sudo $0 [options]

Options:
  --target N   Release to upgrade to (default: $CURRENT_RELEASE)
  --reboot     Reboot into the offline upgrade when the download finishes
  --yes, -y    Do not ask for confirmation
  --dry-run    Print the commands without running them
  --help, -h   Show this help
USAGE
}

TARGET=$CURRENT_RELEASE
DO_REBOOT=0
while [ $# -gt 0 ]; do
    case "$1" in
        --target) [ $# -ge 2 ] || die "--target needs a release number"; TARGET=$2; shift ;;
        --target=*) TARGET=${1#--target=} ;;
        --reboot) DO_REBOOT=1 ;;
        -y|--yes) ASSUME_YES=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "Unknown option: $1" ;;
    esac
    shift
done
export ASSUME_YES DRY_RUN

is_integer "$TARGET" || die "Target release must be a number, got '$TARGET'."
require_fedora
require_root

[ "$TARGET" -le "$CURRENT_RELEASE" ] || die "Fedora $TARGET is newer than this repo knows about (current: $CURRENT_RELEASE)."
if [ "$RUNNING_RELEASE" -eq "$TARGET" ]; then
    log "Already on Fedora $TARGET. Applying normal updates only."
    run dnf upgrade --refresh -y
    exit 0
fi
if [ "$RUNNING_RELEASE" -gt "$TARGET" ]; then
    die "Fedora $TARGET is older than the running release ($RUNNING_RELEASE). To go back, use releases/f$TARGET/rollback.sh."
fi
JUMP=$((TARGET - RUNNING_RELEASE))
if [ "$JUMP" -gt 2 ]; then
    die "Fedora $RUNNING_RELEASE -> $TARGET skips $JUMP releases. Fedora supports at most 2. Upgrade to $((RUNNING_RELEASE + 2)) first: $0 --target $((RUNNING_RELEASE + 2))"
fi

log "Fedora $RUNNING_RELEASE -> $TARGET"

if is_atomic; then
    info "Atomic (rpm-ostree) variant detected: ${VARIANT_ID:-unknown}."
    ref_variant=${VARIANT_ID:-silverblue}
    arch=$(uname -m)
    confirm "Rebase to fedora/$TARGET/$arch/$ref_variant?" || die "Cancelled."
    run rpm-ostree rebase "fedora:fedora/$TARGET/$arch/$ref_variant"
    log "Rebase staged. Reboot to start Fedora $TARGET. The previous deployment stays in the boot menu, and 'rpm-ostree rollback' switches back to it."
    [ "$DO_REBOOT" = "1" ] && run systemctl reboot
    exit 0
fi

snapshot_hint "$TARGET"
confirm "Start the upgrade to Fedora $TARGET?" || die "Cancelled."

log "Step 1/4: Updating the current system"
run dnf upgrade --refresh -y

log "Step 2/4: Checking disk space"
check_disk_space 10

log "Step 3/4: Downloading Fedora $TARGET packages (this can take a while)"
if ! run dnf system-upgrade download --releasever="$TARGET" -y; then
    warn "Download failed. Retrying with --allowerasing (packages with broken dependencies will be removed)."
    run dnf system-upgrade download --releasever="$TARGET" --allowerasing -y \
        || die "Download failed. Read the dnf errors above, fix them, and run this script again."
fi

log "Step 4/4: Ready"
cat <<NEXT

  Fedora $TARGET is downloaded. To install it:
    sudo dnf offline reboot

  The machine reboots, installs the upgrade (often 20-45 minutes), then
  reboots again. Do not power off during the install.

  To cancel and delete the download:
    sudo dnf offline clean

  After the upgrade, run:  sudo scripts/post-upgrade.sh

NEXT

if [ "$DO_REBOOT" = "1" ]; then
    confirm "Reboot now and install?" && run dnf offline reboot -y
fi
