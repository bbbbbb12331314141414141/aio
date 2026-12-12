// fakebin.h — fake `flatpak` / `snap` / `pkexec` scripts used by
// test_backend.cpp. Kept in a separate header (no Q_OBJECT here) so
// moc's parser never sees the raw-string script bodies.
#pragma once

namespace {

const char kFakeFlatpak[] = R"FAKE(#!/bin/sh
# Fake `flatpak` for StoreBackend tests. State in $AFO_FAKE_STATE:
# remotes.txt, installed.txt, log.txt.
STATE="${AFO_FAKE_STATE:-/tmp/afo-fake-state}"
mkdir -p "$STATE"
echo "flatpak $*" >> "$STATE/log.txt"
case "$1" in
  info)
    if grep -Fqx "$2" "$STATE/installed.txt" 2>/dev/null; then
      echo "Name: $2"
      # Real `flatpak info` indents its fields; keep the same shape so
      # the version parser is exercised the same way as live.
      echo "         Version: 1.2.3-test"
      exit 0
    fi
    echo "error: $2 not installed" >&2
    exit 1
    ;;
  remote-list)
    cat "$STATE/remotes.txt" 2>/dev/null
    exit 0
    ;;
  remote-add)
    if ! grep -Fqx "$3" "$STATE/remotes.txt" 2>/dev/null; then
      echo "$3" >> "$STATE/remotes.txt"
    fi
    exit 0
    ;;
  install)
    if ! grep -Fqx "flathub" "$STATE/remotes.txt" 2>/dev/null; then
      echo "error: No remote 'flathub' found" >&2
      exit 1
    fi
    echo "$4" >> "$STATE/installed.txt"
    exit 0
    ;;
  uninstall)
    grep -Fvx "$3" "$STATE/installed.txt" 2>/dev/null > "$STATE/installed.tmp" || true
    mv "$STATE/installed.tmp" "$STATE/installed.txt" 2>/dev/null || true
    exit 0
    ;;
  *)
    echo "fake flatpak: unknown args: $*" >&2
    exit 1
    ;;
esac
)FAKE";

const char kFakeSnap[] = R"FAKE(#!/bin/sh
# Fake `snap` for StoreBackend tests. State in $AFO_FAKE_STATE:
# snap-installed.txt, snap-down (file present = snapd not running), log.txt.
STATE="${AFO_FAKE_STATE:-/tmp/afo-fake-state}"
mkdir -p "$STATE"
echo "snap $*" >> "$STATE/log.txt"
if [ -f "$STATE/snap-down" ]; then
  echo "error: cannot communicate with server: Post \"http://localhost/v2/snaps\": dial unix /run/snapd.socket: connect: no such file or directory" >&2
  exit 1
fi
case "$1" in
  version)
    echo "snap    2.78-test"
    echo "snapd   2.78-test"
    echo "series  16"
    exit 0
    ;;
  list)
    if grep -Fqx "$2" "$STATE/snap-installed.txt" 2>/dev/null; then
      echo "Name    Version  Rev  Tracking       Publisher  Notes"
      echo "$2  1.0-test  123  latest/stable  test-pub   -"
      exit 0
    fi
    echo "error: no snaps found matching \"$2\"" >&2
    exit 1
    ;;
  install)
    echo "$2" >> "$STATE/snap-installed.txt"
    echo "$2 1.0-test installed"
    exit 0
    ;;
  remove)
    grep -Fvx "$2" "$STATE/snap-installed.txt" 2>/dev/null > "$STATE/snap-installed.tmp" || true
    mv "$STATE/snap-installed.tmp" "$STATE/snap-installed.txt" 2>/dev/null || true
    exit 0
    ;;
  *)
    echo "fake snap: unknown args: $*" >&2
    exit 1
    ;;
esac
)FAKE";

const char kFakePkexec[] = R"FAKE(#!/bin/sh
# Fake `pkexec` for StoreBackend tests: runs the command directly,
# standing in for the user approving the privilege prompt.
echo "pkexec $*" >> "${AFO_FAKE_STATE:-/tmp/afo-fake-state}/log.txt"
exec "$@"
)FAKE";

} // namespace
