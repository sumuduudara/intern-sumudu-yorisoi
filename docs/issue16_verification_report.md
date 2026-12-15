# Issue #16 最終検証・変更ファイル記録

2026-12-14。原稿24話を利用者主人公のrevision 3へ改訂。すべてdraft / human_approved=false。
人による審査・production公開ではない。詳細仕様は[pet_animation_spec.md](pet_animation_spec.md)。

## 実施した検証

- 完全Flutter suite：**667 passed / 3 existing live-test skipped / 0 failed**。
- Flutter analyze：**No issues found**。
- Python：**95 passed**（offline/fake engine/local HTTP）。
- 実VOICEVOX 0.26.2：**24/24新規WAV**。Version Cを全queryで照合。130.283〜172.640秒、全件2〜3分目安内。
- 新envelope24件：40ms振幅、audio hash、frame数、durationを照合。
- 実audio/envelopeでのFlutter widget監査：**24 passed**。transportは注入fakeである。
- 四部屋のnative-rendered frame sequencesを確認。原画・体型・部屋は再デザインしない。
- 実Chrome media：24件のbytes hash、duration、play/pause/seek/ended/replayを確認（2 runs）。
  初回23/24、sad_cat_001はapp/audio変更なしのfocused retryで成功。最初の一時的失敗の原因は未確定。
- 元main.dartを8891で再起動し、HTTP配信中のindex/narration/audioが24件すべてrevision 3と同一content hash/titleであることを確認。
- Git/GitHub/stash操作、Firestore公開、billing/security変更、課金API呼出し、native simulator/buildは行っていない。

## 保存・来歴

旧r2 JSON、旧Prompt、旧examples、旧preview indexをhash照合して保持。
旧Version C r2 audio24件とenvelopeのhash整合を確認。元のartwork/背景/fonts/voice samplesはbyte不変。
新r3原稿はAI-assisted editorial rewriteで、旧Gemini/ChatGPT生成来歴を保持する。新しいGemini実行結果とはしない。
crypto 3.0.7は既存transitive packageをSHA-256用のdirect dependencyへ変更しただけで、offline解決し、versionは変更しない。

実ファイル（repo外、公開しない）：

- 現行：`~/Yorisoi_Local_Story_Audio/voicevox-user-centered-r3/`
- 旧r2：`~/Yorisoi_Local_Story_Audio/voicevox-local-v1/`
- 個別audit：現行rootの`revision3_validation.json`
- 今回の実行log/HTTP/Chrome report：`/private/tmp/yorisoi-issue16-20261214/`

## 今回変更した既存ファイル

- `assets/audio/test/story_preview.json` — r3のID/title/revision/content hash indexのみ。本文・audioはbundleしない。
- `docs/emotion_pet_story_spec.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/podcast_player_spec.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/story_audio_generation_runbook.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/story_audio_generation_spec.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/story_examples.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/story_generation_demo.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/story_generation_prompt.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/story_record_template.json` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/story_room_list_spec.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/testing_commands.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `docs/voicevox_story_audio_preview.md` — 現行仕様・例・手順をr3/Prompt v5へ整合し、日付付き過去結果を保持。
- `lib/development/local_story_audio.dart` — 実本文のSHA-256と未承認状態を検証し、古い音声を拒否。
- `lib/domain/stories/story_draft.dart` — 利用者主人公の二人称を確認し、動物一人称必須を廃止。
- `lib/domain/stories/story_preview.dart` — placeholder本文をやめ、検証した実spoken manuscriptを保持。
- `lib/domain/stories/story_preview_loader.dart` — local narrationとbundle indexを全24件のID/revision/hashで照合。
- `lib/presentation/screens/pet_radio_preview_screen.dart` — 事前収録表示、envelope注入、seek失敗時pause。
- `lib/presentation/screens/story_list_screen.dart` — local loadのerror/retry/連打保護、DRAFT表示、テスト注入。
- `lib/presentation/widgets/stories/cat_room_walker.dart` — reduced motion/hidden/TickerMode無効時の閉口。
- `lib/presentation/widgets/stories/story_list_view.dart` — 8感情のcopyを同じ承認済みレイアウトへ接続。
- `lib/services/story/story_generation_service.dart` — Prompt v5・利用者の選択を守る1回限定length retry。
- `test/local_story_audio_test.dart` — 新しい語り・hash制約に合わせて既存の厳密な回帰assertionを更新。
- `test/story_generation_service_test.dart` — 新しい語り・hash制約に合わせて既存の厳密な回帰assertionを更新。
- `tool/tests/test_audio_storage_plan.py` — revision 3で不正revisionが同値にならないようfixtureを更新、integrity拒否を検証。
- `tool/tests/test_tts_plan.py` — revision 3で不正revisionが同値にならないようfixtureを更新、integrity拒否を検証。
- `tool/tests/test_voicevox_story_audio.py` — revision 3で不正revisionが同値にならないようfixtureを更新、integrity拒否を検証。
- `tool/validate_tts_plan.py` — 現行r3入力/outputへ切替し、音声・sidecarの整合を検証。
- `tool/voicevox_story_audio.py` — 現行r3入力/outputへ切替し、音声・sidecarの整合を検証。
- `pubspec.yaml` — 既存cryptoをdirect dependencyに指定。
- `pubspec.lock` — 同じcrypto 3.0.7のdependency種別を記録。

## 今回新規作成したファイル

- `content/story_draft_candidates/history/story_preview_revision2.json` — 旧r2 indexの回復可能なコピー。
- `content/story_draft_candidates/yorisoi_24_story_draft_candidates_revision3_2026-12-14.json` — 全24話の完全spoken script、編集来歴、未承認metadata。
- `docs/history/story_examples_revision2.md` — 元の動物主人公examplesの履歴。
- `docs/history/story_generation_prompt_v4.md` — 元Prompt v4の完全履歴。
- `docs/issue16_verification_report.md` — この最終検証とファイル一覧。
- `docs/pet_animation_spec.md` — 日本語Issue #16仕様・24話の編集matrix・実検証結果・制約。
- `lib/domain/stories/narration_identity.dart` — Pythonと共通のUTF-8/LF canonical SHA-256。
- `lib/presentation/widgets/stories/story_emotion_message.dart` — 8感情の日本語/英語headingとsupport copy。
- `test/issue16_local_preview_screen_test.dart` — 実原稿24話、8感情、4部屋、hash拒否、状態・再試行の回帰テスト。
- `test/issue16_narration_test.dart` — 実原稿24話、8感情、4部屋、hash拒否、状態・再試行の回帰テスト。
- `test/issue16_pet_radio_experience_test.dart` — 実原稿24話、8感情、4部屋、hash拒否、状態・再試行の回帰テスト。
- `tool/prepare_local_narrations.py` — 実WAV/query/config/envelopeを検証しlocal narration catalogだけを準備。
- `tool/tests/test_user_centered_stories.py` — 原稿・来歴・非承認・plot variety・bundle tamperingのoffline tests。
- `tool/verify_local_story_audio.cjs` — 独立Chrome CDP targetで実mediaを監査。Auth情報は取得しない。

## 未確認・承認待ち

- 既存のauthenticated browser sessionからのAuth→Gemini→r3 story選択→実音声のE2Eは今回未実施。
- 人による全24話の全編試聴、発音・間・感情への適合と公開承認は未完了。
- native端末、cloud MP3、本番Storage/公開Firestore libraryの再生は未実施。
- 最初のisolated Chrome一時的失敗は再現せず、原因を確定・修正済みとは扱わない。

これらを自動test成功で置き換えず、全原稿・音声はlocal debug/unapprovedのまま維持する。
