# AFO Firewall

Default firewall for All For One: **firewalld over nftables**, both
maintained by Debian. AFO ships only the default policy, the small
apply/status helpers, and the Security panel — no Debian package is
forked, patched, rebuilt, replaced, or shadowed.

Full user documentation: `docs/security/FIREWALL.md`.

## Chosen stack

| Piece | Debian trixie package | Version verified |
| --- | --- | --- |
| Manager (zones, D-Bus API, polkit) | `firewalld` | 2.3.1-1+deb13u1 |
| Packet filter engine + `nft` CLI | `nftables` | 1.1.3-1 |

Verified 2026-12-11 against `packages.debian.org` (trixie suite).
Both packages are already listed in
`build/common/packages/services.list.chroot` — no manifest addition is
needed; the wiring step at the next build is to install the files below
and enable `afo-firewall.service` (see "Install mapping").

Why firewalld, not raw nftables or ufw: the baseline spec
(`docs/security/SECURITY_MODEL.md`, `docs/architecture/TECHNICAL_SPECIFICATION.md`)
says "firewalld/nftables enabled by default"; firewalld is the zone
manager that owns the nftables backend, has a D-Bus API and polkit
mediation (so an unprivileged panel can query status and an admin can
toggle it with an auth prompt), and ships a Qt front end
(`firewall-config`) that fits KDE Plasma. ufw also exists in trixie but
is an iptables-era frontend with no zone model and no D-Bus API, and it
is not in the baseline spec.

## Files

| File | Installed as | What it is |
| --- | --- | --- |
| `afo.nft` | `/etc/nftables/afo.nft` | Canonical default policy in nftables syntax; also the fallback loaded when firewalld is absent. |
| `zones/afo.xml` | `/etc/firewalld/zones/afo.xml` | Live form of the policy: firewalld zone `afo`, target DROP. |
| `afo-firewall.service` | `/etc/systemd/system/afo-firewall.service` | AFO-original unit; the panel's toggle handle. Enabled by default. |
| `afo-firewall-apply` | `/usr/libexec/afo-firewall-apply` | AFO-original script the unit runs: set the `afo` default zone, or load the nft fallback; stop removes filtering. |
| `afo-firewall-status` | `/usr/libexec/afo-firewall-status` | Python helper: reports real live state as JSON for the panel backend and for tests. Never invents state. |
| `tests/tst_firewall.qml` | — | qmltestrunner suite for the Firewall panel (mock backend, repo pattern). |
| `tests/` (see `tests/security/test_firewall.py`) | — | Python policy/unit tests, run by `make test`. |

## Default policy

Deny unsolicited incoming, allow outgoing and established/related,
allow loopback, allow only the ICMPv6 types IPv6 needs and DHCP client
replies (UDP 68 v4, UDP 546 v6), drop forwarding, rate-limited logging
of dropped input. No service port is open — no SSH, mDNS, file or
printer sharing. Each allowance is justified in `afo.nft` and in
`docs/security/FIREWALL.md`.

## Install mapping (wiring step for the next image build)

The coordinator (or the next build) copies these files into the image
— this component does not edit `build/` or any manifest:

```
system/security/firewall/afo.nft              -> config/includes.chroot/etc/nftables/afo.nft
system/security/firewall/zones/afo.xml        -> config/includes.chroot/etc/firewalld/zones/afo.xml
system/security/firewall/afo-firewall.service -> config/includes.chroot/etc/systemd/system/afo-firewall.service
system/security/firewall/afo-firewall-apply   -> config/includes.chroot/usr/libexec/afo-firewall-apply  (0755)
system/security/firewall/afo-firewall-status  -> config/includes.chroot/usr/libexec/afo-firewall-status (0755)
```

plus a systemd enable step for `afo-firewall.service` (preset or
enable in the image build), and a check that `firewalld` and
`nftables` are still listed in `services.list.chroot` (they already
are). `nftables.service` stays disabled: `afo-firewall.service`
conflicts with it so the two never fight over the kernel ruleset.

## Backend contract for the Security panel

`desktop/afo-security/FirewallPanel.qml` talks to a backend context
property supplied by the Security app shell: a dedicated
`firewallBackend` when one exists, otherwise the shell's
`securityBackend`. The methods it needs:

- `firewallStatus()` → JSON string, exactly the output of
  `afo-firewall-status` (the shell may run that helper via QProcess).
- `setFirewallEnabled(bool)` → JSON string
  `{"ok": true|false, "message": "..."}`; implementation: `pkexec
  systemctl start|stop afo-firewall.service`, reporting the real
  command result. Toggling needs admin auth; a denied prompt is
  reported, not hidden.

When no backend is present, or the backend does not (yet) implement
these methods, the panel says so plainly and shows no status at all —
it never guesses or displays a mock state. (As of 2026-12-11 the
Security shell exposes `securityBackend` without firewall methods, so
the panel reports that honestly until the shell adds them; no panel
change is needed when they land.)

## Tests

```sh
# Python policy/unit tests (only this component's tests):
python3 -m unittest discover -s tests/security -v

# QML panel tests under Xvfb (stage the brand import first):
mkdir -p /tmp/afo-qml-imports/AFO
ln -sfn "$PWD/desktop/afo-brand" /tmp/afo-qml-imports/AFO/Brand
xvfb-run /usr/lib/qt6/bin/qmltestrunner -import /tmp/afo-qml-imports \
    -input system/security/firewall/tests/tst_firewall.qml

# Ruleset syntax check (needs privileges to open netlink; on a host
# without them it reports the environment limit and the Python
# structural check in test_firewall.py is authoritative instead):
nft --check -f system/security/firewall/afo.nft

# Live status probe against the repo ruleset file:
python3 system/security/firewall/afo-firewall-status \
    --ruleset system/security/firewall/afo.nft
```

## Limits

- `nft --check` cannot run in containers/VMs without netlink
  permission; the Python structural check covers syntax shape there.
- The panel can only toggle with admin authentication (polkit/pkexec);
  without it, it reports the failure.
- firewalld's `public` zone is the fallback if an admin removes the
  `afo` zone file; the apply script then fails loudly rather than
  silently running an unintended policy.
