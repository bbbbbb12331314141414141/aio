# AFO system components

Debian maintains the base system packages. This directory contains only
AFO-original utilities and services.

Initial component:

- `afo-info/` — system identity and diagnostics entry point

Planned components:

- `afo-daemon/` — narrow polkit-mediated D-Bus service
- `afo-hardware/` — hardware and firmware reporting
- `afo-update/` — APT-based update policy, history, and recovery hooks
- `afo-recovery/` — recovery and rollback tooling
