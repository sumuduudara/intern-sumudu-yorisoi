# Issue #13 — VOICEVOX個別ストーリー音声のローカル試聴

> **2026-12-14 Issue #16更新:** 現行原稿は利用者が主人公のrevision 3（24話、686〜743文字）。
> 共通Promptはv5、旧v4とrevision 2の実行結果は履歴として保持する。
> spoken welcome〜closingを一つの本文・content hash・音声へ結合する。
> 現行local outputは`~/Yorisoi_Local_Story_Audio/voicevox-user-centered-r3/`。
> 旧`voicevox-local-v1/`は回復可能なr2履歴であり、r3へ流用しない。
> 詳細・今回の実検証結果は[Issue #16](pet_animation_spec.md)を参照。以下の日付付き過去結果は新たな実行結果ではない。


2026-11-28。原稿24件の本文・revision・承認flag・Firestoreを変更しない。
Google Cloud TTS仕様は維持し、この経路はVOICEVOXを用いる**ローカルdebug制作・試聴**である。
生成物はWAVであり、MP3変換・production公開を実施したという意味ではない。

## 2026-12-01 承認済み Version C の試聴設定

利用者が4petそれぞれのA/B/C試聴を行い、全petの**Version C**を選択した。
これは読み方・設定の選択であり、原稿や全24音声の公開承認ではない。

| pet | voice / style ID（変更なし） | speedScale |
| --- | --- | --- |
| cat | ずんだもん / 3 | **0.82** |
| rabbit | 雨晴はう / 10 | **0.80** |
| dog | †聖騎士 紅桜† / 51 | **0.74** |
| dolphin | 白上虎太郎 / 12 | **0.81** |

共通：pitchScale=0、intonationScale=**0.95**、volumeScale=1、
pauseLengthScale=**1.3**、prePhonemeLength=**0.14秒**、postPhonemeLength=**0.22秒**、
24000Hz / mono / PCM16 WAV。`profile_version=yorisoi-voicevox-local-v2-c`。
共通JSONのspeedScaleは既存の仕組みどおり各petの値で上書きする。
元の日本語本文、音声style、読み・accent、80文字単位の文境界分割は変更しない。

試聴時の全controlsとvoice identityを以下の保存済みmanifestと照合する：
`~/Yorisoi_Local_Story_Audio/voice-comparison-2026-12-01_192307/manifest.json`。
旧24音声・envelope・query・manifestの検証済みbackupは同folderの
`backup/voicevox-local-v1/`、旧4pet sampleは`backup/pet-samples/`。

再生成は別staging folderで行い、全24件の音声・設定・hash・原稿と対応する40ms envelopeを
検証してからdebug serverのactive manifestを一括切り替えする。
旧configuration hashの音声/envelopeは上書き・削除しない。
再生中の旧音声を勝手に差し替えないため、更新後はStory Listへ戻り、storyを選び直す。
元のHome/Story List/Pet Radio、4petのanimation design、production公開条件は変更しない。
`draft / humanApproved=false / audioApproved=false`を維持する。

### Version C 再生成・検証結果（2026-12-01）

- 実VOICEVOX 0.26.2で**24/24 WAV**生成、blocked=0。
- staging：`~/Yorisoi_Local_Story_Audio/voicevox-version-c-2026-12-01_194244/`。
  `version_c_validation.json`に各story ID・実測duration・音声hashを記録。
- 全chunkのcontrolsを承認済みC試聴manifestと照合し、元の読み・accent・本文hashが不変。
- 新WAVから40ms amplitude envelopeを**24件**再計測。
  音声hash、duration、frame数、無音を照合し、旧envelopeを流用していない。
- 既存`voicevox-local-v1/`へ新configuration folderを追加し、全件検証後にmanifestをatomic切替。
  旧WAV/envelope各24件も残り、同rootには現在それぞれ48件ある。
  stagingの`previous_active_manifest.json`に切替前manifestも保存。
  旧libraryの全99ファイルと、別backupの一致を検証済み。
- 実測duration：**112.128〜183.061秒**。
  `angry_dog_002`=112.128秒、`anxious_rabbit_003`=183.061秒は120〜180秒目安の範囲外。
  承認済み設定・原稿を守り、時間合わせの加筆・切取り・再調整はしていない。
- `flutter analyze --no-pub`：No issues found。
- `flutter test --no-pub --concurrency=2 --reporter expanded`：**530 passed / 3 skipped**。
- Python全suite：**53 passed**。
- 別途、実際の新envelope24件で変更していない4pet widgetsを動かすlocal Flutter監査：
  **24 passed**。speech時の口の動き、pause/buffering/completion時の閉口、先頭への戻りを確認。
  native audio出力ではなく、実測envelopeとposition/state streamによるwidget検証である。
- `localhost:8891`のmain app originから、isolated Chromeの実media decoderで**24/24**の
  duration/play/pause/seek、末尾へseek後のended、先頭replay、対応envelope hashを確認。
  人が24話を全編聴いた、またはsigned-in app UIを24件操作したという意味ではない。
- signed-inの既存Chrome tabのUI自動検証は、Chromeの
  `Executing JavaScript through AppleScript is turned off`でblock。
  `View → Developer → Allow JavaScript from Apple Events`を利用者が有効にしてからの
  最終UI確認は未完了。設定の自動変更・session copy・credential取得はしていない。
- app/UI/4pet animation/artwork/原稿/Firebase/公開条件は変更なし。
  Git操作、commit、push、stash操作は行っていない。

## 初回生成時のvoiceと設定（2026-11-28・履歴）

| pet | voice | style ID | speedScale |
| --- | --- | --- | --- |
| cat | ずんだもん・ノーマル | 3 | 1.0 |
| rabbit | 雨晴はう・ノーマル | 10 | 1.0 |
| dog | †聖騎士 紅桜†・ノーマル | 51 | **0.85** |
| dolphin | 白上虎太郎・ふつう | 12 | 1.0 |

Dogのspeedは利用者の試聴確認値。その他は既存保存済みVOICEVOX projectの値を継承する。
共通：pitchScale=0、intonationScale=1、volumeScale=1、pauseLengthScale=1、
pre/postPhonemeLength=0.1秒、24000Hz、mono、16-bit PCM WAV。
VOICEVOX GUI設定や元の4sample WAV、`.vvproj`は書き換えない。
設定は[voicevox_story_profiles.json](voicevox_story_profiles.json)。

## 利用条件の確認

以下の一次資料を2026-11-28に確認。creditを各Pet Radio画面に表示する。
公式キャラクターの画像・商品・公式提携を使用/主張するものではなく、既存Yorisoi artworkを維持する。

- [VOICEVOX本体](https://voicevox.hiroshiba.jp/term/)：VOICEVOXのcreditと各音源の条件を守る。
- [ずんだもん](https://zunko.jp/con_ongen_kiyaku.html)：credit必須、禁止用途を遵守する。
- [雨晴はう](https://amehau.com/rules/amehare-hau-rule)：VOICEVOXのcredit、音声の禁止用途等を遵守する。
- [白上虎太郎](https://virvoxproject.wixsite.com/official/voicevox%E3%81%AE%E5%88%A9%E7%94%A8%E8%A6%8F%E7%B4%84)：音源creditと利用条件。青山龍星の別条件をこのvoiceへ誤適用しない。
- [†聖騎士 紅桜† owner license](https://commons.nicovideo.jp/works/nc296132)：
  通常のweb readerでは取得できなかったが、ChromeでHTTP200・owner名・全文を確認。
  表示された改定日は2026-10-25。credit、第三者の権利、公式との誤認禁止等を遵守する。
  original/既存characterへのvoice利用も許容されている。

確認前にDog6件をblockしていた。owner条件を実際に読んだ後にだけlocal generationを許可した。
これは原稿・音声のhuman approvalやproduction配布の承認ではない。将来公開時は改めて
権利・品質・releaseの確認を行う。生成音声を新しい音響モデル学習へ使用しない。

## 生成と保存

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/voicevox_story_audio.py plan
# VOICEVOXアプリ/engineを起動済みの場合だけ：
python3 -B tool/voicevox_story_audio.py generate
```

デフォルト保存先：
`/Users/sumuduudara/Yorisoi_Local_Story_Audio/voicevox-local-v1/`

配置：`{storyId}/rNNN/{configurationSha256}/{storyId}_rNNN.wav`。
原稿ID/revision、本文SHA-256、voice/settings、engine版、chunking版からconfiguration hashを作る。
同じ条件の既存音声は実WAV/hashを検証して再利用する。上書き・同一話の無条件再生成をしない。
原稿・音声ともdraft、humanApproved=false、audioApproved=false。
原稿側のaudio_handoff/not_generatedは**変更しない**。音声は独立した未承認制作物として管理する。

長い一括synthesisはこのlocal engineでtimeoutしたが、短いsynthesisと全文audio_queryは成功した。
このため句点等の文境界で約80文字のchunkへ分ける。`join(chunks)==元のstory_text`を検証し、
文字の追加・削除・言い換えをせず、24kHz/mono/16bit PCMを一つのWAVへ結合する。
各chunkの既存pre/post pauseが入るため、連続一括読みとの間の違いは人が聴いて確認する。
160文字を超える一文は勝手に途中で切らず停止する。

Ctrl+Cで停止できる。dispatching journalが残った話は自動再送しない。
以前timeoutした一括生成のjournalや一時生成物は`/tmp/yorisoi-local-story-audio/`に保存したまま。
新chunking版とはconfiguration hashが異なる。既存samples/backupを削除しない。

## ローカル配信とChrome preview

Terminal 1（すでに8895が動いていれば二重起動しない）：

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/voicevox_story_audio.py serve
```

127.0.0.1:8895だけでlistenする。manifestと登録WAVだけを配信し、query/journal/任意fileは配信しない。
Range/HEADを実装してseekを支える。CORSはhttp localhost/127.0.0.1 originだけ。
外部サイト向けCORS、upload、write APIはない。

Terminal 2（通常アプリ。8891が既に動いている場合は二重起動しない）：

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter run --no-pub -d web-server \
  --target lib/main.dart \
  --web-hostname localhost --web-port 8891 \
  --dart-define=YORISOI_APP_CHECK_DEBUG=true \
  --dart-define=YORISOI_VOICE_PREVIEW=true
```

[http://localhost:8891/](http://localhost:8891/)の既存アプリを使う。
Login/保存済みsession → Home → 実Gemini分析 → Story List →「聴く」→ Pet Radioで
選択したstory ID/revisionの個別音声を再生する。別Flutterアプリは不要。
8895はrepo外の未承認音声を提供するlocal file serverであり、別のアプリ画面ではない。
Firebase/Auth/App Checkの設定は変更しない。登録済みdebug tokenを持つ既存browser profileを使用する。

任意の独立制作工具（通常アプリの利用には不要。従来のcommandは記録として保持）：

```bash
flutter run --no-pub -d web-server \
  --target lib/story_audio_preview.dart \
  --web-hostname localhost --web-port 8894 \
  --dart-define=YORISOI_VOICE_PREVIEW=true
```

[http://localhost:8894/](http://localhost:8894/)では感情selectorから試聴できる。
この任意入口だけはFirebase/Auth/Geminiを初期化しない。
明示的な「音声サンプルを聴く（テスト）」buttonは元の4pet audition用として保持する。
**storyを選んだ時にsampleを代用することはない。**

- manifestのstoryId、revision、title、emotion/pet、draft/false、hash形式、固定local file pathを照合。
- 不一致/音声未生成/server停止は準備中error。別storyや共有pet sampleにfallbackしない。
- production repositoryのactive/human-approved/audio-ready gateには一切接続しない。
- 新しい未承認原稿本文・音声はpubspec assetsへ追加しない。release buildへbundleしない。
- localhostかつdebug + flagの時だけlocal manifestを取得する。
- playerはload、pause、seek、completion後の先頭replay、dispose/mounted、安全なerrorを扱う。
- VOICEVOXのcreditと未承認・公開不可labelをplayerに表示する。

## 自動検証

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B -m unittest discover -s tool/tests -p 'test_voicevox_story_audio.py' -v
flutter test --no-pub test/local_story_audio_test.dart
flutter analyze --no-pub
flutter test --no-pub
```

Pythonのbatch testsはfake音声であり、実VOICEVOX成功を示すものではない。
Flutter unit/widget testsもfake backendを使う。実生成・Chromeの検証は別途結果を記録する。
実WAVのdurationを測り、120〜180秒外のものはwarningとして人がreviewする。無断でspeedを変えたり
本文を水増しして目標を満たしたようにしない。日本語の自然さ・感情的安全性・継ぎ目は全編試聴が必要。

## 2026-11-28 実測結果

- 実VOICEVOX生成：**24/24 WAV**、8感情それぞれ3話、4petそれぞれ6話。
- 24個の音声SHA-256はすべて異なり、source story ID/revision/content hashと一致。
- 保存容量：約122.8 MiB。実測duration **94.8267〜141.1733秒**。
  **21話が120秒未満**、180秒超は0。設定/本文を改変して時間を水増ししていない。
  目標時間の扱いと全編の発音・安全性・継ぎ目は人がreviewする。
- Chrome実media検証：**24/24**でduration一致、play/pause、seek、先頭から再生を確認。
  これはheadless Chromeの実decoder/HTMLAudioであり、fake応答ではない。
- 既存Pet Radio UI：real story WAVのplay、pause、seek操作を確認。
  `sad_cat_001`を通常速度で自然終了まで再生し、UIからのreplayで先頭
  （観測位置0.120秒）へ戻ることを確認。自然終了まで123.04秒。
  人が24話を全編聴取承認したという意味ではない。
- Web durationがnull/0の初期状態でも、検証済みPCM frame実測値を使ってsliderを有効化する。
- Python：**48 passed**（うちVOICEVOX関係9、Cloud TTS/offline関係39）。
- Flutter：**506 passed / 3 skipped**。`flutter analyze --no-pub`：No issues found。
- 元のstory JSON SHA-256：
  `6a7c3a5e6321e67adc93cae990943c55655c7c1ef5fc4fc9518295ada88079cd`（不変）。
  元の4pet WAV samplesも全件不変。
- production公開、Firestore upload、human approval、MP3変換、iOS/Android検証は未実施。

## 今回の変更ファイル

新規：

- `docs/voicevox_story_profiles.json`
- `docs/voicevox_story_audio_preview.md`
- `tool/voicevox_story_audio.py`
- `tool/tests/test_voicevox_story_audio.py`
- `lib/development/local_story_audio.dart`
- `lib/development/local_story_audio_fetch_stub.dart`
- `lib/development/local_story_audio_fetch_web.dart`
- `lib/services/audio/preview_audio_backend.dart`
- `lib/story_audio_preview.dart`
- `test/local_story_audio_test.dart`

既存変更（既存の未commit作業は維持）：

- `lib/domain/stories/story_preview.dart`：共有sample asset getterを廃止、未承認の説明を明示。
- `lib/presentation/screens/pet_radio_preview_screen.dart`：個別local audio、credit、duration fallback、transport注入、エラー/seek/replay。
- `lib/presentation/screens/story_list_screen.dart`：debug選択のID+revision照合・重複防止・handoff。production分岐の公開条件は不変。
- `docs/story_audio_generation_spec.md`：本検証へのリンクと結果追記。

音声binary/manifest/query/journalはrepo外のlocal folderにだけ保存する。
Git操作・stash操作・commit・pushは行っていない。

## 既存main.dartアプリの実接続確認（2026-11-28）

8891のprocessは既に`YORISOI_VOICE_PREVIEW=true`とApp Check debug flagを持っていたが、
実際に配信していたPet Radio moduleは古い共有pet sampleの`setAsset`実装だった。
8894には新しい個別story loaderが配信されていた。この差をcompiled moduleで確認した。
元の8891 Flutter processへ更新済み共有widgetsを反映し、
`StoryListScreen`と`PetRadioPreviewScreen`のcompiled codeが8894とbyte単位で一致、
Pet Radioに共有sample pathがなくlocal story loaderがあることを確認した。
main.dartや認証codeを書き換える必要はなかった。

利用者が既存authenticated Chrome session（8891）で、
Home → 実Emotion Analysis → Story List → Pet Radio → full-story音声再生の成功を確認した。
新規loginを今回再実行したと主張しない。自動テストと利用者の実browser確認を区別する。
全24音声は同じmanifestで参照可能。新しい音声生成・承認・公開は行っていない。

更新反映後の新規regression実行：`flutter analyze --no-pub`はNo issues found、
`flutter test --no-pub`は506 passed / 3 skipped。
通常releaseではdebug flag/分岐は無効、production repositoryの承認/公開gateは維持する。
