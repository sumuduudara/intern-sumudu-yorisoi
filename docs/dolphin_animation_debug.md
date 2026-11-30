# Approved fixed-base Dolphin — Pet Radio debug integration

The user approved the fixed-base visual preview on 2026-11-29. It is now used
by the existing `DolphinSpeechPortrait` route in **debug Pet Radio only**.
There is no new application entrypoint or separate user playback flow.

## Artwork and screen boundaries

- One immutable, two-eye watercolor base: `assets/images/pets/dolphin_radio_base.png`.
- Home and Story List retain `assets/images/story_list/pet_dolphin.png` and their
  original composite artwork. `StoryPetDesign` is unchanged.
- Cat, Rabbit, Dog and their shared portrait driver are unchanged.
- Three mouth states use only supplied watercolor mouth pigments, aligned to the
  fixed base's lip line. Whole heads, textures, cheeks and snouts never switch.
- Independent eyelids use a base-derived cover plate and supplied watercolor lash
  pixels. A blink never changes the speaking mouth.
- Six pre-rendered PNG layers avoid runtime image processing, extra dependencies
  and large source-frame decoding. Their canvas size is 381×660; display stays
  240 logical pixels high within the unchanged Pet Radio layout.
- Breathing is a 6-second ±0.6% vertical scale; floating is an 8-second ±1.3px
  translation. Both transform the finished portrait together.
- Reduced-motion and disabled `TickerMode` stop movement and close the mouth.
  Missing amplitude data leaves a static approved base. Failed optional layer
  loading does not interrupt the existing audio player.
- Release/profile uses the original static Dolphin; approved animation loading
  is guarded by `kDebugMode` as well as the existing debug Pet Radio route.

## Exact source provenance

The four original files remain byte-identical to the user's latest Downloads:

| Download filename | Original bundled source | Expression |
|---|---|---|
| `Watercolour Dolphin with Blue Scarf-1.png` | `dolphin_mouth_closed.png` | Closed |
| `Cheerful Dolphin with Seashell Scarf-2.png` | `dolphin_mouth_half_open.png` | Half-open |
| `Kawaii Dolphin with Scarf, Happily Speaking-3.png` | `dolphin_mouth_open.png` | Open |
| `Cheerful Watercolour Dolphin with Scarf-4.png` | `dolphin_blink.png` | Blink |

`tool/dolphin_radio_artwork.js` preserves the approved preview recipe. It exports
base/half/open/leftEye/rightEye/lashes; no synthetic mouth or alternate head is
drawn. `dolphin_radio_layers.json` records original and exported SHA-256 hashes,
recipe hash and visual approval. This is artwork approval, **not story/audio
human approval or permission to publish drafts**.

Integrity check (Node only; no browser or cloud call):

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
node tool/build_dolphin_radio_layers.cjs --check
```

Reproduce locally with an existing Playwright installation and Google Chrome:

```bash
node tool/build_dolphin_radio_layers.cjs --write \
  --playwright-module=/tmp/yorisoi-home-browser-check/node_modules/playwright
```

The exporter starts a temporary loopback-only server, reads only four known PNGs
and the recipe, then closes its browser/server. It never calls Firebase or AI.
It refuses to overwrite a different derived file. For another Chrome version or
proposed artwork revision, export to `--output=/tmp/dolphin-new-review` and review
before replacing approved layers. No Playwright/Node package is needed by Flutter.

## Actual audio synchronization

The unchanged audio player supplies `positionStream` and `playerStateStream`.
The existing validated sidecar supplies 40ms amplitude levels bound to the WAV's
SHA-256. A monotonic clock interpolates between real position events.

`DolphinMouthMotion` ports the approved controller without changing other pets:

- EMA attack/release: 45 / 90ms.
- Closed→half >0.18; half→closed <0.10.
- Half→open >0.62; open→half <0.43.
- Minimum state hold 90ms plus candidate confirmation.
- Continuous openness interpolation 50ms; adjacent mouth layers blend.
- Sustained silence 65ms closes/reset; pause, buffering and completion reset
  immediately. Large seeks/replay clear the previous syllable.
- Both eyes blink independently: 120ms close, 50ms hold, 150ms open.

No WAV regeneration, voice setting change, story modification, approval or upload
occurs. All 24 existing stories retain their actual audio ID/revision handoff and
unapproved-local-only playback restrictions. This is amplitude animation, not
phoneme-accurate Japanese visemes.

## Verification

```bash
flutter analyze --no-pub
flutter test --no-pub --concurrency=2
python3 -B -m unittest discover -s tool/tests
node tool/build_dolphin_radio_layers.cjs --check
```

Tests include cross-language parity with the approved preview motion fixture,
hysteresis/jitter, silence/short gaps, stopped-state resets, pixel invariance
outside mouth/eye regions, independent speaking/blink, seek reset, reduced
motion, late asset loading and existing Pet Radio transport/story handoff.
Home/Story List's original Dolphin asset selection is checked separately.

The actual `lib/main.dart` server runs at `http://localhost:8891/` with its existing
`YORISOI_APP_CHECK_DEBUG=true` and `YORISOI_VOICE_PREVIEW=true` defines. It serves
the six exact new layers and the new compiled Dolphin renderer; the existing
process was hot-restarted, without changing authentication or Firebase settings.

Use the existing authenticated session: Home → `今は安心しています。` → Dolphin
story → Play / Pause / Play / seek. Pet Radio should show both eyes; Home/Story
List should retain the original Dolphin. Automated widget tests and compiled
asset checks are distinct from the user's live authenticated browser check.
No native Android/iOS verification is claimed.

## Files in this integration

Modified:

- `lib/presentation/widgets/stories/dolphin_speech_portrait.dart`
- `test/dolphin_speech_portrait_test.dart`
- `docs/dolphin_animation_debug.md`

Added:

- `lib/development/dolphin_mouth_motion.dart`
- `lib/presentation/widgets/stories/dolphin_radio_layers.dart`
- `tool/dolphin_radio_artwork.js`
- `tool/build_dolphin_radio_layers.cjs`
- `test/dolphin_mouth_motion_test.dart`
- `test/dolphin_pet_radio_test.dart`
- `test/fixtures/dolphin_mouth_motion_v1.json`
- `assets/images/pets/dolphin_radio_base.png`
- `assets/images/pets/dolphin_radio_half.png`
- `assets/images/pets/dolphin_radio_open.png`
- `assets/images/pets/dolphin_radio_left_eye.png`
- `assets/images/pets/dolphin_radio_right_eye.png`
- `assets/images/pets/dolphin_radio_lashes.png`
- `assets/images/pets/dolphin_radio_layers.json`

The original sources, other pets, main entrypoint, authentication, Home/Story List,
Firebase configuration, audio files and stashes are not modified by this integration.

## Final automated results — 2026-11-29

- `flutter analyze --no-pub`: **No issues found**.
- Full Flutter suite: **530 passed / 3 skipped** (not a claim that skipped live
  integration tests ran).
- Python audio/envelope/server suite: **52 passed**.
- Export integrity check: **PASS**, approved source/recipe/six derived layers.
- Flutter fixed-base closed/half/open/blink/speaking+blink renders were inspected.
- **149 protected files** remained byte-identical, including original UI/pet
  images, Cat/Rabbit/Dog/shared driver, Home/Story List, Pet Radio routing,
  and existing local story audio/metadata. All 24 distinct WAV hashes match;
  draft/humanApproved=false/audioApproved=false remain unchanged.
- The original 8891 server serves the six exact layer PNGs and compiled new
  `DolphinRadioPainter` / layer-loader modules.
- The user will perform the final visual check in their existing authenticated
  browser session. That live visual acceptance is **not claimed as completed**.
- No Git operations, commits, pushes or stash modifications were performed.
