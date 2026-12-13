# afo-recovery

Recovery and rollback tooling for All For One. See
`docs/development/SUPPORT_LIFETIME.md` for the full support-lifetime,
security-update, backup, and recovery story.

## `afo-health`

A read-only system health check (Python 3, standard library only). It
modifies nothing and installs nothing.

```sh
./afo-health          # human-readable report
./afo-health --json   # machine-readable report
```

It reports:

- **Disk usage** for `/` (and `/home` when it is a separate mount):
  warning at 80% used, critical at 90% used.
- **Pending security updates:** how many packages have upgrades available
  and how many of those come from `trixie-security`, read from APT data
  (`apt-get -s upgrade` simulation plus `/var/lib/apt/lists`). When APT
  data is absent or unreadable it reports `unknown`, never zero.
- **Support window:** days until Debian Trixie regular support ends
  (2028-08-09) and LTS ends (2030-06-30), and the current phase
  (`regular`, `lts`, or `ended`).
- **AFO component versions:** from `/etc/afo-release` and the `version`
  files under `/usr/share/afo/`. A component with no version file is
  reported as `unknown`.
- **Backup-point status:** the newest backup marker
  (`/var/lib/afo/backup-marker` or
  `~/.local/share/afo/backup-marker` — see
  `docs/development/SUPPORT_LIFETIME.md` §3), or an honest "no backup
  point recorded" when no marker exists.

Exit codes: `0` all OK; `1` warning (disk warning, pending security
updates, LTS phase, or no backup recorded); `2` critical (disk critical,
or support fully ended).

## Backup marker convention

A successful backup run records a marker file. Its first line is the
completion time in ISO 8601 (e.g. `2026-12-11T10:00:00+00:00`); later
lines are free-form notes (tool used, target). The marker writer (a
backup-tool post-backup hook) is not implemented yet — until it exists,
`afo-health` will correctly report that no backup point is recorded.

## Snapshot + backup marker (Milestone 4)

- `afo-upgrade-snapshot` — `check` reports whether `/` is btrfs;
  `create` is dry-run by default and, with `--create`, takes a read-only
  btrfs snapshot plus the package-state snapshot preflight verifies and
  writes the backup markers. On a non-btrfs root it refuses honestly
  and writes no marker (a package list alone is not a backup).
- `afo-backup-marker` — post-backup hook writer: records `--method` and
  `--location` (required, operator/tool-asserted) as JSON marker +
  afo-health marker (+ optional preflight backup-point). Dry-run by
  default; `--write` writes. This implements the marker writer noted
  as missing above.

Tests: `tests/test_afo_recovery_snapshot.py` (temp dirs/mocks only).
