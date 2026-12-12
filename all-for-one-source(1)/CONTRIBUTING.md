# Contributing to All For One

All For One uses a monorepo while the platform is being established.

## Branches

- `main` — stable, reviewed code
- `develop` — active integration
- `feature/*` — individual features
- `release/*` — release preparation
- `hotfix/*` — urgent fixes

## Rules

1. Keep AMD64 and ARM64 working from shared source and shared manifests.
2. Put architecture differences in the architecture package list or hardware
   profile, not in duplicated desktop/system code.
3. Do not add a package to an image manifest until its Debian Trixie name and
   architecture availability have been checked.
4. Do not claim boot, install, hardware, or security support without a
   recorded test on the relevant target.
5. Preserve upstream copyright and licence notices. Do not imply Debian or
   KDE endorsement.
6. Run `make validate` and `make test` before submitting changes.

## Licensing direction

Original AFO system and desktop code should use GPL-3.0-or-later unless a
component has a documented reason to use another compatible licence.
Documentation should use CC BY-SA 4.0. AFO names and logos remain project
trademarks and are not licensed for misleading redistribution.
