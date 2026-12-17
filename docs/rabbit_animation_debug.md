# Rabbit facial animation — local debug prototype

## Supplied PNGs: visually identified, not inferred from names

| Downloads source | Copied project asset | Observed state |
|---|---|---|
| `rabbit_blink.png` | `assets/images/pets/rabbit_mouth_closed.png` | Eyes open; mouth closed |
| `ChatGPT Image Nov 28, 2026, 08_11_09 PM-4.png` | `assets/images/pets/rabbit_mouth_half_open.png` | Eyes open; small open mouth |
| `ChatGPT Image Nov 28, 2026, 08_11_08 PM-2.png` | `assets/images/pets/rabbit_mouth_open.png` | Eyes open; large open mouth |
| `rabbit_half_open.png` | `assets/images/pets/rabbit_blink.png` | Eyes closed |

All four copies are byte-for-byte identical to the Downloads originals.
`assets/images/story_list/pet_rabbit.png` remains unchanged as the base portrait.
The supplied full-body frames have different proportions/positions and are **not**
used as whole-character replacements.

## Implementation

- `RabbitSpeechPortrait` loads all four facial sources together, at half decode
  resolution, then reuses `PetSpeechPortrait`'s audio-position/envelope driver.
- Only fixed mouth/eye masks are painted over the original 92×160 portrait.
  Per-image nose anchors, a 0.126 scale and −5.15° rotation align the facial crops.
  Feathered crop edges blend into the original face. No source PNG is edited.
- Mouth and eyes are independent: a blink never switches the mouth/body.
- Existing measured 40ms WAV amplitude levels choose closed/half/open states.
  Silence, pause, buffering and completion close the mouth. Missing facial assets
  leave the original portrait usable; missing amplitude data keeps the mouth closed.
- Blink/breath timing and reduced-motion support come from the existing driver.
- `PetRadioPreviewScreen` selects this widget only in debug mode. Cat retains its
  unchanged separate widget. Dog/Dolphin painting is unchanged in this Rabbit step.
- No new story generation, audio synthesis, approval or publication occurs.

## Verification and original application

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter analyze --no-pub
flutter test --no-pub test/rabbit_speech_portrait_test.dart \
  test/cat_speech_portrait_test.dart test/pet_speech_portrait_test.dart \
  test/local_story_audio_test.dart
```

Pixel tests render the actual supplied PNGs and verify that no ear, body, scarf or
background region is repainted. Widget tests check amplitude states, one stable
original body, and closed-mouth pause/buffering/completion states.

The running original `lib/main.dart` application at `http://localhost:8891/` uses
`YORISOI_VOICE_PREVIEW=true`. Keep the existing local audio server (8895) running.
In the authenticated app, submit `明日のことが不安です。`, choose a Rabbit story,
then verify Play → Pause → Play, silent gaps, blinking and subtle breathing.
This is local unapproved-draft playback, never production publication.

Automated/isolated browser checks do not by themselves establish an authenticated
main-app end-to-end pass. Report the user's actual 8891 check separately.
