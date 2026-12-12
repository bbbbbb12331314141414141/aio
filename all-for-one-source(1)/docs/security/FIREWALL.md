# AFO Firewall

All For One ships a firewall on by default: **firewalld over nftables**,
with an AFO default policy that denies unsolicited incoming traffic.
Debian maintains firewalld, nftables, the kernel Netfilter code, and
their security updates; AFO ships only the default policy, two small
helpers, a systemd unit, and the Security panel. AFO does not fork,
patch, rebuild, replace, or shadow Debian packages.

Baseline: `docs/security/SECURITY_MODEL.md` and
`docs/architecture/TECHNICAL_SPECIFICATION.md` both require
"firewalld/nftables enabled by default". This document is the
implementation of that line.

## Chosen stack

| Piece | Debian trixie package | Version | Verified |
| --- | --- | --- | --- |
| Zone manager, D-Bus API, polkit mediation | `firewalld` | 2.3.1-1+deb13u1 | `packages.debian.org`, trixie suite, 2026-12-11 |
| Packet filter engine, `nft` CLI | `nftables` | 1.1.3-1 | `packages.debian.org`, trixie suite, 2026-12-11 |

Why firewalld, not the alternatives:

- **Raw nftables alone** has no runtime manager: no D-Bus API, no
  polkit mediation, no way for an unprivileged desktop panel to query
  status or for an admin to toggle it with an auth prompt. It is the
  engine, not the interface.
- **ufw** also exists in trixie, but it is an iptables-era frontend
  with no zone model and no D-Bus API, it is not in the baseline spec,
  and it would be a second manager fighting firewalld for the same
  kernel ruleset. AFO picks one manager.
- **firewalld** is the zone manager that owns the nftables backend
  (`FirewallBackend=nftables`, its default), exposes status and control
  over D-Bus with polkit (so the panel can read state unprivileged and
  toggle with an admin prompt), and ships a Qt front end
  (`firewall-config`) that fits KDE Plasma. It is what the baseline
  spec names.

## Default policy

The canonical statement is `system/security/firewall/afo.nft`
(nftables syntax). The live form is the firewalld zone
`system/security/firewall/zones/afo.xml` (`afo`, target DROP). The two
must stay in sync: firewalld is authoritative at runtime; the `.nft`
file is the auditable reference and the fallback loaded when firewalld
is absent.

| Direction / traffic | Verdict | Why |
| --- | --- | --- |
| Unsolicited incoming | **Drop** | A desktop should not be reachable by strangers. Zone target DROP (silent) rather than REJECT, so a scanner gets no answer. Includes unsolicited ping. |
| Outgoing | **Allow** | The user initiates connections; blocking them breaks the desktop. |
| Established / related return traffic | **Allow** | Replies to connections we started (web pages, ping replies). |
| Loopback | **Allow** | Local services talking to each other. |
| Invalid connection state | **Drop** | Malformed/state-less packets have no business here. |
| ICMPv6 neighbour discovery + errors (nd-router/neighbor solicit/advert, destination-unreachable, packet-too-big, time-exceeded, parameter-problem) | **Allow** | IPv6 breaks without these: neighbour discovery and path-MTU discovery stop working. No other ICMPv6 type is allowed. |
| DHCPv4 replies (UDP sport 67 → dport 68) | **Allow** | Without it the machine cannot obtain an address on a LAN. |
| DHCPv6 replies (UDP sport 547 → dport 546) | **Allow** | Same, for IPv6 (also the `dhcpv6-client` service in the zone). |
| Forwarding | **Drop** | This machine is not a router. |
| Dropped input, rate-limited to 5/minute | **Log** | `AFO-FW-DROP:` in the kernel log, so a port scan is visible without flooding the log. |

Nothing else is open: **no SSH, no mDNS, no file sharing, no printer
sharing**. Those are opt-in (see "Changing the policy" below).

## Files and install mapping

Source lives in `system/security/firewall/` (see its `README.md`).
The next image build installs them — this component records the wiring
here rather than editing `build/` or any manifest:

| Source | Installed as |
| --- | --- |
| `system/security/firewall/afo.nft` | `/etc/nftables/afo.nft` |
| `system/security/firewall/zones/afo.xml` | `/etc/firewalld/zones/afo.xml` |
| `system/security/firewall/afo-firewall.service` | `/etc/systemd/system/afo-firewall.service` |
| `system/security/firewall/afo-firewall-apply` | `/usr/libexec/afo-firewall-apply` (0755) |
| `system/security/firewall/afo-firewall-status` | `/usr/libexec/afo-firewall-status` (0755) |

Plus a systemd enable step for `afo-firewall.service`, so the firewall
is up on first boot.

## Manifest status — no addition needed

`firewalld` and `nftables` are **already listed** in
`build/common/packages/services.list.chroot` (checked 2026-12-11).
No package needs to be added to any manifest at the next build; the
wiring step is the file installation and the enable step above, plus a
check that both names are still in `services.list.chroot`. Do **not**
add `ufw`: two firewall managers must never be installed with the
intent to run both.

`nftables.service` stays **disabled** on AFO. `afo-firewall.service`
declares `Conflicts=nftables.service` so the raw nftables service and
firewalld never load rulesets at the same time and fight over the
kernel ruleset. The `nftables` package is still required: it provides
the `nft` tool, the engine, and the fallback path.

## How it works at boot

1. `afo-firewall.service` starts after `network-pre.target`.
2. Its `ExecStart` runs `afo-firewall-apply start`:
   - firewalld present → start firewalld if needed, then make `afo`
     the permanent default zone (reload only if the zone changed).
   - no firewalld → load `/etc/nftables/afo.nft` with `nft -f`.
3. The script is idempotent: starting twice changes nothing the
   second time.

Stopping the unit runs `afo-firewall-apply stop`: firewalld stops
(firewalld flushes all filtering rules on exit), or the nft fallback
ruleset is flushed with `nft flush ruleset`. After a stop, filtering
is genuinely off — the panel reports that honestly.

## Changing the policy

### From the desktop

AFO Security → Firewall shows the real status (on/off), the active
rules, and the configured default policy, with a button to turn the
firewall on or off. Turning it on or off needs admin authentication
(polkit/pkexec); a denied prompt is reported in the panel.

### From the terminal (admin)

```sh
# Status — what zone is default, what is open:
firewall-cmd --state
firewall-cmd --get-default-zone
firewall-cmd --list-all --zone=afo

# Temporarily allow SSH (until reload / reboot):
sudo firewall-cmd --zone=afo --add-service=ssh
# Permanently allow SSH:
sudo firewall-cmd --zone=afo --add-service=ssh --permanent
sudo firewall-cmd --reload

# Allow KDE Connect on the LAN (ports 1714–1764, TCP and UDP):
sudo firewall-cmd --zone=afo --add-port=1714-1764/tcp --add-port=1714-1764/udp --permanent
sudo firewall-cmd --reload

# Allow mDNS / printer discovery:
sudo firewall-cmd --zone=afo --add-service=mdns --permanent
sudo firewall-cmd --reload

# Remove something again:
sudo firewall-cmd --zone=afo --remove-service=ssh --permanent
sudo firewall-cmd --reload

# Toggle the whole firewall:
sudo systemctl stop afo-firewall   # filtering off
sudo systemctl start afo-firewall  # filtering on, default policy applied
```

Changes made with `firewall-cmd` affect the live zone immediately and
are written to `/etc/firewalld/zones/afo.xml` when `--permanent` is
used. If you change the zone permanently, update the canonical
`system/security/firewall/afo.nft` in the same change so the two
statements of the policy do not drift apart.

### Editing the ruleset directly

Edit `system/security/firewall/afo.nft`, check it, and run the tests:

```sh
nft --check -f system/security/firewall/afo.nft
python3 -m unittest discover -s tests/security -v
```

Keep the zone XML in sync: every allowance in the `.nft` file needs
its counterpart in `zones/afo.xml` (service, port, or rich rule), and
every allowance needs a comment saying why it exists. A rule without
a justification does not ship.

## The Security panel backend contract

`desktop/afo-security/FirewallPanel.qml` is a standalone component
embedded by the Security app shell (its Firewall tab loads it when the
file exists). It talks to a backend context property: a dedicated
`firewallBackend` when one exists, otherwise the shell's
`securityBackend`. The methods it needs:

- `firewallStatus()` → JSON string, exactly the output of
  `afo-firewall-status` (live `firewall-cmd` / `nft` / `systemctl`
  output, parsed). The shell may run that helper via QProcess.
- `setFirewallEnabled(bool)` → JSON string
  `{"ok": true|false, "message": "..."}`; implemented as `pkexec
  systemctl start|stop afo-firewall.service`, reporting the real
  command result.

With no backend present, or a backend that does not (yet) implement
these methods, the panel shows no status at all — it never guesses or
displays a mock state. "Active rules" are built only from fields the
backend actually observed; "Default policy" is the parsed ruleset
file, labelled as configured, not live.

> Integration note (2026-12-11): the Security backend now implements
> both methods — `SecurityBackend::firewallStatus()` runs the real
> `afo-firewall-status` helper (installed at
> `/usr/libexec/afo-firewall-status`, overridable for tests with
> `AFO_FIREWALL_STATUS_HELPER`) and `setFirewallEnabled(bool)` runs
> `pkexec systemctl start|stop afo-firewall.service`, re-querying live
> state afterwards. Verified live in the app: the Firewall tab shows
> "Firewall off" with the real configured policy, and the toggle
> refuses honestly when the unit is not installed. Backend tests:
> 26/26 (5 firewall tests).

## Verification

```sh
# Python policy/unit tests (only this component's tests):
python3 -m unittest discover -s tests/security -v

# QML panel tests under Xvfb:
mkdir -p /tmp/afo-qml-imports/AFO
ln -sfn "$PWD/desktop/afo-brand" /tmp/afo-qml-imports/AFO/Brand
xvfb-run /usr/lib/qt6/bin/qmltestrunner -import /tmp/afo-qml-imports \
    -input system/security/firewall/tests/tst_firewall.qml

# Ruleset syntax (needs netlink permission; on a host without it, the
# Python structural check in test_firewall.py is authoritative):
nft --check -f system/security/firewall/afo.nft

# Live probe (reports honestly on a host without firewalld):
python3 system/security/firewall/afo-firewall-status \
    --ruleset system/security/firewall/afo.nft
```

## Limits

- The panel can only toggle with admin authentication; without it, it
  reports the failure.
- `nft --check` cannot run in containers or VMs without netlink
  permission; the Python structural check covers syntax shape there,
  and the ruleset is re-checked at image build / first boot, where
  `nft -f` either loads it or fails loudly.
- If an admin deletes `/etc/firewalld/zones/afo.xml`, the apply script
  fails loudly rather than silently running an unintended policy; the
  fallback zone would be firewalld's `public`, which is not the AFO
  default.
- firewalld's D-Bus API is the control path; direct `nft` edits while
  firewalld is running are overwritten on the next firewalld reload —
  use `firewall-cmd` while firewalld is the manager.
