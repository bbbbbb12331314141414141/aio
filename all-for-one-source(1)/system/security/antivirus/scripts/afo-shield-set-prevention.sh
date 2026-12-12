#!/bin/sh
# afo-shield-set-prevention.sh — set OnAccessPrevention in clamd.conf.
#
# Called by the AFO Shield app through pkexec (administrator rights):
#   pkexec afo-shield-set-prevention.sh yes|no
#
# It replaces the OnAccessPrevention line in /etc/clamav/clamd.conf
# (or adds one when the line is absent), then restarts clamav-daemon
# so the change takes effect. The app re-reads clamd.conf afterwards
# and only reports success when the file says what was asked.
#
#   yes — block access to a file until it is scanned. Stronger, but
#         the ClamAV documentation warns it "will seriously impact
#         performance if used on commonly accessed directories".
#   no  — detect and quarantine on write (AFO default).
set -eu

MODE="${1:-}"
CONF="${AFO_SHIELD_CLAMD_CONF:-/etc/clamav/clamd.conf}"

if [ "$MODE" != "yes" ] && [ "$MODE" != "no" ]; then
    echo "afo-shield-set-prevention: expected yes or no, got: $MODE" >&2
    exit 2
fi
if [ ! -f "$CONF" ]; then
    echo "afo-shield-set-prevention: clamd.conf not found: $CONF" >&2
    exit 2
fi

# Replace an existing (possibly commented) OnAccessPrevention line,
# or append one when there is none.
if grep -qE '^[[:space:]]*#?[[:space:]]*OnAccessPrevention[[:space:]]' "$CONF"; then
    sed -i -E "s|^[[:space:]]*#?[[:space:]]*OnAccessPrevention[[:space:]]+.*|OnAccessPrevention $MODE|" "$CONF"
else
    printf '\nOnAccessPrevention %s\n' "$MODE" >> "$CONF"
fi

# Restart the daemon so the new setting takes effect. The daemon
# only starts when databases exist (Debian's unit has a
# ConditionPathExistsGlob on main/daily); a restart failure because
# the daemon is stopped is not fatal here — the setting is in the
# file either way.
systemctl restart clamav-daemon.service || true
echo "afo-shield: OnAccessPrevention set to $MODE"
