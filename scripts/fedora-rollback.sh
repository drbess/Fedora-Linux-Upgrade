#!/bin/sh
#
# fedora-rollback.sh - go back to one of the two releases before the current one.
#
# Fedora does not officially support downgrades. This script picks the safest
# method the machine has, in this order:
#   1. rpm-ostree rollback / rebase   (Silverblue, Kinoite and other atomic variants)
#   2. Restore a snapshot             (snapper or Timeshift; prints the steps, does not restore)
#   3. Offline distro-sync downgrade  (dnf5; last resort, asks you to type a phrase)
#
# Usage: sudo scripts/fedora-rollback.sh --target N [--method auto|ostree|snapshot|dnf] [--yes] [--dry-run]
#
# Architect: drbess
set -eu

# shellcheck source=lib/common.sh
. "$(dirname -- "$0")/lib/common.sh"

usage() {
    cat <<USAGE
Usage: sudo $0 --target N [options]

Rollback targets: $(oldest_rollback) to $((CURRENT_RELEASE - 1))

Options:
  --target N        Release to go back to (required)
  --method M        auto (default), ostree, snapshot, or dnf
  --yes, -y         Skip the normal confirmations (the dnf phrase is still required)
  --dry-run         Print the commands without running them
  --help, -h        Show this help
USAGE
}

TARGET=''
METHOD=auto
while [ $# -gt 0 ]; do
    case "$1" in
        --target) [ $# -ge 2 ] || die "--target needs a release number"; TARGET=$2; shift ;;
        --target=*) TARGET=${1#--target=} ;;
        --method) [ $# -ge 2 ] || die "--method needs a value"; METHOD=$2; shift ;;
        --method=*) METHOD=${1#--method=} ;;
        -y|--yes) ASSUME_YES=1 ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "Unknown option: $1" ;;
    esac
    shift
done
export ASSUME_YES DRY_RUN

[ -n "$TARGET" ] || { usage >&2; die "--target is required."; }
is_integer "$TARGET" || die "Target release must be a number, got '$TARGET'."
OLDEST=$(oldest_rollback)
if [ "$TARGET" -lt "$OLDEST" ] || [ "$TARGET" -ge "$CURRENT_RELEASE" ]; then
    die "Fedora $TARGET is not a rollback target. This repo supports rollback to $OLDEST-$((CURRENT_RELEASE - 1)) only."
fi
case "$METHOD" in auto|ostree|snapshot|dnf) ;; *) die "Unknown method: $METHOD" ;; esac

require_fedora
require_root
[ "$RUNNING_RELEASE" -gt "$TARGET" ] || die "The running release ($RUNNING_RELEASE) is not newer than $TARGET. Nothing to roll back."

log "Rollback: Fedora $RUNNING_RELEASE -> $TARGET"

if [ "$METHOD" = "auto" ]; then
    if is_atomic; then METHOD=ostree
    elif command -v snapper >/dev/null 2>&1 || command -v timeshift >/dev/null 2>&1; then METHOD=snapshot
    else METHOD=dnf
    fi
    info "Method: $METHOD"
fi

case "$METHOD" in
ostree)
    is_atomic || die "This is not an rpm-ostree system."
    arch=$(uname -m); ref_variant=${VARIANT_ID:-silverblue}
    cat <<TXT
  Two ways back:
    a) Previous deployment (if it is Fedora $TARGET):  sudo rpm-ostree rollback
    b) Rebase to Fedora $TARGET:  sudo rpm-ostree rebase fedora:fedora/$TARGET/$arch/$ref_variant
TXT
    rpm-ostree status 2>/dev/null || true
    confirm "Rebase to fedora/$TARGET/$arch/$ref_variant now?" || exit 0
    run rpm-ostree rebase "fedora:fedora/$TARGET/$arch/$ref_variant"
    log "Done. Reboot to start Fedora $TARGET."
    ;;
snapshot)
    if command -v snapper >/dev/null 2>&1; then
        info "Snapper snapshots (look for one taken before the upgrade to Fedora $RUNNING_RELEASE):"
        snapper list 2>/dev/null || true
        cat <<TXT

  To restore:
    1. Reboot. In the GRUB menu choose the snapshot entry (needs grub-btrfs), boot it and check it, or
    2. From the running system:  sudo snapper rollback <snapshot-number>  && sudo reboot
TXT
    fi
    if command -v timeshift >/dev/null 2>&1; then
        info "Timeshift snapshots:"
        timeshift --list 2>/dev/null || true
        cat <<TXT

  To restore:  sudo timeshift --restore --snapshot '<name>'   then reboot.
TXT
    fi
    info "No snapshot from Fedora $TARGET? Run again with --method dnf."
    ;;
dnf)
    cat <<WARN

  ${C_RED}Fedora does not support downgrades.${C_OFF} This method runs an offline
  distro-sync to Fedora $TARGET packages. Expect to:
    - lose packages that do not exist in Fedora $TARGET (removed by --allowerasing)
    - check config files afterwards (sudo rpmconf -a)
    - fix user settings that newer apps (GNOME, Firefox and others) already migrated
  Back up /home and /etc first. A snapshot restore or a clean install is safer.

WARN
    snapshot_hint "$TARGET (rollback)"
    if [ "${DRY_RUN:-0}" != "1" ]; then
        printf 'Type  ROLLBACK TO %s  to continue: ' "$TARGET"
        read -r phrase || phrase=''
        [ "$phrase" = "ROLLBACK TO $TARGET" ] || die "Phrase did not match. Nothing was changed."
    fi
    check_disk_space 10
    log "Step 1/2: Staging the downgrade (offline transaction)"
    run dnf distro-sync --releasever="$TARGET" --allowerasing --offline -y \
        || die "Could not stage the downgrade. Nothing was changed. Read the dnf errors above."
    log "Step 2/2: Ready"
    cat <<NEXT

  The downgrade to Fedora $TARGET is staged. To apply it:
    sudo dnf offline reboot
  To cancel:
    sudo dnf offline clean
  After it finishes:  sudo rpmconf -a  and  sudo dnf distro-sync

NEXT
    ;;
esac
