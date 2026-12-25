#!/bin/sh
#
# post-upgrade.sh - tidy up after a Fedora upgrade or rollback.
# Each step asks first unless --yes is given.
#
# Usage: sudo scripts/post-upgrade.sh [--yes] [--dry-run]
set -eu

# shellcheck source=lib/common.sh
. "$(dirname -- "$0")/lib/common.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        -y|--yes) ASSUME_YES=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help) echo "Usage: sudo $0 [--yes] [--dry-run]"; exit 0 ;;
        *) die "Unknown option: $1" ;;
    esac
    shift
done
export ASSUME_YES DRY_RUN

require_fedora
require_root
log "Running Fedora $RUNNING_RELEASE ($(uname -r))"
[ "$RUNNING_RELEASE" -lt "$CURRENT_RELEASE" ] && info "Fedora $CURRENT_RELEASE is out. Upgrade with: sudo scripts/fedora-upgrade.sh"

step() {
    # step "description" command...
    desc=$1; shift
    if confirm "$desc?"; then run "$@" || warn "Step failed: $desc"; fi
}

step "Apply remaining updates (dnf distro-sync)" dnf distro-sync --refresh -y
step "Delete the cached upgrade packages" dnf offline clean
step "Remove packages no longer needed (dnf autoremove)" dnf autoremove -y

if command -v remove-retired-packages >/dev/null 2>&1; then
    step "Remove packages retired from Fedora" remove-retired-packages "$((RUNNING_RELEASE - 1))"
else
    info "Optional: sudo dnf install remove-retired-packages  (finds packages Fedora dropped)"
fi

if command -v rpmconf >/dev/null 2>&1; then
    step "Review changed config files (rpmconf -a)" rpmconf -a
else
    info "Optional: sudo dnf install rpmconf  (merges .rpmnew / .rpmsave config files)"
fi

step "Remove old kernels (keeps the newest 2)" "$(dirname -- "$0")/clean-old-kernels.sh" --keep 2 --yes

if command -v symlinks >/dev/null 2>&1; then
    step "Delete broken symlinks under /usr" symlinks -r -d /usr
fi

log "Post-upgrade tasks finished."
