#!/bin/sh
# afo-shield-freshclam-run.sh — run Debian's freshclam once, then make
# sure clamd + on-access protection are running if signatures exist.
#
# AFO-original helper for afo-shield-signatures.service (first
# download, "bootstrap" mode) and afo-shield-freshclam.service
# (6-hour update, "update" mode). It exists because systemd only
# runs ExecStartPost= when ExecStart= succeeds: a freshclam run that
# downloaded usable signatures and then failed (mirror hiccup on a
# later database, DNS blip) used to leave clamav-daemon
# condition-skipped until the next timer run — on a first boot with
# no signatures shipped, that meant no daemon at all (Adrian's live
# test, 2027-01-01). Here the start/reload step runs regardless of
# freshclam's exit code, and the exit code is still propagated so
# the bootstrap unit's Restart=on-failure can retry.
#
# Silent by design (Adrian, 2026-12-19): no GUI, no popups, journal
# output only. Nothing here blocks the greeter: both units are
# timer/Wants-triggered and ordered after nothing on the graphical
# path.
#
# The AFO_* overrides exist for the unit tests; the shipped units do
# not set them, so production always uses the Debian paths.
set -u

MODE="${1:-update}"
DB_DIR="${AFO_CLAMAV_DB_DIR:-/var/lib/clamav}"
LOG_DIR="${AFO_CLAMAV_LOG_DIR:-/var/log/clamav}"
RUN_DIR="${AFO_CLAMAV_RUN_DIR:-/run/clamav}"
FRESHCLAM_BIN="${AFO_FRESHCLAM_BIN:-/usr/bin/freshclam}"
SYSTEMCTL_BIN="${AFO_SYSTEMCTL_BIN:-systemctl}"
GETENT_BIN="${AFO_GETENT_BIN:-getent}"
# Bounded wait for DNS before giving up this attempt. At boot the
# network may need a few seconds after network-online.target; when
# truly offline the bootstrap unit retries every 5 minutes instead
# of hanging here. The 6-hour update gets a shorter wait.
if [ "$MODE" = "bootstrap" ]; then
    NET_WAIT_SEC="${AFO_FRESHCLAM_NET_WAIT_SEC:-90}"
else
    NET_WAIT_SEC="${AFO_FRESHCLAM_NET_WAIT_SEC:-30}"
fi

log() { printf 'afo-shield-freshclam-run: %s\n' "$*"; }

have_signatures() {
    # clamd needs both databases; Debian's clamav-daemon.service
    # condition-checks daily.*, afo-shield-onaccess.service main.*.
    for db in main daily; do
        if [ ! -s "$DB_DIR/$db.cvd" ] && [ ! -s "$DB_DIR/$db.cld" ]; then
            return 1
        fi
    done
    return 0
}

ensure_daemon_running() {
    # Reload a running clamd with the new databases (freshclam's
    # NotifyClamd also does this; belt and braces), otherwise start
    # the daemon and on-access scanner now that their conditions
    # can pass. Never fail the update because of this step.
    if "$SYSTEMCTL_BIN" is-active --quiet clamav-daemon.service; then
        "$SYSTEMCTL_BIN" reload clamav-daemon.service || true
    else
        "$SYSTEMCTL_BIN" start clamav-daemon.service \
            afo-shield-onaccess.service || true
    fi
}

wait_for_network() {
    deadline=$(( $(date +%s) + NET_WAIT_SEC ))
    while :; do
        if "$GETENT_BIN" hosts database.clamav.net >/dev/null 2>&1; then
            return 0
        fi
        [ "$(date +%s)" -ge "$deadline" ] && return 1
        sleep 5
    done
}

case "$MODE" in
    bootstrap|update) ;;
    *) log "unknown mode: $MODE (want bootstrap or update)" >&2; exit 2 ;;
esac

# Bootstrap with signatures already present (manual start, or the
# race where the 6-hour update landed them first): no download, no
# network wait — just make sure the daemon is up.
if [ "$MODE" = "bootstrap" ] && have_signatures; then
    log "signatures already present; ensuring clamav-daemon is running"
    ensure_daemon_running
    exit 0
fi

mkdir -p "$DB_DIR" "$LOG_DIR" "$RUN_DIR" || exit 1

# Serialize against the other freshclam unit: two freshclam
# processes on one database directory make one of them fail. The
# bootstrap waits for a running update (then re-checks below); an
# update that finds the bootstrap running simply skips — the
# bootstrap is already fetching the newest databases and will
# start the daemon itself.
exec 9>"$DB_DIR/.afo-freshclam.lock" || exit 1
if [ "$MODE" = "bootstrap" ]; then
    if ! flock -w 960 9; then
        log "another freshclam run held the lock over 16min; retrying later" >&2
        exit 1
    fi
    if have_signatures; then
        log "signatures arrived while waiting; ensuring clamav-daemon is running"
        ensure_daemon_running
        exit 0
    fi
else
    if ! flock -n 9; then
        log "another freshclam run is in progress; skipping this update"
        exit 0
    fi
fi

if ! wait_for_network; then
    log "no network/DNS for database.clamav.net after ${NET_WAIT_SEC}s; will retry" >&2
    exit 1
fi

"$FRESHCLAM_BIN"
rc=$?

if have_signatures; then
    ensure_daemon_running
else
    log "freshclam exited $rc and signatures are still missing" >&2
fi
exit "$rc"
