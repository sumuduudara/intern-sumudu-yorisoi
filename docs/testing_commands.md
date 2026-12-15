# Yorisoi Testing Commands

## Issue #16 — Revision 3 User-Centered Radio (2026-12-14)

Current: 24 unapproved r3 stories; the user is the protagonist and the pet narrates.
The full spoken welcome/story/closing is 686–743 characters, with new Version C WAVs and envelopes.
Audio duration: **130.283–172.640 seconds**. All remain draft/unapproved; nothing was published.
Earlier dated sections below remain as history, including r2 audio and Prompt v4 results.

**Terminal A — current local audio/narration server (reuse if running):**

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/voicevox_story_audio.py serve --port 8895
```

Default root is now `~/Yorisoi_Local_Story_Audio/voicevox-user-centered-r3/`.
Old r2 audio remains untouched in `~/Yorisoi_Local_Story_Audio/voicevox-local-v1/`.
Do not point the r3 app at the old root: ID/revision/content-hash mismatches are rejected.

**Terminal B — original application (reuse if running):**

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run --no-pub -d web-server --target lib/main.dart \
  --web-hostname localhost --web-port 8891 \
  --dart-define=YORISOI_APP_CHECK_DEBUG=true \
  --dart-define=YORISOI_VOICE_PREVIEW=true \
  --dart-define=YORISOI_AI_DIAGNOSTICS=true
```

Open http://localhost:8891/ in the existing authenticated Chrome profile.
Home → Japanese feeling → Share → select a real r3 story → Pet Radio → Play.
Check the spoken welcome, user-centered story, closing, Pause, seek, replay, Back and Home.
The screen explicitly identifies prerecorded audio, not real live streaming.
Local narration server failures show error/retry, not a successful empty library.
The separate short-voice-sample button is labelled as a sample, never a full-story fallback.

**Verification without regeneration:**

```bash
python3 -B tool/prepare_local_narrations.py
flutter test --no-pub --concurrency=2 --reporter expanded
flutter analyze --no-pub
PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tool/tests -p 'test_*.py' -v
```

**Audit actual 24 local WAV/envelope files through the Flutter room widgets:**

```bash
flutter test --no-pub --concurrency=1 --reporter expanded \
  --dart-define=YORISOI_REAL_AUDIO_ROOT=/Users/sumuduudara/Yorisoi_Local_Story_Audio/voicevox-user-centered-r3 \
  test/issue16_pet_radio_experience_test.dart
```

This command reads real audio bytes/envelopes but injects a fake playback transport.
It is not evidence of real speaker output or authenticated Chrome E2E.

Latest: **667 Flutter passed / 3 existing skipped / 0 failed; analyze no issues; 95 Python passed**.
Real local generation and hash/configuration/envelope validation: **24/24**.
Chrome real-media checks covered all 24 across two runs: initial 23/24, then the first story passed
focused retry without app/audio changes. The initial transient cause was not established.
Four rendered room sequences were inspected using real data with an injected transport.
Fresh authenticated Auth → Gemini → r3 playback and full human listening remain unverified.
No runtime story generation, production publication, cloud MP3 generation or native-device verification is claimed.
See [Issue #16 specification](pet_animation_spec.md) for the complete editorial and verification record.


## Main App — Individual Story Audio (local debug)

Use the original application, **lib/main.dart**, at http://localhost:8891/.
The optional 8894 content-review app is not required.
If 8891/8895 are already running, use them rather than starting duplicate processes.

Terminal 1 — local-only, unapproved audio files (no Firebase upload):

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/voicevox_story_audio.py serve
```

Terminal 2 — original Firebase application:

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run --no-pub -d web-server --target lib/main.dart \
  --web-hostname localhost --web-port 8891 \
  --dart-define=YORISOI_APP_CHECK_DEBUG=true \
  --dart-define=YORISOI_VOICE_PREVIEW=true
```

Use the existing authenticated Chrome profile and registered App Check debug token.
Home → enter Japanese text → 気持ちを伝える → select 聴く → Pet Radio → 再生.
The selected story ID/revision resolves its own generated WAV; no shared-pet substitution.
Keep 8895 running for this local debug path. Production approval/publication is unchanged.

Verified 2026-11-28: user confirmed the real 8891 authenticated Home → Gemini →
Story List → Pet Radio → full-story playback flow. Fresh Flutter regression:
506 passed / 3 skipped; analyze: no issues. Fresh login was not repeated in that browser check.


Run these commands in macOS Terminal. They use the existing root Flutter app.
Stop a running Flutter app with `q` or `Control+C` before starting another run.

## 1. Open the project directory

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
```

If dependencies have not been downloaded, or `pubspec.yaml` has changed, run:

```sh
flutter pub get
```

Keep the existing local `lib/firebase_options.dart`. Do not replace it or paste
its configuration values into Terminal commands.

## 2. Run the Home Screen preview on Chrome

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run -d chrome --target lib/home_preview.dart --web-port 8879
```

This entrypoint opens Home without Firebase login. The microphone uses the real
speech-recognition service: allow microphone access and speak Japanese. Review
and edit the recognized text before submitting.

The analysis/loading screen is a UI preview. It stays visible until you press
「入力に戻る」; this preview does not call Gemini or recommend a Pet Room.

If port `8879` is already in use, stop the previous preview or use another port.

## 3. Open the iPhone Simulator

```sh
open -a Simulator
```

If no iPhone is running, select an installed iPhone in Simulator's
**File > Open Simulator** menu. Wait for it to boot before running Flutter.

## 4. List Flutter devices

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter devices
```

Find the booted iPhone Simulator and copy its device ID. Device IDs vary between
Macs; do not use the Chrome or macOS device ID for the next command.

## 5. Run Home / Voice Input on the iPhone Simulator

First run this block. At the prompt, paste the iPhone Simulator device ID from
`flutter devices`, then press Enter.

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
printf 'Paste the iPhone Simulator device ID, then press Enter: '
read -r YORISOI_IOS_DEVICE_ID
```

After entering the ID, run this command in the same Terminal tab:

```sh
flutter run -d "${YORISOI_IOS_DEVICE_ID:?An iPhone Simulator device ID is required}" --target lib/home_preview.dart
```

This uses the same Home preview as Chrome and does not require Firebase login.
Allow microphone and speech-recognition permissions when requested. Tap the
microphone to start/stop Japanese recognition, then check that the text appears
in the existing input field and remains editable after recognition finishes.
Existing typed text should be preserved.

Simulator behavior does not prove that voice input works on a physical iPhone
or Android device. Recognition availability depends on the OS/service and
environment; text input remains the fallback.

## 6. Run the Issue #9 live Firebase Gemini AI tests

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --dart-define=RUN_LIVE_EMOTION=true test/emotion_analysis_live_test.dart --reporter expanded
```

Run `flutter pub get` first if dependencies are not ready. The existing local
`lib/firebase_options.dart`, a working Firebase AI configuration, and internet
access are required. This command makes real AI requests and uses the project's
available API quota; it does not change Firebase settings or enable billing.

The three existing examples check:

| Input | Expected main emotion |
| --- | --- |
| 今日はひとりで寂しいです | 寂しい |
| 明日のことが心配です | 不安 |
| 今日はとても楽しいです | 嬉しい |

Only Firebase Core's native bootstrap is replaced by a test host. The AI SDK,
network request, model response, and JSON validation are real. This is a host
test using the existing Web Firebase options, not a Chrome UI or native iOS
end-to-end test. Home's preview button does not run this service.

## 7. Run all Flutter tests

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --reporter expanded
```

This runs the root app's `test/` suite. The three live AI tests are skipped unless
`RUN_LIVE_EMOTION=true` is explicitly supplied. The local Firebase options file
is still needed because the live test file imports it, even when those tests
are skipped.

## 8. Run Flutter analysis

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter analyze
```

Analysis checks Dart code statically. It does not confirm microphone recognition,
real Firebase responses, or visual appearance. Read the actual command output
before reporting a test or analysis result as successful.


## Issue #9 — Gemini Emotion Analysis

**Real Home → Gemini → Result demo (Chrome, developer-only):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run --no-pub -d chrome --web-port 8879 --target lib/home_live.dart
```

This opens the existing Home with the real Firebase/Gemini analyzer, bypassing
login only for this developer entrypoint. Type Japanese and press
「気持ちを伝える」. Unlike `lib/home_preview.dart`, this calls the real AI.
Stop the previous server/app using port 8879 before launching it.

| Sample input | Expected result |
| --- | --- |
| 今日はひとりで寂しいです | Main emotion: 寂しい |
| 明日のことが心配です | Main emotion: 不安 |
| 今日はとても楽しいです | Main emotion: 嬉しい |
| Empty or whitespace-only input | 「今の気持ちを入力してください。」; no AI request |

These are expected classifications, not guaranteed deterministic AI output.
`secondary_emotion` is optional: a distinct Japanese category or `null`.
The result screen displays secondary only when present. Room/Story List
navigation is not implemented in this flow; returning to Home preserves input.

**Real Gemini host tests (three existing Japanese inputs, no browser):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=1 --reporter expanded \
  --dart-define=RUN_LIVE_EMOTION=true \
  test/emotion_analysis_live_test.dart
```

Uses the exact three sentences above and asserts their main emotions. The real
AI SDK/network/model are used; only native Firebase Core bootstrap is replaced
for the host runner. This consumes API quota. It does not prove that a mixed
emotion input produces a non-null secondary. Without the define, live tests skip.

**Automated regression tests (fakes; no real Gemini calls):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=1 --reporter expanded \
  test/emotion_analysis_result_test.dart \
  test/emotion_analysis_service_test.dart \
  test/firebase_emotion_model_test.dart \
  test/home_emotion_analysis_test.dart
```

Checks eight categories, required `main_emotion`, nullable/missing secondary,
JSON rejection, prompt/schema configuration, loading, errors and typed-result
navigation. Expected: all listed tests pass; fake tests are not live AI evidence.

## Issue #10 — Gemini Story Generation

**Real Japanese story generation: Terminal demo, not a Chrome screen.**
The actual file is **`tool/story_generation_demo.dart`**. Run it with
**`flutter test`**, not `dart run` or `flutter run`. It uses Flutter test/Core
host support while keeping the Gemini request real.

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=1 --reporter expanded \
  --dart-define=RUN_LIVE_STORY=true \
  --dart-define=STORY_EMOTION=lonely \
  --dart-define=STORY_PET=cat \
  tool/story_generation_demo.dart
```

Sample input: **lonely × cat** (寂しい × 猫). The demo reads Prompt v3 from
`docs/story_generation_prompt.md`, inserts the selected emotion/pet, and prints
the generated Japanese title, story body and metadata in Terminal.

Expected metadata:

```text
status: draft
human_approved: false
audio_status: not_generated
character_count: actual story-body character count
length_target_met: true if the body is 600–900 characters; otherwise false
```

The count excludes metadata and whitespace. Output is nondeterministic: do not
promise an exact story or character count. If the first validated draft is
outside 600–900 characters, at most ONE extra real generation is attempted
(maximum two requests). If length still fails, or retry fails, the output remains
an unapproved draft with warnings. A passing runner test asserts draft status;
it does **not** by itself prove the length target or human approval.

Only these approved pairs are accepted:

| `STORY_EMOTION` | `STORY_PET` |
| --- | --- |
| `sad`, `lonely` | `cat` |
| `anxious`, `stressed` | `rabbit` |
| `angry`, `happy` | `dog` |
| `calm`, `other` | `dolphin` |

This command generates content during development only. It does not publish,
write to Firestore, generate MP3s or change billing. It uses the current API
quota; do not repeatedly run it during the meeting. Without
`RUN_LIVE_STORY=true`, the demo test is skipped.

**Automated story-generation tests (fakes; no real Gemini calls):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=1 --reporter expanded \
  test/story_generation_service_test.dart \
  test/firebase_story_model_test.dart
```

Checks approved pairs, Prompt v3 substitution, JSON/safety validation,
body-length counting, the single-retry limit, retry failures and always-draft
output. Expected: tests pass without creating an actual story via the API.

## Issue #11 — Firestore Story Data Management

**Real Firebase Auth + Firestore read-only demo (open manually in Chrome):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run --no-pub -d web-server --web-hostname localhost --web-port 8879 \
  --target lib/story_firestore_demo.dart
```

Open **http://localhost:8879** in the same browser profile/origin used for login.
Stop the previous app/server on port 8879 first. The `web-server` device lets you
use your existing Chrome profile instead of a new temporary browser profile.
Click 「認証と実Firestore接続を確認」. Only if the demo says you are not signed
in, use 「既存のログイン画面を開く」, log in with your existing account, and
reload the same URL after Home appears. Never paste credentials into commands.

Current sample: `storyLibraries/current` in `yorisoi-emotion-test`, default
database, with `publicationStatus: draft`, `language: ja-JP`,
`schemaVersion: yorisoi-story-data-v1`.

Expected successful result (also available as a safe `STORY_FIRESTORE_CHECK`
diagnostic in the console/debug output):

```text
authServerVerified: true
librarySource: server
libraryPath: storyLibraries/current
publicationStatus: draft
language: ja-JP
schemaVersion: yorisoi-story-data-v1
storyQueries: 0
storyCount: 0
outcome: draft_expected_empty
```

This real Chrome outcome was confirmed by the user on 2026-11-03. A draft
library correctly returns zero stories without querying `stories`; it is not a
connection failure. Published story retrieval, production composite-query/index
use and real MP3 playback remain unverified. **Do not change the library to
approved just to demonstrate this test.** Missing/invalid metadata now reports
specific safe diagnostics instead of confusing it with an Auth failure.

**Local JSON fixture demo (no Firebase, no real MP3):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
dart run tool/story_data_demo.dart happy
```

Sample: `happy` (嬉しい). Expected ordered IDs:
`happy_dog_002`, `happy_dog_001`, `happy_dog_003`. Shows matching eligible dogs
and excludes unrelated, inactive, draft, invalid and audio-unready records.
Approval/audio availability are explicitly simulated fixture values, not
production approval or real playback.

**Empty-result fixture example:**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
dart run tool/story_data_demo.dart anxious
```

Sample: `anxious` (不安). Expected: 0 candidates and
「この気持ちの物語は準備中です。」. No unrelated emotion is substituted.

**Automated data/repository/demo tests (no live Firebase reads):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=1 --reporter expanded \
  test/story_data_test.dart \
  test/firestore_story_repository_test.dart \
  test/story_firestore_demo_test.dart
```

Checks model/JSON/Timestamp conversion, main-emotion filtering, up-to-three
ordering, approval/audio/draft gates, invalid metadata, error handling,
network-only fallback and demo Auth/busy-state recovery. Expected: tests pass.
These tests use fakes/test fixtures and do not prove production reads.

**Optional local Security Rules tests (Firestore emulator only, no mobile simulator):**
First-time test-tool dependencies live outside the repository:

```sh
npm install --prefix /tmp/yorisoi-firestore-rules-check --no-audit --no-fund \
  @firebase/rules-unit-testing@6.0.0 firebase@13.1.0
```

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
env JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
  JAVA_TOOL_OPTIONS='-Xmx256m -XX:ActiveProcessorCount=2' \
  NODE_PATH=/tmp/yorisoi-firestore-rules-check/node_modules \
  FIREBASE_EMULATORS_PATH=/tmp/yorisoi-firestore-rules-check/emulators \
  firebase emulators:exec --project demo-yorisoi-rules \
  --config firebase.story-rules-test.json --only firestore \
  'node --test tool/firestore_rules_test.cjs'
```

Uses this Mac's existing Android Studio JDK and Firebase CLI. The first run may
download the official emulator JAR. Test-only records are written solely to the
local `demo-yorisoi-rules` emulator, never the real Firebase project. Checks
allowed authenticated queries and denied unauthenticated/draft/client-write
cases. Expected for the current script: 26 tests pass; emulator shuts down.
This does not deploy rules/indexes or verify production indexes.

**Command verification note (2026-11-05):** file paths, entrypoints, define names,
fixture expectations and installed command prerequisites were checked against
the current repository. No live Gemini calls, browser runs, Firebase changes,
package installation or new test executions were performed for this documentation
update. Read the actual output before claiming a new test passed.

## Issue #12 — Story List UI / Selection / Navigation

**Current workflow and existing entrypoints:**

Use the original `lib/main.dart` app at **http://localhost:8891/** for
Login → Home → real Gemini → Story List → Pet Radio. The complete local-audio
startup command, including debug flags, is in Issue #13 below. Reuse an already
running 8891/8895 session; do not start duplicate servers.

There is no `lib/story_list_preview.dart` entrypoint. The existing optional
`lib/story_audio_preview.dart` is a local content-review tool, not the main app.
Earlier dated results/descriptions above are preserved as historical records;
these Issue #12/#13 sections describe the current Story List/playback workflow.

**Story List UI and story selection/navigation tests (fakes; no live AI):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=2 --reporter expanded \
  test/story_list_controller_test.dart \
  test/story_list_screen_test.dart \
  test/story_list_figma_test.dart \
  test/home_emotion_analysis_test.dart
```

Checks all emotion/pet variants, up-to-three filtering/order, draft exclusion,
loading/empty/error/retry states, Japanese wrapping/text scaling, selected
`storyId`/`revision` handoff, back navigation and duplicate-selection protection.
These automated fixtures do not prove live Firestore publication or playback.

**Optional local Story List review without login/Gemini:**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run --no-pub -d web-server --target lib/story_audio_preview.dart \
  --web-hostname localhost --web-port 8894 \
  --dart-define=YORISOI_VOICE_PREVIEW=true
```

Open **http://localhost:8894/**. Choose an emotion in the selector to inspect its
three local draft cards. This uses `assets/audio/test/story_preview.json` title,
ID and revision metadata, not published Firestore stories. Selecting 「聴く」
opens the same Pet Radio widget; start server 8895 below for real audio.
This optional entrypoint is not required for the original 8891 app.

**Production-gate / Empty State check, without local draft preview:**

Only choose this mode when intentionally checking the real Firestore path.
Stop your existing 8891 Flutter run with `q` or `Control+C` before changing flags;
do not replace a working meeting demo unnecessarily.

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run --no-pub -d web-server --target lib/main.dart \
  --web-hostname localhost --web-port 8891 \
  --dart-define=YORISOI_APP_CHECK_DEBUG=true \
  --dart-define=YORISOI_AI_DIAGNOSTICS=true
```

This deliberately omits `YORISOI_VOICE_PREVIEW`. With the current draft library,
the expected Story List is the official Empty State, not 24 published cards.
Do not approve/publish stories or alter security rules to make cards appear.
Network/permission errors must be distinguished from a successful empty result.

**Manual verification — original app:**

1. Use the Issue #13 local-debug startup command and your existing authenticated
   Chrome profile. Enter one sentence below, then press 「気持ちを伝える」.
2. Confirm the real loading screen, actual detected primary emotion, and matching
   pet Story List. Local debug mode should offer three matching draft cards.
   Without the preview flag, unpublished stories must remain excluded.
3. Inspect titles, wrapping, spacing and original artwork. Description/duration
   may be pending in draft cards; Pet Radio gets measured duration from its
   local audio manifest rather than inventing one for the card.
4. Select a card's 「聴く」 / Listen action. Confirm its title on Pet Radio.
   The actual `storyId` and revision are retained; compare the selected title/ID
   against the local manifest if needed. Automated navigation tests check both.
5. Use Back: Pet Radio → Story List → Home. Check that your input remains
   available. Repeated fast selections must not stack duplicate player routes.
6. Inspect the Empty State in production mode above. Exercise loading, error,
   retry and duplicate-selection cases with the automated tests; they do not
   require changing Firebase settings or disrupting the local audio server.

**Copyable Japanese emotion inputs:**

These are target categories/pets, not guaranteed deterministic Gemini responses.
Always inspect the actual analysis result. In particular, ambiguous 「その他」
input can be classified differently. Use the optional emotion selector at 8894
when testing an exact UI variant independently of AI classification.

**Cat / 悲しい**

```text
今日はとても悲しいです。
```

**Cat / 寂しい**

```text
一人で寂しいです。
```

**Rabbit / 不安**

```text
明日のことが不安です。
```

**Rabbit / ストレス**

```text
最近ストレスがたまっています。
```

**Dog / 怒り**

```text
今、とても怒っています。
```

**Dog / 嬉しい**

```text
今日はとても嬉しいです。
```

**Dolphin / 安心**

```text
今は安心しています。
```

**Dolphin / その他**

```text
自分の気持ちがよく分かりません。
```

## Issue #13 — Story Audio / Pet Radio / Animation

**Existing local workflow:**

There are already **24 individual Version C VOICEVOX WAVs**: three per emotion,
six per pet. Version C was selected by the user on 2026-12-01; this approves the
audition settings, not publication of the story scripts or full audio library.
Playback does not require the VOICEVOX engine or regeneration. It needs the local
file server (8895) and original Flutter app (8891). Use separate Terminal tabs.
Keep existing stories, samples, audio, browser sessions and backups intact.

The local VOICEVOX workflow outputs **WAV**, not MP3. The separate Google Cloud
TTS/MP3 implementation has offline tests; those tests are not proof of real paid
Google TTS generation. Do not enable billing or run paid synthesis for this demo.

**Scope and completion status:**

- **Completed specification:** Google Cloud Text-to-Speech remains the primary
  candidate, with Japanese `ja-JP`, MP3 output, per-pet voice/rate/pitch,
  deterministic ID/revision filenames and pre-generation outside app runtime.
  Ollama is not used for audio. See [the TTS specification](story_audio_generation_spec.md).
- **Implemented and locally verified alternative:** VOICEVOX produces draft WAVs
  for debug-only Pet Radio playback and amplitude-driven animation. These WAVs
  are not evidence of Google Cloud TTS or production MP3 delivery.
- **Not verified:** real Google Cloud Japanese MP3 generation, full human approval,
  production distribution and native-device playback. The guarded Cloud CLI has
  offline/mock tests; live use needs separate authorization, billing/API/IAM/ADC
  prerequisites and an MP3 decoder. The latest review found `gcloud` and `ffmpeg`
  absent from PATH. Do not enable billing or run it as part of this demo.

**1. Start VOICEVOX only when preparing missing audio:**

```sh
open -a "/Applications/VOICEVOX.app"
```

Wait for its engine to start. Read-only readiness check at the endpoint used by
`tool/voicevox_story_audio.py`:

```sh
curl --fail --silent --show-error --max-time 5 http://127.0.0.1:50021/version
```

Expected: the installed engine version. If the engine already responds, do not
start another copy. If it does not respond, finish starting VOICEVOX before
running generation; changing Firebase/App Check cannot fix a local engine error.

Approved Version C profiles in `docs/voicevox_story_profiles.json`
(`profile_version=yorisoi-voicevox-local-v2-c`):

| Pet | Voice | Style ID | speedScale |
| --- | --- | --- | --- |
| Cat | ずんだもん | 3 | 0.82 |
| Rabbit | 雨晴はう | 10 | 0.80 |
| Dog | †聖騎士 紅桜† | 51 | 0.74 |
| Dolphin | 白上虎太郎 | 12 | 0.81 |

Shared effective controls: `pitchScale=0`, `intonationScale=0.95`,
`volumeScale=1`, `pauseLengthScale=1.3`, `prePhonemeLength=0.14` seconds,
`postPhonemeLength=0.22` seconds, 24000 Hz, mono, PCM16 WAV. The per-pet speed
overrides the shared fallback speed. Voice identities and Japanese story text
are unchanged; do not substitute the separate Google TTS profile settings.

**Measured Version C durations and review warnings:**

The active 24-story manifest measures **112.128–183.061 seconds** (rounded to
three decimals). The 120–180-second target is a review guideline, not proof of
approval. Exactly two stories fall outside it:

| Story ID | Pet / emotion | Actual seconds | Review warning |
| --- | --- | --- | --- |
| `anxious_rabbit_003` | Rabbit / 不安 | 183.061 | About 3.061 seconds over the guideline |
| `angry_dog_002` | Dog / 怒り | 112.128 | 7.872 seconds below the guideline |

Both remain unapproved drafts pending human review; no duration exception has
been automatically approved. Preserve the audio unchanged: do not trim, pad,
rewrite the scripts or alter the approved speed merely to fit the guideline.
The other 22 stories are within 120–180 seconds.

The previous 24 WAVs and envelopes remain in their original configuration-hash
directories. A separately verified recoverable backup is at
`/Users/sumuduudara/Yorisoi_Local_Story_Audio/voice-comparison-2026-12-01_192307/backup/voicevox-local-v1/`.
The Version C preparation folder also retains `previous_active_manifest.json`.
The active root contains 48 WAVs and 48 envelopes, but its manifest selects only
the 24 Version C pairs. Do not delete or regenerate either version for playback.

Preserve these settings and the displayed VOICEVOX credits. Existing local-use
permission checks are documented in `docs/voicevox_story_audio_preview.md`;
production redistribution still requires rights and human quality review.

**2. Inspect the plan / optionally generate missing local draft audio:**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/voicevox_story_audio.py plan
```

Expected: 24-story plan and configured pet profiles. This plan command makes no
synthesis requests and does not change story approval.

Only run generation when needed; the current 24 audio files already exist:

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/voicevox_story_audio.py generate
```

This uses the local engine, not a cloud TTS API. Identical story/revision/settings
and engine version reuse verified files; changed configuration creates a new
hash directory. An interrupted dispatch journal blocks automatic resubmission.
Do not delete journals or change settings to force regeneration. `Control+C`
stops generation; preserve its existing outputs.

Default external output directory:
`/Users/sumuduudara/Yorisoi_Local_Story_Audio/voicevox-local-v1/`.
The directory name is retained for compatibility; the active manifest selects
the Version C `yorisoi-voicevox-local-v2-c` configuration-hash directories.
Files use `{storyId}/rNNN/{configurationSha256}/{storyId}_rNNN.wav`.
Stories/audio remain draft, `humanApproved=false`, `audioApproved=false`.

For new/missing animation amplitude sidecars only:

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/build_pet_speech_envelopes.py
```

Reads existing WAVs and measures 40ms amplitude windows for all four pets.
It does not synthesize or edit audio. Existing matching sidecars are reused;
differing sidecars are rejected rather than silently overwritten. Current
playback already has these sidecars, so this is not a routine launch step.

**3. Terminal A — start the local audio server (8895):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/voicevox_story_audio.py serve --port 8895
```

Keep it running. Reuse an existing server rather than starting a duplicate.
Manifest URL: **http://127.0.0.1:8895/manifest.json**.
This loopback-only server provides registered WAVs/amplitude sidecars with
Range/HEAD support; it does not upload to Firestore or Firebase Storage.

**4. Terminal B — start the original Flutter app (8891):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run --no-pub -d web-server --target lib/main.dart \
  --web-hostname localhost --web-port 8891 \
  --dart-define=YORISOI_APP_CHECK_DEBUG=true \
  --dart-define=YORISOI_VOICE_PREVIEW=true \
  --dart-define=YORISOI_AI_DIAGNOSTICS=true
```

Open **http://localhost:8891/** in your existing Chrome profile. Reuse the running
app if it already has these flags. `YORISOI_VOICE_PREVIEW` enables local draft
cards/audio in debug mode; it is not a production publication flag.
`YORISOI_APP_CHECK_DEBUG` uses the existing registered debug-token setup.
`YORISOI_AI_DIAGNOSTICS` is optional safe error diagnostics, included for testing.
Do not print/share tokens or clear browser storage unnecessarily.

This is the original `lib/main.dart` flow, not the optional 8894 review tool.
Use the eight copyable inputs in Issue #12 above. Do not launch mobile simulators
or run audio generation alongside tests unnecessarily on the 8GB Mac.

**5. Pet Radio playback and animation — manual checks:**

1. Login/restore your existing session → Home → Japanese text or voice input →
   「気持ちを伝える」 → real Gemini → matching Story List.
2. Select an individual card's 「聴く」 / Listen, then 「再生」 on Pet Radio.
   The separate 「音声サンプルを聴く（テスト）」 button auditions a shared pet
   sample; it does not demonstrate full individual-story playback.
3. Check selected title, VOICEVOX credit, unapproved/local label and measured
   duration. Each story must resolve its own ID/revision WAV, never another
   story or the shared sample. Listen to different cards to verify the handoff.
4. Play → Pause → Play, seek forward/back, then play the final seconds to natural
   completion. Confirm paused/completed mouths close and Play restarts from zero
   after completion. Recognize silence as silence, not random mouth activity.
5. Check Cat/Rabbit/Dog mouth states, independent blinking and breathing. For
   Dolphin, verify the approved fixed base, both visible eyes, smooth mouth
   transitions, independent eyelids, gentle breathing/floating and no head,
   cheek, scarf, fin or tail jumps between mouth states.
6. Dolphin uses amplitude smoothing, hysteresis, a 90ms minimum state hold and a
   65ms sustained-silence gate; pause/buffering/completion reset immediately.
   These are amplitude animations, not phoneme-accurate Japanese lip shapes.
7. Back to Story List/Home: the original Dolphin artwork must remain there.
   The new two-eye Dolphin is restricted to debug Pet Radio. Draft stories/audio
   must never become production-approved through these tests.
8. While audio is playing, press the small pink outlined **Home / ホーム** icon
   at the top right. Playback must pause and the player must finish disposal
   before navigation; animation tickers are disabled during cleanup. Return
   directly to the existing Home screen, retaining its input and login session.
   Confirm no audio continues in the background and Radio/Story List are removed
   from the return stack. The existing Back icon still returns to Story List.
9. Home navigation disables duplicate Home/Back/play/seek actions during teardown.
   If player disposal fails, stay on Radio with Japanese retry feedback; do not
   navigate away with potentially running audio. A late load or replay callback
   must not restart audio after leaving.

**Home navigation verification boundary:** implemented in
`PetRadioPreviewScreen._goHome()` and tested for all four pets, retained Home
input, saved-session routing, pending disposal, failures and late async work.
It uses `popUntil(route.isFirst)`: the original app retains Home at the root
after login or session restoration. In the optional 8894 review tool, the root
is its preview selector instead; that is not the original Home flow.
On 2026-12-04, updated Home-button code delivery from 8891 was confirmed by HTTP,
but the user chose to perform the signed-in visual/audio-stop check manually.
No completion result has been supplied; do not label that live UI check PASS.

**6. Focused Flutter playback/animation regressions (fake audio backend):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=2 --reporter expanded \
  test/local_story_audio_test.dart \
  test/cat_speech_portrait_test.dart \
  test/pet_speech_portrait_test.dart \
  test/rabbit_speech_portrait_test.dart \
  test/dog_speech_portrait_test.dart \
  test/dolphin_speech_portrait_test.dart \
  test/dolphin_mouth_motion_test.dart \
  test/dolphin_pet_radio_test.dart \
  test/pet_radio_home_navigation_test.dart \
  test/session_startup_test.dart
```

Checks ID/revision audio mapping, transport, missing/late data, stopped-state
mouth closure, seek/replay, fixed-artwork pixels, independent blink, reduced
motion, Home/Back navigation, audio teardown and parity with the approved Dolphin
smoothing controller. These tests
are not evidence of a real speaker output or live Firebase login.

**Home/voice-input regression checks (no real microphone test):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=2 --reporter expanded \
  test/home_voice_input_test.dart \
  test/voice_input_controller_test.dart \
  test/speech_to_text_service_test.dart
```

**Full Flutter suite and analysis:**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=2 --reporter expanded
```

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter analyze --no-pub
```

Do not add live-AI opt-in defines to routine regression tests. Read skipped-test
output; a skipped live test does not verify a Firebase API call.

**Python tests — local engine/MP3 mocks, validation, resume and envelope checks:**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B -m unittest discover -s tool/tests -p 'test_*.py' -v
```

Optional focused local VOICEVOX/server checks:

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B -m unittest discover -s tool/tests -p 'test_voicevox_story_audio.py' -v
```

These tests use temporary fixtures/fake providers. They do not generate real
paid Google TTS audio, approve stories, or upload content.

**Approved Dolphin artwork integrity (offline; no image/audio generation):**

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
node tool/build_dolphin_radio_layers.cjs --check
```

Checks the approved source images, rendering recipe and six exported layers.
Use `docs/dolphin_animation_debug.md` for artwork provenance/reproduction details.

**Latest verified results — final read-only review, 2026-12-07:**

- `flutter analyze --no-pub`: **No issues found**.
- `flutter test --no-pub --concurrency=2 --reporter expanded`:
  **541 passed / 3 skipped**, including the 11 Home-navigation tests.
- `python3 -B -m unittest discover -s tool/tests -p 'test_*.py' -v`:
  **53 passed**. Cloud provider responses and authorization tests use fakes;
  this is not a live Google TTS result.
- Read-only audit of active Version C: **24/24 WAVs**, exact approved settings,
  unchanged source-script revision/hash, **24/24 envelopes** recomputed from the
  existing audio and compared in memory. No files were regenerated or rewritten.
- Previous 24 audio/envelope pairs matched their preserved backup. All records
  stayed `draft`, `humanApproved=false`, `audioApproved=false`.
- The review's **507 protected file hashes** matched before/after, including
  source/audio and the inspected Git index/stash metadata.
- These tests ran in the same-day final review before this documentation-only
  submission preparation. They were not rerun or relabelled as new browser tests.

**Earlier Version C browser evidence — 2026-12-01:**

- Real Chrome media checks from the main app origin (8891): 24/24 WAV duration,
  play/pause/seek, ended after seeking near the end, replay and envelope mapping.
  This was isolated decoder/transport verification, not signed-in Story List
  navigation, human full-story listening or production playback approval.
- An additional local Flutter audit used all 24 new measured envelopes with the
  unchanged pet widgets: 24 passed. Position/state streams were test-controlled;
  that audit is separate from the standard full suite above.

**Historical verified results — previous execution, 2026-11-29:**

- `flutter analyze --no-pub`: **No issues found**.
- Full Flutter suite: **530 passed / 3 skipped**.
- Python suite: **52 passed**.
- Approved Dolphin artwork integrity: **PASS**.
- **149 protected files** remained byte-identical, including Cat/Rabbit/Dog,
  original UI images, Home/Story List and existing local audio/metadata.
- All **24 distinct WAV SHA-256 hashes** matched; approval flags stayed false.
- Original 8891 served the exact approved Dolphin layers and new compiled code.
- Earlier real Chrome verification covered 24/24 WAV duration/play/pause/seek/
  restart and the user's original authenticated Home → Gemini → Story List →
  Pet Radio → full-story playback flow (2026-11-28).
- Cat/Rabbit animation checks were user-confirmed. Final authenticated-browser
  visual acceptance of the latest fixed-base Dolphin integration was left to
  the user; the prior standalone visual approval is not that integration check.

**Current limitations:**

- Local VOICEVOX audio is WAV, not production MP3. Real Google Cloud TTS/MP3
  generation is not established by offline tests and requires separate approval
  and configuration; no paid generation is needed for this local demo.
- Stories/audio remain unapproved local drafts. Production published-story
  retrieval/playback is not established by this debug path. No Firestore upload,
  publication-gate bypass or Firebase Storage/billing activation occurs.
- Current Version C durations are 112.128–183.061 seconds. The two guideline
  exceptions are listed above and await human review. The prior version's
  94.83–141.17-second range is historical, not the active manifest's duration.
- Full human listening, pronunciation, chunk-boundary, safety and rights review
  is still required before release.
- Lip-sync is amplitude-based and debug-only. Native Android/iOS playback or
  animation is not verified by the Chrome/unit checks. Android Japanese speech
  recognition remains unresolved (`error_speech_timeout` / `error_no_match`).
- The real Gemini main-app path needs its existing Firebase/App Check setup,
  internet and available quota; eight sample classifications are not guaranteed.

**Command verification for the earlier documentation update:** entrypoints, CLI options,
installed VOICEVOX app path, test file paths and debug-flag names were checked
against the current repository. CLI help and the read-only Dolphin layer integrity
check ran. No Flutter/Python test suites, VOICEVOX startup, synthesis, Firebase
changes or new browser verification were run for this documentation-only update.

**Final submission preparation — 2026-12-07:** Version C settings and duration
warnings were checked against the current JSON profiles and active manifest;
Home navigation and test paths were checked against the source. The latest test
results above are from the completed same-day read-only review. This preparation
does not regenerate audio, run paid APIs, change approval/billing, or claim a new
authenticated browser check. The Japanese PR #35 update text is prepared in
`docs/issue13_pr_description_ja.md`; posting it requires a separate user action.


## Emotion Test Inputs — Copy & Paste

**Cat / 悲しい**

```text
今日はとても悲しいです。
```

**Cat / 寂しい**

```text
一人で寂しいです。
```

**Rabbit / 不安**

```text
明日のことが不安です。
```

**Rabbit / ストレス**

```text
最近ストレスがたまっています。
```

**Dog / 怒り**

```text
今、とても怒っています。
```

**Dog / 嬉しい**

```text
今日はとても嬉しいです。
```

**Dolphin / 安心**

```text
今は安心しています。
```

**Dolphin / その他**

```text
自分の気持ちがよく分かりません。
```
