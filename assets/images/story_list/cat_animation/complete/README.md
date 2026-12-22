# Cat Room animation prototype — local debug only

Original download: `Yorisoi_Cat_Animation_Sheets (1).zip`; extracted folder has a trailing space. Five source sheet hashes and crop/anchor data are in `manifest.json`. Forty PNGs were prepared, including reference-only candidates. Source originals, approved walking PNGs, audio and story scripts were not replaced.

## Runtime

- Keep the approved seated Cat and six original poses in each walking direction. Walking remains 250 ms per pose.
- Original-source fur sampling and calibrated small mouth overlays extend the approved seated prototype to walking and Cat-only yarn poses. The existing hash-validated speech envelope and real player position determine closed/half/open states. This is a procedural facial prototype, not a complete artist-supplied gait × mouth sprite matrix. Native heads/bodies are not swapped just to change a mouth.
- Jump uses supplied crouch, takeoff, flight and landing illustrations with an eased arc. `jump_up_06` is clipped, `jump_up_08` and `jump_down_04` have baked ground shadows; these are reference-only. Down 03 is also excluded. Bed and chair use the same valid jump silhouettes, mirrored only to face travel.
- Bed uses the existing room bed, not another cushion. The complete curled Cat from sheet 03 has no mattress. A chair is extracted from sheet 01; its seat is explicitly registered to the landing coordinates.
- The original pink yarn ball is isolated from the original background. The blue ball candidates are not used. A single push launches it after 1500 ms; floor motion has friction and damped wall rebounds. Rotation derives from traveled distance/radius. Future activities approach its current position.
- A visible-only split of the original seated tail permits a small pivot sway while seated/narrating. Walking/playing retain their native illustrated tail changes; independent tail rigging for every gait is not claimed.
- Fairy-light glow and four slow vector petals use the same suspended room clock. A shuffled activity bag avoids long rests and immediate repeated blocks.
- Audio pause, buffering, completion, hidden lifecycle, TickerMode, reduced motion and Home/Back suspend the room clock. Mid-jump pause intentionally freezes the jump pose and resumes at the same position; it does not snap to a seated Cat in midair. No wall-clock catch-up is performed.
- Stable keyed depth layers retain the mounted original speaking portrait. Audio APIs, approval/publication gates and other pet rooms are unchanged.

## Reconstructed floor provenance

Built-in **imagegen** edit was used only to recover the rug hidden beneath the original yarn ball/thread. Final prompt: “Remove ONLY the original pink yarn ball and trailing thread at x=80..370,y=975..1115; reconstruct matching cream-pink fluffy carpet. Preserve original room composition, furniture, lighting, toys, colors and perspective. Do not add objects or redesign.”

The generated clean plate was composited through a feathered local mask over a copy of the original. The actual changed pixel bounds are `(60, 952)–(399, 1142)` in the 1024 × 1536 image. All pixels outside these bounds match the original. `cat_room_background.png` itself is unchanged. The separate ball is drawn once over this clean floor.

## Artwork limitations / review still needed

Sheet labels are not reliable: sheet 02 C skips 2/repeats 4; sheet 04 A has seven figures, not eight. Several full-body “talk” images change head, body, texture, eye state and gait at the same time. These were extracted as candidates, not used as interchangeable mouth frames. Redundant or overlapping sheet rows remain in the untouched original ZIP rather than being invented as missing poses.

The source poses still have watercolor/head/body differences. Uniform registration and stable paw anchors cannot make independently drawn poses perfectly identical. Only visible tail pixels exist; a full hidden tail and independently rigged walking/playing tails need artist layers. The very small side-mouth overlays and furniture transitions need final live visual approval; no pixel-perfect or production-ready animation is claimed. No real browser run is proven by widget-test screenshots.

Issue #15 remains open for visual review. No production stories/audio are approved or published by this prototype.
