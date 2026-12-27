#!/bin/sh
#
# clean-old-kernels.sh - remove old kernels, keeping the newest N (default 2).
# The running kernel is never removed.
#
# Usage: sudo scripts/clean-old-kernels.sh [--keep N] [--yes] [--dry-run]
set -eu

# shellcheck source=lib/common.sh
. "$(dirname -- "$0")/lib/common.sh"

KEEP=2
while [ $# -gt 0 ]; do
    case "$1" in
        --keep) [ $# -ge 2 ] || die "--keep needs a number"; KEEP=$2; shift ;;
        -y|--yes) ASSUME_YES=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help) echo "Usage: sudo $0 [--keep N] [--yes] [--dry-run]"; exit 0 ;;
        *) die "Unknown option: $1" ;;
    esac
    shift
done
export ASSUME_YES DRY_RUN
is_integer "$KEEP" && [ "$KEEP" -ge 1 ] || die "--keep must be 1 or more."

require_root
OLD=$(dnf repoquery --installonly --latest-limit=-"$KEEP" -q 2>/dev/null | grep -v -F "$(uname -r)" || true)

if [ -z "$OLD" ]; then
    log "No old kernels to remove (keeping the newest $KEEP)."
    exit 0
fi

echo "These kernel packages will be removed:"
# shellcheck disable=SC2086  # one package per line
printf '  %s\n' $OLD
confirm "Remove them?" || { log "Cancelled."; exit 0; }
# shellcheck disable=SC2086  # word splitting is intended: one package per word
run dnf remove -y $OLD
log "Old kernels removed."
