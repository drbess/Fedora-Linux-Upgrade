<p align="center">
  <img src="assets/fedora-retro-logo.svg" alt="FEDORA LINUX: retro 8-bit title screen. Press start button." width="960">
</p>

<!-- BEGIN:badges -->
<p align="center">
  <img alt="Current release: Fedora 45" src="https://img.shields.io/badge/current-Fedora%2045-51A2DA?style=for-the-badge&logo=fedora&logoColor=white">
  <img alt="Rollback targets" src="https://img.shields.io/badge/rollback-44%20%7C%2043-e4002b?style=for-the-badge">
  <img alt="POSIX sh" src="https://img.shields.io/badge/shell-POSIX%20sh-3d1d80?style=for-the-badge&logo=gnubash&logoColor=white">
</p>
<!-- END:badges -->

# Fedora Linux Upgrade Kit

Scripts to upgrade **Fedora Workstation** to the newest release, and to roll back to one of
the two releases before it. The repo follows Fedora's release cycle. When a new release
ships, one maintainer command moves everything forward (see [Keeping up with new releases](#-keeping-up-with-new-releases)).

## 🎮 Select your release

<!-- BEGIN:release-table -->
| Release | Role | Folder | Command |
| --- | --- | --- | --- |
| **Fedora 45** | 🟢 Current: upgrade target | [`releases/f45`](releases/f45) | `sudo releases/f45/upgrade.sh` |
| Fedora 44 | ⏪ Rollback save slot | [`releases/f44`](releases/f44) | `sudo releases/f44/rollback.sh` |
| Fedora 43 | ⏪ Rollback save slot | [`releases/f43`](releases/f43) | `sudo releases/f43/rollback.sh` |
<!-- END:release-table -->

Fedora supports upgrades of **up to two releases at a time**. That is why the repo keeps
exactly two older releases: a machine on either one can upgrade straight to the current release,
and a machine on the current release can roll back to either one.

## ▶️ Press start: upgrade

```bash
git clone https://github.com/drbess/Fedora-Linux-Upgrade.git
cd Fedora-Linux-Upgrade

sudo scripts/fedora-upgrade.sh --dry-run   # preview every command first
sudo scripts/fedora-upgrade.sh             # update, check disk space, download the upgrade
sudo dnf offline reboot                    # reboot and install (20-45 min, do not power off)
sudo scripts/post-upgrade.sh               # afterwards: clean up, merge configs, old kernels
```

`scripts/fedora-upgrade.sh` targets the current release by default. It:

- checks that the machine runs Fedora and that the jump is two releases or fewer
- uses `rpm-ostree rebase` on Silverblue, Kinoite and other atomic variants, and `dnf system-upgrade` everywhere else
- warns when / has less than 10 GiB free
- suggests a snapper or Timeshift snapshot first, so you have a clean way back
- retries the download with `--allowerasing` if dependencies break

Options: `--target N`, `--reboot`, `--yes`, `--dry-run`, `--help`.

## ⏪ Continue? Rollback

```bash
sudo releases/f44/rollback.sh --dry-run    # preview
sudo releases/f44/rollback.sh              # picks the safest method available
```

> [!WARNING]
> Fedora does not officially support downgrades. **Take a snapshot or backup before every
> upgrade.** Restoring it is the cleanest rollback.

The rollback script chooses a method in this order:

| # | Method | Used when | What happens |
| - | --- | --- | --- |
| 1 | `ostree` | Atomic variant (Silverblue, Kinoite, ...) | `rpm-ostree rollback` or rebase to the older release |
| 2 | `snapshot` | snapper or Timeshift installed | Lists snapshots and prints the exact restore steps |
| 3 | `dnf` | Nothing else is available | Stages an offline `dnf distro-sync --releasever=N --allowerasing`. You must type `ROLLBACK TO N` to confirm |

Force a method with `--method ostree|snapshot|dnf`. Rollback targets older than the window are refused.

## 🕹️ Repo layout

```
.
├── releases.conf               # CURRENT_RELEASE and ROLLBACK_DEPTH: the one source of truth
├── releases/
│   ├── f45/                    # current: upgrade.sh
│   ├── f44/                    # rollback save slot: rollback.sh
│   └── f43/                    # rollback save slot: rollback.sh
├── scripts/
│   ├── fedora-upgrade.sh       # upgrade engine
│   ├── fedora-rollback.sh      # rollback engine
│   ├── post-upgrade.sh         # clean-up after an upgrade or rollback
│   ├── clean-old-kernels.sh    # keep the newest N kernels
│   ├── new-release.sh          # maintainer: move the release window
│   └── lib/common.sh           # shared helpers (POSIX sh)
├── assets/                     # retro logo and its generator
├── tests/run-tests.sh          # offline tests (no root, no real dnf)
├── legacy/                     # earlier scripts (v0.1, v0.2, 41→43), kept for reference
├── docs/archive/               # earlier project write-ups
├── REQUIREMENTS.md             # hardware, disk, backup prerequisites
└── CHANGELOG.md
```

The files in `releases/fNN/` are thin generated wrappers. All logic lives in `scripts/`, so a fix
there applies to every release.

## 🆙 Keeping up with new releases

When Fedora 46 ships:

```bash
scripts/new-release.sh 46
tests/run-tests.sh
git add -A && git commit -m "Fedora 46: new current release"
```

That one command:

1. sets `CURRENT_RELEASE=46` in `releases.conf`
2. makes `releases/f46/` the current release, and turns `f45` and `f44` into rollback slots
3. deletes `releases/f43/` (it stays in git history), so only two releases are kept back
4. regenerates the badges and the release table in this README, and the logo

`scripts/new-release.sh --regenerate` rebuilds everything from `releases.conf` without moving the window.

## 💾 Before you start

- Back up `/home` and anything important in `/etc`. Use a snapshot if you can:
  `sudo snapper create -d "before upgrade"` or `sudo timeshift --create`.
- Plug in the power and use a stable network. The download is often 2-4 GB.
- Have at least **10 GiB free** on `/`.
- See [REQUIREMENTS.md](REQUIREMENTS.md) for the full checklist.

## 🐛 Troubleshooting

| Problem | Try |
| --- | --- |
| Dependency errors while downloading | The script retries with `--allowerasing`. Otherwise remove the package named in the error, or disable the third-party repo that provides it |
| Upgrade staged but you changed your mind | `sudo dnf offline clean` |
| Not enough disk space | `sudo dnf clean all`, `sudo journalctl --vacuum-size=100M`, then run again |
| Machine will not boot after the upgrade | Pick an older kernel or snapshot in the GRUB menu, then `journalctl -b -1 -p err` |
| Want to see what happened during the offline upgrade | `sudo dnf offline log` |
| Leftover `.rpmnew` config files | `sudo dnf install rpmconf && sudo rpmconf -a` |

Help: [Fedora Discussion](https://discussion.fedoraproject.org/) and the
[official upgrade guide](https://docs.fedoraproject.org/en-US/quick-docs/upgrading-fedora-offline/).

## 🧪 Tests and CI

`tests/run-tests.sh` runs the scripts offline with a fake `/etc/os-release` and `--dry-run`, and
checks that `new-release.sh` moves the window correctly. GitHub Actions runs ShellCheck and the
tests on every push and pull request.

## 📄 License and disclaimer

Provided as-is for personal and organizational use. Test before using in production and always keep
backups. The authors are not responsible for data loss or downtime. Fedora and the Fedora logo are
trademarks of Red Hat, Inc. The pixel logo here is a fan-made tribute, not an official mark.
