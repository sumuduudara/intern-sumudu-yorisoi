# Supplied Dolphin GIF — debug Radio Room only

- `sprite_animation.gif` is an unchanged copy of the user's original GIF.
- `frame_00.png`–`frame_11.png` are composited RGBA frames extracted from that GIF.
- All frames retain 180 ms timing; the complete native cycle is 2160 ms.
- `manifest.json` records dimensions, timing, source/frame SHA-256 hashes and
  inspected shell anchors. No story/audio publication state is changed.

The GIF face differs from the approved fixed-base Radio face. The room uses
actual GIF artwork below the scarf, registered uniformly at the shell anchor.
The existing `DolphinSpeechPortrait`, mouth smoothing, audio position handling,
blink timing and all six approved facial PNGs are preserved. The GIF face/halo
is explicitly clipped away; it never replaces eyes or mouth. The supplied
body's fin/tail silhouettes are played at their original cadence, without
facial projection, mesh deformation or regenerated character artwork.

Room-only composition is inside the existing portrait's breathing/floating
transform. A gentle additional rigid float/tilt moves face and GIF body
as one unit. Reduced-motion and missing-GIF fallback show the complete original
approved portrait. This composite is intentionally not full-frame GIF playback.
The source GIF's small pose-to-pose changes remain; no new in-between artwork
is invented. Existing Home/Story List Dolphin artwork is unchanged.

## Current room refinement — 2026-12-13

The active Pet Radio route now uses `DolphinOriginalBody` and the original
`dolphin_radio_base.png` throughout. The GIF composition was retired from the
active room because its shorter torso and different scarf proportions did not
match the approved face. The original GIF, all 12 frames and metadata remain
unchanged for reference and recovery; the GIF is not deleted or regenerated.
The original-artwork fallback animates only localized fins/tail and a small
whole-character float. The existing facial painter/timing/assets are preserved.
