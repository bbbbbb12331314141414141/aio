// fakebin.h — fake `systemctl` / `dpkg-query` / `clamscan` /
// `clamdscan` / `freshclam` / `pkexec` / `gzip` /
// `afo-firewall-status` scripts used by test_backend.cpp. Kept in a separate header (no Q_OBJECT here) so
// moc's parser never sees the raw-string script bodies.
//
// State lives in $AFO_FAKE_STATE (a fresh temp dir per test):
//   dpkg-installed.txt     package names dpkg-query reports installed
//   units-loaded.txt       systemd unit names that are "loaded"
//   clamav-daemon-active   file present = clamav-daemon.service active
//   afo-shield-onaccess-active
//   clamav-clamonacc-active
//   kernel-config.txt      text returned for /proc/config.gz
//   log.txt                invocation log
#pragma once

namespace {

const char kFakeSystemctl[] = R"FAKE(#!/bin/sh
# Fake `systemctl` for SecurityBackend tests.
STATE="${AFO_FAKE_STATE:-/tmp/afo-fake-state}"
mkdir -p "$STATE"
echo "systemctl $*" >> "$STATE/log.txt"
unit_file() {
  case "$1" in
    clamav-daemon.service) echo "clamav-daemon-active" ;;
    afo-shield-onaccess.service) echo "afo-shield-onaccess-active" ;;
    clamav-clamonacc.service) echo "clamav-clamonacc-active" ;;
    afo-firewall.service) echo "afo-firewall-active" ;;
    *) echo "" ;;
  esac
}
case "$1" in
  is-active)
    # is-active --quiet <unit>
    f=$(unit_file "$3")
    if [ -n "$f" ] && [ -f "$STATE/$f" ]; then exit 0; fi
    exit 3
    ;;
  show)
    # show -p LoadState --value <unit>
    if grep -Fqx "$5" "$STATE/units-loaded.txt" 2>/dev/null; then
      echo "loaded"
    else
      echo "not-found"
    fi
    exit 0
    ;;
  start)
    f=$(unit_file "$2")
    [ -n "$f" ] && touch "$STATE/$f"
    exit 0
    ;;
  stop)
    f=$(unit_file "$2")
    [ -n "$f" ] && rm -f "$STATE/$f"
    exit 0
    ;;
  restart)
    exit 0
    ;;
  reload)
    exit 0
    ;;
  *)
    echo "fake systemctl: unknown args: $*" >&2
    exit 1
    ;;
esac
)FAKE";

const char kFakeDpkgQuery[] = R"FAKE(#!/bin/sh
# Fake `dpkg-query` for SecurityBackend tests. Prints
# "install ok installed" only for packages listed in
# $AFO_FAKE_STATE/dpkg-installed.txt.
STATE="${AFO_FAKE_STATE:-/tmp/afo-fake-state}"
mkdir -p "$STATE"
echo "dpkg-query $*" >> "$STATE/log.txt"
# Last argument is the package name.
for last; do true; done
if grep -Fqx "$last" "$STATE/dpkg-installed.txt" 2>/dev/null; then
  printf 'install ok installed'
  exit 0
fi
echo "dpkg-query: package '$last' is not installed" >&2
exit 1
)FAKE";

const char kFakeClamscan[] = R"FAKE(#!/bin/sh
# Fake `clamscan` / `clamdscan` for SecurityBackend tests. Scans the
# last argument (a file or directory) and reports FOUND for any file
# whose contents contain the literal string EICAR, mimicking the real
# output shape ("<path>: Eicar-Test-Signature FOUND", summary lines,
# exit 1 when infected, 0 when clean). --exclude=<regex> patterns
# skip matching paths, like the real --exclude option.
STATE="${AFO_FAKE_STATE:-/tmp/afo-fake-state}"
mkdir -p "$STATE"
echo "$(basename "$0") $*" >> "$STATE/log.txt"
if [ "$1" = "--version" ]; then
  echo "ClamAV 1.5.5-test/28208-test/Fri Dec 11 06:28:04 2026"
  exit 0
fi
if [ -f "$STATE/clamdscan-down" ] && [ "$(basename "$0")" = "clamdscan" ]; then
  echo "ERROR: Could not connect to clamd" >&2
  exit 2
fi
# Last argument is the scan target; collect --exclude patterns.
TARGET=""
EXCLUDES=""
for arg in "$@"; do
  case "$arg" in
    --exclude=*) EXCLUDES="$EXCLUDES ${arg#--exclude=}" ;;
    --recursive|--infected) ;;
    *) TARGET="$arg" ;;
  esac
done
excluded() {
  for pat in $EXCLUDES; do
    if printf '%s' "$1" | grep -Eq "$pat"; then return 0; fi
  done
  return 1
}
SCANNED=0
INFECTED=0
scan_file() {
  f="$1"
  if excluded "$f"; then return; fi
  SCANNED=$((SCANNED + 1))
  if grep -qF "EICAR" "$f" 2>/dev/null; then
    echo "$f: Eicar-Test-Signature FOUND"
    INFECTED=$((INFECTED + 1))
  else
    echo "$f: OK"
  fi
}
if [ -d "$TARGET" ]; then
  for f in $(find "$TARGET" -type f 2>/dev/null | sort); do scan_file "$f"; done
elif [ -f "$TARGET" ]; then
  scan_file "$TARGET"
else
  echo "ERROR: $TARGET: No such file or directory" >&2
  exit 2
fi
echo ""
echo "----------- SCAN SUMMARY -----------"
echo "Known viruses: 3628211"
echo "Engine version: 1.5.5-test"
echo "Scanned files: $SCANNED"
echo "Infected files: $INFECTED"
echo "Data scanned: 80 B"
echo "Time: 0.100 sec (0 m 0 s)"
if [ "$INFECTED" -gt 0 ]; then exit 1; fi
exit 0
)FAKE";

const char kFakeFreshclam[] = R"FAKE(#!/bin/sh
# Fake `freshclam` for SecurityBackend tests. Pretends to update the
# database: touches daily.cvd in the fake DB dir when
# AFO_FAKE_DB_DIR is set, so signatureInfo() can observe the result.
STATE="${AFO_FAKE_STATE:-/tmp/afo-fake-state}"
mkdir -p "$STATE"
echo "freshclam $*" >> "$STATE/log.txt"
if [ -n "$AFO_FAKE_DB_DIR" ]; then
  mkdir -p "$AFO_FAKE_DB_DIR"
  touch "$AFO_FAKE_DB_DIR/daily.cvd"
fi
echo "ClamAV update process started"
echo "daily.cvd updated (version: 28208-test)"
exit 0
)FAKE";

const char kFakePkexec[] = R"FAKE(#!/bin/sh
# Fake `pkexec` for SecurityBackend tests: runs the command directly,
# standing in for the user approving the privilege prompt.
echo "pkexec $*" >> "${AFO_FAKE_STATE:-/tmp/afo-fake-state}/log.txt"
exec "$@"
)FAKE";

const char kFakeFirewallStatus[] = R"FAKE(#!/bin/sh
# Fake `afo-firewall-status` for SecurityBackend tests. Reports the
# firewall off/on from $AFO_FAKE_STATE/afo-firewall-active, in the
# real helper's JSON shape, with one configured-policy row.
STATE="${AFO_FAKE_STATE:-/tmp/afo-fake-state}"
mkdir -p "$STATE"
echo "afo-firewall-status $*" >> "$STATE/log.txt"
if [ -f "$STATE/afo-firewall-active" ]; then
  ENABLED=true
  MANAGER=firewalld
  FWSTATE=running
else
  ENABLED=false
  MANAGER=none
  FWSTATE="not running"
fi
cat <<EOF
{"enabled": $ENABLED, "manager": "$MANAGER", "firewalld": {"installed": true, "active": $ENABLED, "state": "$FWSTATE", "defaultZone": "afo", "zoneTarget": "DROP", "services": [], "ports": [], "error": null}, "nftables": {"installed": true, "rulesetLoaded": $ENABLED, "afoTablePresent": $ENABLED, "error": null}, "services": {"afo-firewall": "active", "firewalld": "active", "nftables": "inactive"}, "configuredPolicy": [{"action": "drop", "summary": "Drop all input traffic by default"}], "configuredPolicyPath": "/etc/nftables/afo.nft", "error": null}
EOF
exit 0
)FAKE";

const char kFakeGzip[] = R"FAKE(#!/bin/sh
# Fake `gzip` for SecurityBackend tests: only "-dc /proc/config.gz"
# is supported, and it prints $AFO_FAKE_STATE/kernel-config.txt.
STATE="${AFO_FAKE_STATE:-/tmp/afo-fake-state}"
mkdir -p "$STATE"
echo "gzip $*" >> "$STATE/log.txt"
if [ "$1" = "-dc" ] && [ "$2" = "/proc/config.gz" ]; then
  if [ -f "$STATE/kernel-config.txt" ]; then
    cat "$STATE/kernel-config.txt"
    exit 0
  fi
  echo "gzip: /proc/config.gz: No such file or directory" >&2
  exit 1
fi
echo "fake gzip: unsupported args: $*" >&2
exit 1
)FAKE";

} // namespace
