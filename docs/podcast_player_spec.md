# Issue #15 — ライブ配信風・Podcast再生画面仕様

> **2026-12-14更新:** 利用者が主人公のrevision 3原稿・音声・感情別copy・local debug配信は[Issue #16仕様](pet_animation_spec.md)を参照。以下の日付付き過去結果はその時点の履歴であり、r3の検証結果ではない。production公開条件は変更しない。


最終確認日：2026-12-13。対象：既存のYorisoi Flutterアプリ。

## 1. 概要

Pet Radioは、**事前に生成した日本語音声を、ペットが話しているように演出して再生する画面**である。
実際のライブストリーミング、リアルタイム音声生成、双方向通話ではない。
「Pet Radio」「ON AIR」は演出上の表示であり、生放送を意味しない。
原稿作成、音声生成、人による内容・音声の審査、公開は、アプリの再生処理と分離する。

本書は現在の実装と将来の本番接続を明確に区別する。
4種類の部屋、個別音声再生、顔・環境アニメーションは現在**ローカルdebug試聴機能**である。
本番のクラウド音声URL取得・認可・キャッシュは未接続であり、完成済みとは扱わない。

## 2. 対象ユーザー

- 本番の想定利用者：ログインし、感情に合う公開済みストーリーを選択したユーザー。
- 現在の動作確認利用者：ローカル開発環境で、未承認の原稿・音声を試聴する開発者・レビュー担当者。
- ユーザー操作によるGemini原稿生成、TTS生成、承認・公開は再生画面の責務に含めない。

## 3. 実装範囲と構成

| 区分 | 現在の状態 |
| --- | --- |
| Story ListからstoryId・revisionを引き継ぐ | 実装済み。debugは実際のStoryを再生画面へ渡す |
| 24話それぞれのローカルWAV・envelopeの解決 | 実装済み。共通ペットサンプルへの代替なし |
| Play/Pause、シーク、経過時間、長さ、再再生 | 実装済み、注入したtransportによる回帰テストあり |
| 読み込み・buffering・失敗・再試行・終了表示 | 実装済み。SDKの非同期再生エラーも処理する |
| Back/Home、音声解放、遅延処理の保護 | 実装済み、navigationテストあり |
| Cat/Rabbit/Dog/Dolphinの部屋 | debug実装済み。今回の作業で再デザインしていない |
| 公開データの取得・選別 | Issue #11/#12の既存repository/controllerを継承 |
| 公開ストーリーから本番クラウド音声を再生 | 未実装。通常経路は選択情報をhandoff画面へ渡す |
| Cloud MP3、端末実機、クラウド権限の実再生検証 | 未検証。ローカルWAV試聴と同一視しない |

主要な責務：

- `lib/presentation/screens/pet_radio_preview_screen.dart`：再生状態、操作、エラー表示、navigation。
- `lib/services/audio/preview_audio_backend.dart`：`just_audio`を包む注入可能なtransport。
  `PreviewAudioFailureSource`は非同期decoder・networkエラーの任意インターフェース。
  animationのstate streamとエラー通知を分離する。
- `lib/development/local_story_audio.dart`：正しい1件のローカル音声を検証・解決。
- `lib/development/speech_envelope.dart`：音声hashに対応する40ms単位の振幅情報を検証。
- `lib/presentation/screens/story_list_screen.dart`：選択の重複防止と経路の分離。
- `lib/presentation/controllers/pet_room_behavior_controller.dart`：共通の部屋行動制御。
- `lib/presentation/widgets/stories/`：各ペットの既存部屋・顔・環境描画。

## 4. 画面構成

縦向きmobileレイアウトを基本とし、部屋とキャラクター、前景UI、音声操作を別レイヤーにする。
背景や原画に操作ボタン・タイトルを焼き込まない。

1. 上部：Back、ペット名、Home。
2. 部屋：承認済みの水彩背景と各ペット。音声の進行に同期した口、まばたき等。
3. 白系の丸みのあるplayer：実際に選択したストーリーのタイトル、未承認ローカル試聴表示、VOICEVOXクレジット。
4. 操作：Play/Pause、シーク、経過時間・総時間。
5. 必要な場合のみ：読み込み・buffering・終了メッセージ、エラー・再読込ボタン。

現在の色、書体、キャラクター、音声playerの形状、4部屋のデザインを維持する。
狭幅・文字拡大時は改行とスクロールで操作を保持する。Catは320px幅・文字倍率2.0を含むテストあり。
すべての端末でのpixel-perfect一致を保証するものではない。

## 5. storyId・revision・音声URLの連携

### 5.1 現在のdebug経路

```text
main.dart → 認証済みHome → 実Gemini感情分析
→ Story List（明示的なdebug試聴設定）
→ 選択したStory → PetRadioPreviewScreen
→ ローカルmanifest検証 → 対応WAV → just_audio
```

- `StoryPlaybackRequest`の識別情報は`storyId`と`revision`であり、画面タイトルや配列の位置をキーにしない。
- debug navigationは`/local-draft-radio`とその引数にもstoryId・revisionを保持する。
- 個別音声manifestは`http://127.0.0.1:8895/manifest.json`。
- 音声相対パスは次の完全一致で検証する。

```text
{storyId}/r{revision:3桁}/{configurationSha256}/{storyId}_r{revision:3桁}.wav
```

- 同じstoryIdの重複行、別revision、別感情・ペット・タイトル、不正hash形式、異常duration、別パスを拒否する。
- `status: draft`、`humanApproved: false`、`audioApproved: false`を維持する。
- 存在しない音声を、別のストーリーや共通ペットサンプルで代替しない。
- clientはmanifestのhash形式・対応関係を確認し、envelopeのaudio hashを照合する。
  clientが毎回WAV本体全バイトのSHA-256を再計算する実装ではない。
- このlocal loaderはdebug・Web・`YORISOI_VOICE_PREVIEW=true`・localhost/127.0.0.1に限定する。
  本番の公開条件を緩和するflagではない。

### 5.2 本番経路（計画・未接続）

1. Story Listは`result.main`と既存の感情→ペット対応を用い、最大3件を取得する。
2. 選択したstoryId・revisionを保持し、repositoryから最新の公開資格・音声revisionを再確認する。
3. 認可された音声resolverが、対応するassetまたは期限付きクラウド取得先を解決する。
4. 正しい音声であることを確認後に読み込む。自動再生せず、ユーザーのPlayで開始する。
5. URL失効時はmetadata/認可を再取得し、別revisionへ無断で切り替えない。

現時点のproduction `StoryListController`は`audioPath != null`かつ`audioUrl == null`の公開asset経路に限定する。
通常の選択は`StorySelectionHandoffScreen`で止まり、クラウドplayerを起動しない。
`Story`モデルがHTTPSのaudioUrlを保持できることだけで、クラウド再生が完成したとは判定しない。

公開条件は`isActive=true`、`humanApproved=true`、`approvalStatus=approved_text`、
`audioStatus=ready`、正しい`audioSourceRevision`、公開libraryおよび既存repositoryの検証である。
未承認draftをFirestoreへ公開したり、debugレコードを本番データに変換したりしない。
Storage設計・移行・認可はIssue #14の`audio_storage_spec.md`に従い、課金やruleをこのIssueで変更しない。

## 6. 音声再生仕様

### 6.1 基本方針

- `just_audio`を再生候補かつ現在のローカルtransportとして使用する。
- 本番配布形式の仕様はMP3。現在のVOICEVOX試聴は既存の24件のPCM WAVであり、MP3生成済みとは扱わない。
- 画面表示やstory選択だけでは再生しない。音量の自動変更、原稿の変更、音声の再生成は行わない。
- 原稿・音声・revisionが不一致の場合は再生を止め、別ファイルへfallbackしない。
- 再生位置をFirestore等へ保存しない。今回、個人情報・音声URL・tokenをdiagnosticへ出力しない。

### 6.2 再生・一時停止

- Playは読み込み成功後のみ有効。読込中・画面離脱中の重複操作を拒否する。
- Pauseは現在位置を保持する。buffering中にもPause操作ができる。
- `just_audio.play()`のFutureは一時停止/終了まで完了しない場合があるため、操作全体でawaitし続けない。
  これにより再生中にPauseが操作不能になるのを防ぐ。
- 同期/非同期の再生失敗は一般化した日本語で表示し、raw例外や取得URLを表示しない。

### 6.3 シーク・進行状況・duration

- position streamを表示と口の同期に用いる。slider値は0〜総時間にclampする。
- 総時間はplayerが返す正のdurationを優先する。
  Webの初期durationがnull/0なら、manifestに記録した実測durationを使う。
- slider操作は選択した音声のpositionだけを変更し、storyId・revisionは変更しない。
- シーク失敗時は画面と選択情報を保持し、エラーを表示する。
- positionの永続保存、別端末からの続き再生は未実装。

### 6.4 再生完了・再再生

- completedでは口を閉じ、部屋の音声依存行動を停止する。
- 「再生が終わりました。もう一度聴けます。」を表示する。
- 再生操作でpause→seek(0)→playの順に同じ音声を再生する。
- 次の話へ自動遷移しない。Homeへの自動遷移もしない。

## 7. 読み込み中・通信エラー・再試行

| 状態 | 表示と操作 | 保持する情報 |
| --- | --- | --- |
| manifest/音声準備中 | 小さなprogress表示、「音声を準備しています…」。Play/seek無効 | 選択storyId・revision・タイトル |
| 読み込み成功 | 通常のplayer。勝手に再生しない | 該当音声・実測duration・credit |
| buffering/loading | 「音声を読み込んでいます…」。Pauseを維持 | 位置と選択情報 |
| manifest/音声読込失敗 | 未準備メッセージと「もう一度読み込む」 | 元の選択。別音声に代替しない |
| SDK非同期エラー | 「音声を再生できませんでした。」。pauseを試み、音声依存animationを停止 | 元の選択、再試行可能 |
| シーク失敗 | 「再生位置を変更できませんでした。」 | 選択した話と画面 |
| 完了 | 完了メッセージと再生ボタン | 同じ話を再再生可能 |

再試行はユーザー操作でのみ行い、重複ロードを拒否する。再試行前にpauseし、古いenvelopeを外して
同じstory/revisionを再読込する。再試行成功後もPlayはユーザーが押す。自動ループretryはしない。

envelopeがない・hashが違う場合は口を閉じたまま音声を継続可能とする。
この場合に音声そのものが正しく解決されたことと、口の同期が成功したことを混同しない。

現在は明示的な全体ネットワークtimeout、オフラインキャッシュ、失効URL再認可をplayerに実装していない。
長時間loadingが続く場合でもBack/Homeを利用できる。本番cloud接続時の追加要件である。

## 8. Back/Home・リソース解放

- Back：前のStory Listへ戻り、playerをdisposeする。選択し直すまで別の音声を再生しない。
- Home：連打を遮断し、animationを止め、pause→disposeを行ってからrootのHomeへ戻る。
- pauseが失敗してもdisposeを試みる。解放失敗時は画面に残り、Homeボタンで再試行できる。
  音声読込retryで代替しない。
- Homeは既存rootを再利用し、Firebase login sessionやHomeの入力を破棄しない。
- disposeは同じFutureを共有し、Homeとwidget破棄による二重解放を防ぐ。
- 離脱後にmanifest取得・load・replay seekが完了しても、再生やsetStateを行わない。
- player、stream subscription、ticker、native画像等はそれぞれの所有widgetが解放する。

hidden tabでは各部屋の既存lifecycle/TickerMode対応に従って視覚animationを停止する。
**tabを隠すだけで全音声が必ずpauseされる仕様は現状保証しない**。
ブラウザ・OSのbackground再生制約、native audio session、着信割込み等は実機未検証である。

## 9. 4種類のペットルーム

| ペット | 対応感情 | 維持する実装 |
| --- | --- | --- |
| Cat | 悲しい・寂しい | 承認済み室内、共通行動controller、地面上の移動・座る遷移・糸玉、口・目・呼吸、光・花びら |
| Rabbit | 不安・ストレス | 座位、耳・尾・口・目・呼吸、庭・雲・花・蝶の既存演出 |
| Dog | 怒り・嬉しい | 座位、自然なhead tilt・耳・尾・口・目・呼吸、庭・日差し・dust |
| Dolphin | 安心・その他 | 固定した元の自然な体型、float・fin/tail・既存の口/まばたき、海・月光・泡・雲・星 |

Catのjump/climb/sleepを再導入しない。Rabbit/Dogは歩かせない。
Dolphinは承認済みの口/目と原画を優先し、不整合なGIF身体を無理に合成しない。
Home/Story List側の元のペット画像は変えない。

今回のCat回帰修正は`CatRadioRoomView`から`CatRoomWalker`へ`walkingEnabled`を正しく渡すものである。
元のcontroller、体型、原画、歩行周期、接地・座る動作を作り直していない。

## 10. アクセシビリティ

- Play/Pause、Home、Back、sliderは既存のFlutter操作部品で操作できる。
- 読み込み・失敗・完了メッセージは`Semantics(liveRegion: true)`で通知可能にする。
- 状態を色や口の動きだけで表現せず、文字・操作状態でも判別可能にする。
- `MediaQuery.disableAnimations`に従い、装飾motion・blink/breath等を既存実装の範囲で抑制する。
  Catの装飾tickerもreduced-motion時は動かさない。
- テキスト拡大・狭幅ではスクロールと折返しで操作を残す。
- VoiceOver/TalkBackの実機読上げ、すべてのfocus順、contrast計測、全画面の最大文字倍率は未検証。

## 11. 検証方法

シミュレータ、クラウド課金API、音声再生成を使わず、次を実行する。

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
flutter test --no-pub --concurrency=2 --reporter expanded
flutter analyze --no-pub
PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tool/tests -p 'test_*.py' -v
```

Python suiteの画像検証にはPillowが必要な環境がある。今回の実行では既存の一時依存directory
`/private/tmp/yorisoi-cat-extraction-deps`を`PYTHONPATH`に指定した。
localhost Range testは一時loopback serverを使うため、そのbind権限が必要である。

focused playbackテスト：

```sh
flutter test --no-pub --concurrency=2 \
  test/pet_radio_playback_states_test.dart \
  test/local_story_audio_test.dart \
  test/pet_radio_home_navigation_test.dart \
  test/cat_radio_room_test.dart
```

手動Chrome確認時のみ、既存serverがあれば再利用する。詳細は`testing_commands.md`を参照。

```sh
python3 -B tool/voicevox_story_audio.py serve --port 8895
```

別Terminal：

```sh
flutter run --no-pub -d web-server --target lib/main.dart \
  --web-hostname localhost --web-port 8891 \
  --dart-define=YORISOI_APP_CHECK_DEBUG=true \
  --dart-define=YORISOI_VOICE_PREVIEW=true \
  --dart-define=YORISOI_AI_DIAGNOSTICS=true
```

`http://localhost:8891/`でlogin/既存session→Home→日本語感情入力→Story List→個別storyを選択する。
自動再生しないこと、正しいtitle/credit、Play/Pause、途中seek、末尾完了、先頭再再生、Back/Home、
停止後の閉口、同じstoryId/revisionが維持されることを確認する。
ローカルserver停止による失敗と、再起動後の明示的な再読込も確認対象とする。
App Check tokenや認証情報をログ・画面共有へ出さない。Firebase設定を変更する手順ではない。

## 12. テスト結果（2026-12-13・今回の実行）

| 検証 | 実結果 | 証明の範囲 |
| --- | --- | --- |
| 修正前の全Flutter suite | 600 passed / 3 skipped / 20 failed | 過去の「7 failures」をそのまま再掲せず、現状を再現 |
| 修正後の全Flutter suite | **627 passed / 3 skipped / 0 failed** | 既存620件＋追加7件。既存skipはlive Gemini opt-inテストで、新たなskipなし |
| Flutter analyze --no-pub | **No issues found** | Dartの静的解析 |
| Python全suite | **89 passed / 0 failed** | offline/fake generation、原画manifest、envelope、local HTTP Range等 |
| 保存物の整合性 | **既存assets 219ファイル不変、WAV 24件のhash一致、envelope 24件の音声hash一致** | 今回の変更で音声・原画を置換していない |
| focused playback/navigation等 | 41 passed | fake transport。実音声出力やFirebase接続成功の証明ではない |
| 本日のauthenticated Chrome操作 | **未実施** | 過去の利用者確認を今回の再検証と表現しない |
| native iOS/Android・cloud MP3再生 | **未実施** | 本番運用の保証なし |

回帰原因と対応：

- Cat roomが受け取った`walkingEnabled`を捨て、内部で`enabled:false`を固定していた。
  これがasset準備・行動・遷移関連の失敗を引き起こした。正しいflagを渡して既存行動を復旧。
- Catの装飾Tweenがreduced-motion時にも動き続けていた。装飾を静止させ、無限settleを解消。
- portraitテストが追加済みのrotate/translateとbreathing scaleを区別せず、複数Transformから1件を取得していた。
  breathingの対象を正確に選び、倍率・blink・reduced-motionの元の厳密な期待値は維持。
- 他petの回帰テストが旧Story List背景と一律80px操作を期待していた。
  現在承認済みの各room型とDolphinの72px操作を明示的に検証する。
  背景は元PNGのImage、または同じPNGのdecoded画素の完全一致まで照合し、原画の検証を維持する。
- 新規7テストは準備中操作遮断、load失敗/再試行、buffering/Pause、完了/replay、非同期SDK失敗、
  play拒否、seek拒否を検証する。例外の機密情報を表示しないことも確認する。

## 13. 既知の課題・Issue #16への引継ぎ

1. **本番cloud再生は未接続**。resolver、認可、URL失効、cache、実MP3、承認済みデータでのE2Eは別途必要。
   draft libraryを公開済みに変更して解消しない。
2. local24話と音声は未承認のままである。VOICEVOX credit・既存利用条件を維持する。
   Version Cの実測112.128〜183.061秒には120〜180秒の目安外が2件ある。音声を変更しない。
3. UI・音声・animationの過去の利用者確認は保持するが、本日の全24話の実ブラウザ操作や全編試聴は未実施。
4. エラー復旧は同じ音声の明示的な再読込。再生位置の自動復元・永続化は未実装。
5. 詳細な口形状・phoneme対応、姿勢間のさらなる自然さ、耳・尾・顔の精密な追従、接地・遮蔽や描画品質の
   追加改善、全animation cycleの継続的な視覚評価は**Issue #16**で扱う。
   今回、部屋の再デザインや新規行動の追加、原画・音声の作り直しは行わない。
6. native端末・screen reader・OS割込み・background audio・実network切断の運用確認が残る。

## 14. Issue #15の完了判断

原Issueの「事前音声をライブ風に再生する仕様を明確にし、生配信と誤解させない」文書範囲は完了。
ローカルdebug実装の回帰テストはすべて成功し、仕様・変更を**PRレビューに提出できる状態**である。
これは、本番cloud公開、全端末動作、最新Chromeの人による視覚・聴覚確認が完了したという判断ではない。
