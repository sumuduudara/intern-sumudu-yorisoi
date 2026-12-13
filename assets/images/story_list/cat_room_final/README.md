# Cat Room — final reference composition

Reference: user-provided `cat_room_final_reference.webp` (941 × 1672).
The reference SHA-256 and new asset hashes are in `manifest.json`.

These are new sibling assets. Original Cat portraits, animation sprites, old room
images, stories, speech envelopes and audio files have not been replaced.

## Layers and provenance

- `background.png`: clean 941 × 1000 room plate, reconstructed from the reference
  with the built-in image generation tool; no Cat, UI, bed, seat or movable toys.
- `bed.png`: transparent cream/blush hooded bed derived from the reference.
- `seat.png`: transparent left pink cushion/cream paw pillow. The approved
  reference has a floor seat, not a conventional chair. It now remains decor;
  Cat furniture landing is disabled.
- `ball.png`: transparent muted peach yarn, rendered once and moved separately.
- `foreground.png`: deterministic visible-pixel mask from `background.png` at
  identical coordinates. Fixed flowers, pot, lantern and table occlude the Cat
  and bed correctly. This is not a second displaced background.

Image generation edit instructions: retain the approved watercolor palette,
composition, lighting and perspective; remove the Cat, interface and movable
objects and reconstruct the hidden floor/wall for the background. For each
prop, isolate only the matching reference object onto transparency, preserving
its muted colors and perspective, and recover only obscured edges. No Cat
artwork was generated or substituted. Generated source filenames are recorded
in the manifest. Only new prop alpha cleanup, tight cropping and resizing were
performed after generation.

## Runtime

`cat_room_design.dart` owns Cat-only colors, scene ratio, furniture rectangles
and landing points. `cat_room_behavior_plan.dart` reuses the shared behavior
controller, selected walking sprites and yarn physics. Jumping, climbing,
furniture landing and sleeping are disabled in the Cat plan. Awake seated narration with
blinking replaces sleeping/curling rest during playback. Existing player state,
position and speech-envelope streams remain the sources of animation timing.

The Cat Room remains debug-only. Other pet rooms retain their existing UI.
A single scrollable portrait composition supports narrow screens and larger
text. Required draft status and actual audio credit remain visible in the player.

## Visual verification limits

The clean plate and occluded prop edges are reference-guided reconstructions,
not original layered designer exports. Pixel-perfect equality is not claimed.
Flutter-rendered idle, floor walking, gaze and activity captures are inspected; the
user's authenticated browser session is a separate final live visual check.
Archived jump/action sprites remain untouched; further facial and
lip-sync polish belongs to Issue #16. This update does not finalize Issue #15.

## Verification — 2026-12-11

- Focused Flutter regressions: **57 passed** (11 test files).
- Offline Python image/integrity checks: **6 passed**.
- `flutter analyze --no-pub`: **No issues found**.
- Existing main.dart server at localhost:8891 hot-restarted with its existing
  App Check / voice-preview / diagnostics configuration, without compilation
  errors. All five new PNG URLs returned HTTP 200 and matched local hashes.
- Existing tracked/untracked artwork, story/audio/envelope assets and protected
  service/configuration files in the start-of-task hash snapshot are unchanged.
  No Git commands, stash operations, Firebase changes or audio regeneration.
- This is Flutter-rendered visual verification plus server/asset verification;
  no fresh authenticated Chrome playback/visual pass is claimed. Full Flutter
  suite was not rerun; the focused playback, lifecycle, navigation, animation,
  reduced-motion and other-pet regression suite was run.

## Files changed by this update

- `lib/presentation/widgets/stories/cat_room_design.dart` (new Cat-only tokens).
- `lib/presentation/widgets/stories/cat_radio_room_view.dart` (portrait layout).
- `lib/presentation/widgets/stories/cat_room_behavior_plan.dart` (paths/landings).
- `lib/presentation/widgets/stories/cat_room_walker.dart` (separate room layers,
  contact shadow, awake rest; original portrait remains mounted).
- `lib/presentation/widgets/stories/cat_room_effects.dart` (soft lights/petals/shadow).
- `lib/presentation/screens/pet_radio_preview_screen.dart` (Cat-only controls).
- `pubspec.yaml` (new asset folder).
- `test/cat_radio_room_test.dart`, `test/cat_room_behavior_plan_test.dart`,
  `test/cat_room_activity_test.dart`, `test/cat_room_walker_test.dart`.
- `tool/tests/test_cat_room_final_assets.py` (new offline checks).
- This directory: five new PNGs, `manifest.json`, and this README.

Previous Issue #15 work and furniture artwork are preserved. The left floor
seat stays decorative; furniture landings are now disabled. Reconstructed hidden areas and
existing action-pose differences still require visual acceptance; further
character refinements remain Issue #16 work.

## Previous floor-only refinement — 2026-12-11

- Cat height and width are approximately 75% of the previous reference-room
  implementation. Background, furniture, colors and player are unchanged.
- `cat_room_gait.dart` calibrates six selected direction-specific source poses
  (01/03/05 per direction). PNG alpha confirms their paw baselines and heights.
  Remaining poses and jump/sleep assets are preserved, but not selected.
- Ground-distance-driven gait replaces a separate six-frame wall-clock loop.
  At steady speed, each pose slot is approximately 250 ms. The Cat opts into
  a short 8% movement ramp via the shared controller; its default behavior is
  unchanged for all existing callers/other rooms.
- The floor-only shuffled plan combines varied left/right walks, 0.9–1.4 s
  rests, awake upward/around/downward gaze, and a gentle physical yarn push.
  There are no jumps, furniture landings or sleeping behaviors.
- Original seated narration, mouth sync, blinking, breathing and tail animation
  remain mounted. Walking/yarn mouth overlays still use the existing audio
  envelope. No artwork, scripts, audio or speech envelopes were regenerated.
- Latest focused regression run: **63 Flutter tests passed** (12 files);
  **6 Python integrity tests passed**; `flutter analyze --no-pub`: **No issues**.
  This supersedes the earlier 57-test count above; not a full-suite rerun.
- Both walking directions and all three gaze states were rendered for visual
  inspection. The original source sprites still have small pose/texture
  differences; an artist-authored smooth rig and further lip-sync refinement
  remain Issue #16 work. No fresh authenticated Chrome visual pass is claimed.

Files for this refinement: `cat_room_behavior_plan.dart`, `cat_room_walker.dart`,
new `cat_room_gait.dart`, the optional backwards-compatible ramp in
`pet_room_behavior_controller.dart`; their controller/plan/walker/activity tests,
new `test/cat_room_gait_test.dart`, and this README. Other pet files are unchanged.

## Previous grounded-rig refinement — 2026-12-11

The current Cat renderer replaces whole-body PNG cycling with a small Flutter
mesh rig. It runtime-masks the ORIGINAL `walking/walk_right_01.png` into one
stable torso, head, tail and four limb textures. No new character artwork was
generated, no PNG files were edited and no Rive/package dependency was added.
Other archived walking, yarn, jump and sleep artwork remains untouched.

- Approved 75% visual scale, room artwork and player remain unchanged.
- Continuous 1.5 s lateral walk: left hind → left front → right hind → right
  front. Each stance foot's backward motion exactly cancels body ground travel.
  Swing feet lift and return; subtle body bob supplies weight shift. Left walks
  mirror the SAME source, so head/body texture cannot alternate between sprites.
- Short standing preparation and planted-foot settling replace repeated sitting
  swaps at each stop. The original seated speaking portrait remains mounted and
  appears at startup/controlled turning transitions. A short blend bridges
  orientations; it is not a complete artist-drawn sit/turn sequence.
- The forepaw lifts, extends, contacts, pushes and retracts. `catYarnContact`
  (1550 ms) is shared with ball physics. The original visible toe pixel is mapped
  through the same skin transform and positioned on the ball's near surface.
  Contact geometry accounts for the ball radius, not the bounding rectangle of
  its rotating square canvas. The ball remains stationary before contact.
- Cat head aim tracks the ball; the Cat follows when the ball rolls away, but
  waits when a rebound brings it closer. Gentle independent tail/blink/breathing
  and existing real-audio mouth envelopes remain active. The rig freezes with
  audio pause/buffering/completion, hidden lifecycle and reduced motion.
- No jumping, climbing, furniture landings or sleeping were reintroduced.

Verification: **72 focused Flutter regressions passed** across 13 test files;
the strengthened ball/rebound plan tests also passed (3 tests, already included
in that suite's scope). **6 Python asset-integrity checks passed** and
`flutter analyze --no-pub` reported **No issues**. This is not a full-suite run.
Rendered room sequences cover both directions, lift/reach/contact/push/retract,
up/down gaze and sit/stand preparation. No new authenticated browser playback
verification is claimed.

Changed source: new `cat_grounded_rig.dart`, `cat_room_walker.dart`,
`cat_room_gait.dart`, `cat_room_behavior_plan.dart`, and the optional
`PetRoomStep.focusObject` metadata in the existing shared controller. Tests:
new `cat_grounded_rig_test.dart`, updated gait/plan/walker/activity tests.
No other pet UI, original images, audio, story scripts, Firebase settings,
publication gates or Git/stash state was changed.

Limitations: a 2D puppet derived from one side-view painting can show slight
limb texture deformation during a large reach. Sitting/turning still uses a
short blend and can show a brief double silhouette; it is not an artist-rigged
3D turn. Further artist-authored transition poses and lip-sync polish remain
future refinements, not claims of fully realistic animation. Debug-only scope
and the prior reference-reconstruction limitations remain in force.

## Current complete-limb / posture correction — 2026-12-12

The cut-out problem was confirmed in the original runtime masks: their union
lost 506 source pixels with alpha loss greater than 80. Some limb mesh rectangles
were smaller than their own masks, and hard upper/lower bone switching split the
skin mapping at knee rows. The earlier sit/stand sequence crossfaded unrelated
full-body silhouettes rather than moving the joints.

Current corrections:

- Complete head/tail/torso/chest/limb masks retain all originally visible source
  pixels at that threshold (lost count **0**). Each of the four limb masks is one
  connected component and fits entirely inside its mesh texture bounds.
- Smooth bone weights join upper/lower limb skinning continuously. Proximal fur
  overlaps the shoulder/hip sockets. The entire hind-leg mesh is rendered: there
  is **no extra moving hind-leg eraser/occlusion clip**. Natural overlap comes
  from actual torso, haunch and chest artwork painted in anatomical depth order.
- One constant-scale side-view Cat rig handles seated, rising, standing, walking
  and lowering poses. The original frontal portrait stays mounted as an error
  fallback and is never faded over the active rig. No replacement Cat artwork,
  new PNG, tint or global theme change was introduced.
- The existing behavior controller carries optional `PetRoomPosture` metadata
  on resting steps. Movement decelerates normally, plants the remaining swing
  paws, folds the hind legs, lowers the haunches and reaches an awake seated pose.
  The reverse rises, prepares a stance and resumes walking. Footfalls carry their
  cumulative phase across stops instead of restarting a sprite cycle.
- Torso texture transforms are rigid (no whole-body stretching). Forepaws keep
  their floor anchors during posture changes. Hindpaws reposition with a small
  lift before folding; they do not slide while planted. Pause/buffering/hidden
  lifecycle/reduced-motion still use the same suspended behavior clock.
- The approved Cat scale, room/player, yarn contact physics, mouth envelopes,
  audio/story data, authentication, Firebase and other pet rooms are preserved.
  No jumping, climbing or sleeping was reintroduced.

Verification: **80 focused Flutter tests passed** across 15 files, including
147 transparent walking/lowering/rising frames checked for missing torso
coverage, disconnected parts and floor penetration. The actual Cat Room widget
also rendered a complete 228-frame, **11.4-second** sequence; overview and denser
transition windows were inspected using Video Understanding (silent test clip).
**6 Python asset checks passed**; `flutter analyze --no-pub`: **No issues**.
This is focused regression/render verification, not a fresh authenticated Chrome
or live-audio manual pass and not a full Flutter suite rerun.

New files: `lib/presentation/widgets/stories/cat_rig_posture.dart`,
`test/cat_rig_coverage_test.dart`, `test/cat_room_transition_test.dart`.
Updated files: `cat_grounded_rig.dart`, `cat_room_walker.dart`,
`cat_room_behavior_plan.dart`, optional pose metadata in the common behavior
controller, and their existing rig/room/walker/activity/plan regression tests.
Original images, audio, scripts and backups remain untouched.

Visual limits: this remains an articulated 2D watercolor prototype, not an
artist-authored 3D skeleton or multi-view turn sheet. Fine limb-texture bending
and the mirrored side-view direction change can still look stylized. Sitting
naturally occludes portions of the hind limbs behind the haunches; those limbs
remain complete underneath. Lip-sync refinements remain Issue #16 work.
Issue #15 is not finalized by this correction.
