# Cat extra animation candidates — asset preparation only

Source: `~/Downloads/cat_extra_animation_sheet.png` (1536 × 1024). Original pixels were extracted; no poses were invented, mirrored, redrawn or interpolated. Existing approved Cat and walking assets remain unchanged.

## Files

| Folder | Contents | Canvas | Anchor |
|---|---|---|---|
| yarn | 6 full poses + 6 `cat_visible` + 6 `ball_visible` layers | 320 × 256 | (132, 224), common source ground reference |
| looking_around | 4 seated poses, orange accent marks removed | 320 × 256 | (132, 224), paw/body center |
| sleeping | 4 Cat+cushion compositions, Z marks removed | 320 × 256 | (160, 224), cushion ground center |
| tail | 4 standalone tail candidates, motion marks removed | 256 × 256 | (86, 222), approximate cut-root anchor |

`manifest.json` records every file hash, source crop, scaling, anchor, preview timing and limitation. All PNGs have true transparent margins; the opaque cream background in GIFs belongs only to the preview.

## Layer use

Matching `cat_visible_NN` and `ball_visible_NN` layers have identical canvases and exclusive pixel masks. Compositing them at (0, 0) recreates `yarn_NN.png`. The split does not reconstruct the paw or ball concealed by the other object. At some contact edges, visible pieces are incomplete; these are not independent production props. Use the full pose for faithful visual previews.

The sleeping cushion is NOT a chair. Its covered area is unavailable; the faithful combined image is retained instead of exporting incorrect cutouts.

## Missing or unsuitable artwork

- No jumping poses or chair exist in this source. A jump requires matching crouch, takeoff, ascent, apex, descent, landing and settle poses, plus a separate chair if interaction with a chair is intended.
- Looking poses change head/body proportions and flip the drawn tail to opposite sides. They need visual approval or consistent artist layers before use as a fixed-base look animation.
- Tail drawings have different flat roots and are not registered to the approved original Cat. Do NOT overlay them on an image that already contains a tail. Request a tail-free matching body, separate complete tail and a confirmed pivot; walking needs corresponding per-pose body/tail registration.
- Source resolution is small. Only uniform group scaling/translation was used; original pose/anatomy differences remain. Edge cleanup can remove very faint pixels and does not promise perfect high-resolution watercolor contours.
- No approved seamless animation or runtime integration is implied. These are reusable source candidates for visual review.

## Preview timing

Yarn uses 500–1100 ms holds with a return sequence; looking uses 1300–1800 ms holds; sleeping uses 1200–2600 ms holds; tails use 650–700 ms holds. No optical flow, synthetic frames or ghosting crossfades are included. GIF palettes have limited colors; PNG files are the full RGBA assets.

## Integration

Cat Room now uses the six `cat_visible` yarn poses and looking poses 01/03 in debug mode during ready/playing story audio. Poses 02/04 are not cycled because their drawn tail changes sides. The original speaking portrait remains mounted and supplies audio-synced mouth/blink/breathing during seated narration; the walking/yarn poses now use calibrated small source-fur mouth overlays driven by the same real audio envelope. These are procedural prototype overlays, not a complete artist-supplied gait/mouth matrix.

Only these compatible PNGs are registered in `pubspec.yaml`. Yarn Cat-only poses are mirrored at render time to approach the existing background ball from its right; the PNG files are unchanged. The current complete-room prototype separates the existing pink background ball and draws it once over a locally reconstructed floor patch; it does not add another cushion. Sleeping compositions and standalone tail candidates are not integrated. Pause, buffering, completion, hidden lifecycle, TickerMode and reduced motion suspend room choreography without moving the saved position.

`manifest.json` remains the original asset-extraction snapshot; its preparation-only state is historical. Keep these candidates separate from the approved `walking/` folder and original Cat image.
