# All For One — Plymouth Boot Splash Design

## Concept

Hero-academy-inspired only: dark navy hero field, the AFO shield emblem
centered, and a segmented progress bar in hero red that fills left to
right as boot progresses. Original AFO artwork only; no third-party
images, no franchise material.

## Animation / progress indicator

`afo.script` (Plymouth `script` plugin) does the following:

1. **Background** — `background.png` (the hero-dark wallpaper, darkened
   ~22% so the emblem and bar read clearly) fills the screen.
2. **Emblem** — `emblem.png` (256×256 shield) centered, 70 px above
   screen center. Its opacity ramps from 0.6 to 1.0 as boot progress
   goes from 0 to 1 (a gentle fade-in, no spinning — the script plugin
   has no sprite rotation, and a spinner would fight the calm boot look).
3. **Progress bar** — 24 red segments (`bar-segment.png`, 28×12 each,
   6 px gaps) in a row below the emblem. Segment *i* lights up (opacity
   0.18 → 1.0) once progress passes *i*/24. No text is drawn: the script
   plugin cannot render fonts, so the bar and emblem carry the whole
   design; Plymouth status messages (fsck, password prompts) are handled
   by Plymouth itself on top of the splash.

Animation is driven purely by boot progress — no wall-clock dependency —
so every frame is deterministic.

## Files a Plymouth theme needs

In `/usr/share/plymouth/themes/afo/` (installed from
`desktop/afo-boot/plymouth/`):

| File | Purpose |
|---|---|
| `afo.plymouth` | Theme descriptor (name, module `script`, script path) |
| `afo.script` | The animation/progress logic above |
| `background.png` | Hero-dark wallpaper, darkened (1920×1080) |
| `emblem.png` | AFO shield emblem (256×256) |
| `bar-segment.png` | One red progress segment (28×12) |

## Enablement (Debian 13)

Requires the Debian packages `plymouth` and `plymouth-themes`
(script plugin is in the base `plymouth` package). These are **not**
in the AFO image package list yet — see `docs/desktop/AFO_ENVIRONMENT.md`.

```sh
cp -r desktop/afo-boot/plymouth /usr/share/plymouth/themes/afo
plymouth-set-default-theme afo
update-initramfs -u
```

## Status

**Designed-only, not executed against a real Plymouth.** The script was
written against the Plymouth script-plugin API and syntax-reviewed, but
no `plymouthd` run exists on this host (Plymouth needs a DRM/KMS
console), so the splash has not been rendered by Plymouth itself.
`preview-plymouth.png` in this directory is a mock render of the design
at ~45% progress, composited with PIL — it shows the intended look, not
a Plymouth screenshot. Verify on a real boot before calling this done.
