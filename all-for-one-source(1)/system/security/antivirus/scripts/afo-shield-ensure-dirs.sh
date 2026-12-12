#!/bin/sh
# afo-shield-ensure-dirs.sh — create AFO Shield's runtime directories.
#
# Run once at image build (live-build hook) and on first boot if
# needed. Creates the system quarantine directory with the ownership
# and permissions clamonacc needs: root-owned, clamav group, so the
# daemon (running as clamav) can read quarantined files and root can
# move files into it.
#
#   /var/lib/afo-shield/quarantine   root:clamav 0750
#   /var/log/clamav                  already owned by Debian's
#                                    clamav packages; left alone here.
set -eu

QUARANTINE_DIR="${AFO_SHIELD_QUARANTINE_DIR:-/var/lib/afo-shield/quarantine}"

mkdir -p "$QUARANTINE_DIR"
chown root:clamav "$QUARANTINE_DIR" 2>/dev/null || chown root "$QUARANTINE_DIR"
chmod 0750 "$QUARANTINE_DIR"
echo "afo-shield: quarantine directory ready: $QUARANTINE_DIR"
