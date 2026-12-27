#!/bin/sh
#
# Offline tests: no root, no network, no real dnf. Uses a fake os-release and --dry-run.
# Usage: tests/run-tests.sh
set -u

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
. "$ROOT/releases.conf"
CUR=$CURRENT_RELEASE
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0

fake_os() { # fake_os VERSION [ID] [VARIANT]
    printf 'NAME="Fedora Linux"\nID=%s\nVERSION_ID=%s\nVARIANT_ID=%s\n' "${2:-fedora}" "$1" "${3:-workstation}" > "$TMP/os-release"
}

# expect ok|fail "name" "grep pattern or empty" command...
expect() {
    want=$1; name=$2; pattern=$3; shift 3
    out=$(FEDORA_OS_RELEASE="$TMP/os-release" "$@" 2>&1 </dev/null); rc=$?
    ok=1
    if [ "$want" = ok ] && [ $rc -ne 0 ]; then ok=0; fi
    if [ "$want" = fail ] && [ $rc -eq 0 ]; then ok=0; fi
    if [ -n "$pattern" ] && ! printf '%s' "$out" | grep -q -- "$pattern"; then ok=0; fi
    if [ $ok -eq 1 ]; then PASS=$((PASS + 1)); echo "  ok    $name"
    else FAIL=$((FAIL + 1)); echo "  FAIL  $name (rc=$rc)"; printf '%s\n' "$out" | sed 's/^/        | /'; fi
}

echo "== upgrade engine"
fake_os $((CUR - 2))
expect ok   "upgrade N-2 -> current"         "system-upgrade download --releasever=$CUR" "$ROOT/scripts/fedora-upgrade.sh" --dry-run --yes
expect ok   "release wrapper upgrade.sh"     "releasever=$CUR" "$ROOT/releases/f$CUR/upgrade.sh" --dry-run --yes
fake_os $((CUR - 3))
expect fail "refuse a 3-release jump"        "at most 2" "$ROOT/scripts/fedora-upgrade.sh" --dry-run --yes
expect ok   "3 behind can target N-1"        "releasever=$((CUR - 1))" "$ROOT/scripts/fedora-upgrade.sh" --dry-run --yes --target $((CUR - 1))
fake_os "$CUR"
expect ok   "already current: updates only"  "dnf upgrade --refresh" "$ROOT/scripts/fedora-upgrade.sh" --dry-run --yes
expect fail "refuse unknown future target"   "newer than this repo" "$ROOT/scripts/fedora-upgrade.sh" --dry-run --yes --target $((CUR + 1))
fake_os "$CUR" ubuntu
expect fail "refuse non-Fedora"              "not Fedora" "$ROOT/scripts/fedora-upgrade.sh" --dry-run --yes
fake_os $((CUR - 1)) fedora silverblue
expect ok   "atomic variant uses rpm-ostree" "rpm-ostree rebase fedora:fedora/$CUR/" "$ROOT/scripts/fedora-upgrade.sh" --dry-run --yes
expect fail "bad option rejected"            "Unknown option" "$ROOT/scripts/fedora-upgrade.sh" --bogus

echo "== rollback engine"
fake_os "$CUR"
expect ok   "rollback to N-1 via dnf"        "distro-sync --releasever=$((CUR - 1)) --allowerasing --offline" "$ROOT/scripts/fedora-rollback.sh" --dry-run --yes --method dnf --target $((CUR - 1))
expect ok   "release wrapper rollback.sh"    "releasever=$((CUR - 2))" "$ROOT/releases/f$((CUR - 2))/rollback.sh" --dry-run --yes --method dnf
expect fail "refuse rollback past window"    "not a rollback target" "$ROOT/scripts/fedora-rollback.sh" --dry-run --yes --target $((CUR - 3))
expect fail "refuse rollback to current"     "not a rollback target" "$ROOT/scripts/fedora-rollback.sh" --dry-run --yes --target "$CUR"
expect fail "target required"                "required" "$ROOT/scripts/fedora-rollback.sh" --dry-run
expect ok   "snapshot method prints steps"   "Rollback: Fedora $CUR" "$ROOT/scripts/fedora-rollback.sh" --dry-run --yes --method snapshot --target $((CUR - 1))
fake_os $((CUR - 2))
expect fail "nothing to roll back"           "not newer" "$ROOT/scripts/fedora-rollback.sh" --dry-run --yes --target $((CUR - 2))
fake_os "$CUR" fedora kinoite
expect ok   "atomic rollback uses rpm-ostree" "rpm-ostree rebase fedora:fedora/$((CUR - 1))/" "$ROOT/scripts/fedora-rollback.sh" --dry-run --yes --target $((CUR - 1))
fake_os "$CUR"
expect ok   "rollback --target=N syntax"     "releasever=$((CUR - 1))" "$ROOT/scripts/fedora-rollback.sh" --dry-run --yes --method=dnf --target=$((CUR - 1))
expect fail "bad rollback method rejected"   "Unknown method" "$ROOT/scripts/fedora-rollback.sh" --dry-run --method nope --target $((CUR - 1))

echo "== repo layout matches releases.conf"
n=$((CUR - ROLLBACK_DEPTH)); layout_ok=1
while [ "$n" -le "$CUR" ]; do [ -d "$ROOT/releases/f$n" ] || layout_ok=0; n=$((n + 1)); done
count=$(find "$ROOT/releases" -mindepth 1 -maxdepth 1 -type d -name 'f*' | wc -l)
[ "$count" -eq $((ROLLBACK_DEPTH + 1)) ] || layout_ok=0
expect ok "releases/ holds current + $ROLLBACK_DEPTH rollback folders" "" test "$layout_ok" -eq 1
expect ok "README table lists current release" "" grep -q "Fedora $CUR\*\*" "$ROOT/README.md"

echo "== new-release.sh rotation (on a copy)"
cp -R "$ROOT" "$TMP/repo"
NEXT=$((CUR + 1))
expect fail "refuse skipping a release"      "should be $NEXT" "$TMP/repo/scripts/new-release.sh" $((CUR + 2))
expect ok   "rotate to $NEXT"                "Generated releases/f$NEXT (current)" "$TMP/repo/scripts/new-release.sh" "$NEXT"
expect ok   "releases.conf bumped"           "" grep -q "^CURRENT_RELEASE=$NEXT$" "$TMP/repo/releases.conf"
expect ok   "f$NEXT has upgrade.sh"          "" test -x "$TMP/repo/releases/f$NEXT/upgrade.sh"
expect ok   "f$CUR is now a rollback slot"   "" test -x "$TMP/repo/releases/f$CUR/rollback.sh"
expect fail "f$CUR no longer has upgrade.sh" "" test -e "$TMP/repo/releases/f$CUR/upgrade.sh"
expect fail "oldest slot f$((CUR - ROLLBACK_DEPTH)) dropped" "" test -e "$TMP/repo/releases/f$((CUR - ROLLBACK_DEPTH))"
expect ok   "README table updated"           "" grep -q "Fedora $NEXT\*\*" "$TMP/repo/README.md"
expect ok   "README badge updated"           "" grep -q "Fedora%20$NEXT" "$TMP/repo/README.md"
fake_os "$CUR"
expect ok   "rotated repo upgrades to $NEXT" "releasever=$NEXT" "$TMP/repo/scripts/fedora-upgrade.sh" --dry-run --yes

if command -v shellcheck >/dev/null 2>&1; then
    echo "== shellcheck"
    files=$(find "$ROOT/scripts" "$ROOT/releases" "$ROOT/tests" -name '*.sh')
    # shellcheck disable=SC2086
    expect ok "shellcheck (warnings and up)" "" shellcheck -x -S warning $files
fi

echo
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
