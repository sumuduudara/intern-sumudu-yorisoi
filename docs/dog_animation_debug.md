# Dog facial animation — local debug prototype

## Visually identified source PNGs

| Downloads source | Project asset | State |
|---|---|---|
| `ChatGPT Image Nov 28, 2026, 08_46_32 PM-1.png` | `assets/images/pets/dog_mouth_closed.png` | Closed mouth / open eyes |
| `ChatGPT Image Nov 28, 2026, 08_46_34 PM-2.png` | `assets/images/pets/dog_blink.png` | Closed eyes |
| `ChatGPT Image Nov 28, 2026, 08_46_36 PM-3.png` | `assets/images/pets/dog_mouth_half_open.png` | Half-open mouth |
| `ChatGPT Image Nov 28, 2026, 08_46_37 PM-4.png` | `assets/images/pets/dog_mouth_open.png` | Open mouth |

Copies preserve the original PNG bytes; Downloads files are unchanged.
The original `assets/images/story_list/pet_dog.png` remains the stable base.
Full-body frames are never switched during speech or blinking.

## Behavior

`DogSpeechPortrait` reuses the existing position + measured 40ms RMS envelope
synchronization. It supplies `DogFacePainter` to the existing portrait driver.
The original 130×150 coordinate space has fixed mouth and eye masks. Per-source
nose anchors, 0.126 scale and 0.4° rotation align the supplied facial crops.
Feathered edges blend the small crops, while ears/body/scarf remain untouched.
All four sources load together before facial patches are enabled.

Mouth states follow actual audio amplitude; pause, buffering, completion and
silence close the mouth. Eyes blink independently, and subtle breathing plus
reduced-motion behavior reuse the existing driver. Missing facial sources fall
back to the original artwork without interrupting audio playback.

The route is enabled only in debug `PetRadioPreviewScreen`. Cat, Rabbit and
Dolphin implementations are unchanged in this Dog-only step. All 24 WAVs,
voice settings, draft flags and production publication gates remain unchanged.

## Verification

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter analyze --no-pub
flutter test --no-pub test/dog_speech_portrait_test.dart \
  test/cat_speech_portrait_test.dart test/rabbit_speech_portrait_test.dart \
  test/pet_speech_portrait_test.dart test/local_story_audio_test.dart
python3 -B -m unittest discover -s tool/tests
```

Tests decode the actual new PNGs and check that painting is confined to the
face, while audio position selects facial states and stopped playback closes
its mouth. One original body image remains across every mouth state.

For the original running app at `http://localhost:8891/`, use the existing login
session, submit `とても嬉しいです。`, select a Dog story and test Play / Pause /
Play and seek. Keep the local audio server (8895) running. This remains local
unapproved-draft testing. A shared-widget browser check is distinct from a
user-confirmed authenticated main-app test.

## Results — 2026-11-28

- `flutter analyze --no-pub`: no issues.
- Full `flutter test --no-pub --concurrency=2`: 519 passed / 3 skipped.
- Python suite: 52 passed.
- Flutter visual render inspected closed / half / open / blink against the fixed
  original Dog body. Pixel tests restrict painting to mouth/eye masks.
- Headless Chrome shared Pet Radio: all four actual supplied facial assets loaded;
  real Dog WAV playback, pause, seek/resume and facial rendering verified.
- Original main server at 8891 serves all four byte-identical new assets; its
  existing Flutter process was updated. The authenticated main-app check remains
  user confirmation, distinct from the isolated shared-screen browser test.
- Cat/Rabbit widgets/assets, shared timing driver, all original pet PNGs and all
  24 existing WAV hashes were verified unchanged. Dolphin was not edited.
