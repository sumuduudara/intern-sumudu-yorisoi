# Issue #47　Pet Radio再生機能の本実装

## 1. 目的と対象

ストーリー一覧で選んだ公開済みのお話を、既存のPet Radio画面で再生する。再生対象は事前収録された日本語MP3。ライブ配信風の画面であることと、事前収録であることを画面に表示する。ペットルーム、操作ボタン、音量・ミュート・自動再生設定は既存の構成を使用する。Issue #48で公開済みMP3の検証済み同期データを各ペットの口パクに接続した。

関連仕様は [再生画面](podcast_player_spec.md)、[設定画面](settings_screen_spec.md)、[登録・公開](story_registration_spec.md)、[MP3・リップシンクデータ](production_audio_lipsync_spec.md) を参照。

## 2. 公開ルートと音声の照合

1. `StoryListScreen` は選択した行の `storyId`、`revision`、`audioDelivery` を `StoryPlaybackRequest` として渡す。Issue #46の配信記述子を持つ行は `PetRadioPreviewScreen.published` を開く。配信記述子を持たない既存のバンドル項目には従来の案内を表示する。
2. `PublishedStoryMediaLoader` はFirestoreから公開レコードをサーバー指定で再取得し、公開状態・版・配信記述子が選択時と一致することを確認する。未公開、公開取り消し、別ビルドの場合は再生しない。
3. `storyCandidates/{buildId}/parts/` の `mp3_0`、`mp3_1`、`mp3_2` をFirebase Authセッションと既存Security Rulesの下で取得する。それぞれのストーリーID、宣言されたサイズ、SHA-256、実データのサイズとSHA-256を照合し、番号順に連結する。完成したMP3についても総サイズとSHA-256を確認する。
4. Issue #45のMPEG-2 Layer IIIモノラル固定ビットレート形式、フレーム境界、Infoヘッダーのフレーム数、エンコーダーの遅延・末尾余白を検査する。これらから算出した有効サンプル数を公開レコードの再生時間と照合する。読み込み完了時にプレイヤーが返す時間と照合し、最大1フレーム（24 ms）の報告差を許容する。
5. `JustAudioPreviewBackend` は、Webでは検証済みのバイト列から作ったBlob URLを、Android・iOSではOSの一時ディレクトリーに置いたMP3を `just_audio` に渡す。外部URLへのリダイレクト、公開CDN、代替ストーリーによる再生は行わない。公開権限はFirestore側のルールで管理する。

## 3. 操作、状態管理、同期データ

- 再生、一時停止、再開、シーク、進捗・尺、完了と再再生を既存の操作部で提供する。設定済みの音量・ミュートを適用する。自動再生を有効にしている場合は音声準備後に試行する。ブラウザーが自動再生を拒否した場合は再生ボタンに戻り、手動再生の案内を表示する。
- 読み込み中は操作を無効にする。通信・権限・未公開・欠落・破損・デコード障害などは日本語で案内し、同じストーリーと公開ビルドを再取得できる。別ビルドが公開された場合は一覧から選び直す。
- Back / Home、アカウント切替・ログアウト、画面破棄時に音声を停止・解放する。MP3画面の切り替え時は前のプレイヤーの解放後に次の読み込みを始める。遅れて到着した応答は画面の世代とセッションを確認して無効にする。Blob URLおよび一時MP3はプレイヤー解放時に削除する。
- MP3の読み込みと独立して `phonemes` と `envelope` を取得する。配信記述子のサイズ・ハッシュに加え、JSONのスキーマ、ストーリーID、版、MP3ハッシュ、同期時計、区間またはフレーム数、時間を照合する。同期データが欠落、破損、またはタイムアウトした場合も、検証済みMP3は再生できる。
- `RadioSync` は検証済みの基準尺、プレイヤーの位置・状態・尺のストリーム、検証できた同期データを提供する。Issue #48では同じ同期データとプレイヤーのストリームを各ペットの描画に渡す。

## 4. ローカルChromeで実MP3を確認する手順

Issue #44・#45の既存フォルダーを使用する。次のコマンドは原本を書き換えず、Firebaseへの登録・認証・AI呼び出しを行わない。

ターミナル1で、ハッシュを確認し、ループバック専用の読み取りサーバーを起動する。

```bash
SRC="$HOME/Yorisoi_Local_Story_Audio/issue44-final-review"
BUNDLE="$HOME/Yorisoi_Local_Story_Audio/issue45-production-review"
(cd "$BUNDLE" && shasum -a 256 -c SHA256SUMS)
python3 -B tool/serve_mp3_review.py --source "$SRC" --bundle "$BUNDLE"
```

ターミナル2で、専用Webエントリーポイントをデバッグモードで起動する。

```bash
flutter run --no-pub -d web-server -t lib/story_audio_preview.dart \
  --web-hostname localhost --web-port 8896 --dart-define=YORISOI_MP3_REVIEW=true
```

Chromeで [localhost:8896](http://localhost:8896/) を開く。感情を選択し、一覧の「聴く」を押す。タイトルとクレジット、再生・一時停止・再開、シーク、完了・再再生、Back / Homeの順で確認する。公開不可の表示が出る。この機能はデバッグWeb、ループバックホスト、明示フラグのすべてが必要で、リリースビルドでは起動できない。サーバーもループバックだけにバインドし、照合済みファイルとプレビュー由来のオリジンだけを許可する。

## 5. 検証と公開前の残件

```bash
export YORISOI_ISSUE44_BUNDLE="$HOME/Yorisoi_Local_Story_Audio/issue44-final-review"
export YORISOI_ISSUE45_BUNDLE="$HOME/Yorisoi_Local_Story_Audio/issue45-production-review"
flutter test --no-pub
flutter analyze --no-pub
python3 -B -m unittest discover -s tool/tests
git diff --check
```

EmulatorとFFmpegの実行手順は[登録・公開仕様](story_registration_spec.md)を参照。環境変数を指定したFlutterテストは、実MP3 24件と対応する同期データ48件をアプリのパーサーで照合する。Pythonで実MP3の再検証を行う場合は、既存のFFmpegのパスを `YORISOI_FFMPEG` に設定する。

- Flutterのテストでは、一覧から選んだIDとビルド、分割ファイルの完全性、プレイヤー制御、自動再生、同期データの遅延、権限エラー、再試行、画面遷移・アカウント終了時の保護を確認する。
- Firestore Emulatorでは合成ストーリーを使い、Issue #46の公開承認条件と公開済みメディアの取得、未公開・無権限アクセスの拒否を確認する。検証には実作品を公開しない。
- 本番確認にはメンターの承認とIssue #46の公開手順が必要。Android・iOS実機での再生、イヤホンやOSの音声割り込み、シーク、バックグラウンド遷移、ギャップレス時間、プレイヤー解放を確認する。本番のWeb認証済み経路についても公開承認後に確認する。
- 現行方式は3分割のMP3をすべて取得して検証してから再生する。接続が遅い場合は待ち時間が生じる。アプリはオフライン再生用の永続キャッシュを作成せず、再取得はサーバーに限定する。Firebase SDK自体のキャッシュ設定は既存のままとする。公開取り消しは新規取得に適用される。端末がすでに再生中のメディアは、そのセッションが終了するまで残り得る。

### 実行結果

| 検証 | 結果 |
| --- | --- |
| Flutter対象テスト | 69件成功、失敗0件 |
| Flutter全テスト | 812件成功、スキップ3件、失敗0件 |
| `flutter analyze --no-pub` | 指摘なし |
| Pythonテスト | 109件成功、失敗0件 |
| Firestore Emulator | 32件成功、失敗0件。合成データを使用 |
| Issue #45レビュー用パッケージ | チェックサム73件一致。Flutterで実MP3 24件と同期データ48件を照合 |
| Chrome隔離プレビュー | 4種のペットで各1話を実再生し、ブラウザーが読み込んだMP3のSHA-256が選択したストーリーと一致。Catで一時停止・シーク・再開・末尾到達・再再生・Backを確認。MP3通信を一時遮断し、エラー表示後に再試行して同じMP3が再生された。Rabbit・Dog・DolphinでHomeによる停止を確認 |

Chromeでは再生位置と再生状態を計測した。音声バンドルの再編集・追加の聴取承認、実Firebaseの配信、本番WebおよびAndroid・iOS実機は今回の検証範囲外とした。


## 6. Issue #48　公開済みMP3とペットアニメーション

- 本番のPet Radioは、選択した公開レコードとビルドが認証済みの配信経路で確認され、MP3と同期データの照合が完了した時点でペットアニメーションを有効にする。既存のルーム、アートワーク、背景、操作部、口パク素材を使用する。Catは座った状態を維持する。
- Cat、Rabbit、Dogは検証済みの40 ms振幅エンベロープを使用する。DolphinはギャップレスMP3の24 kHz・256サンプル単位の音素タイムラインを既存の口形に対応させる。各ペットは同じプレイヤーの位置と状態を参照する。再生中のシークはシーク先の位置を使い、停止・一時停止・バッファリング・再生完了時は口を閉じる。
- 同期データの未取得、欠落、不正、タイムアウト、または「視差効果を減らす」などの動きの軽減設定が有効な場合、キャラクターは静止画で表示する。検証済みMP3の再生や操作は継続できる。音声と同期データで別の作品や別のビルドを組み合わせない。
- 旧WAVプレビュー用のDolphinタイミングは `tool/dolphin_wav_visemes.json` に保持する。Flutterのアセットに含めず、ローカルWAVサーバーの専用エンドポイントだけで提供する。旧WAVとMP3のレビュー画面には引き続きデバッグビルド、ループバック、明示フラグが必要。本番のMP3再生はWAVのタイミングを参照しない。

### ローカル検証

4節のChrome手順では、`--source` に `$HOME/Yorisoi_Local_Story_Audio/issue44-dog-paced-072-review`、`--bundle` に `$HOME/Yorisoi_Local_Story_Audio/issue45-dog-paced-072-review` を指定する。これらのレビュー素材の公開状態は変更しない。Flutterの全テストで実データを照合する場合も、5節の同名環境変数に更新したディレクトリーを指定する。

公開ルートのテストでは4ペットへの同期データの受け渡し、動きの軽減、通信・検証エラー時の静止画フォールバックを確認する。既存の描画テストは実際の口形を再生・一時停止・シーク・完了の前後で確認する。Android・iOS実機の描画負荷と同期、認証済みの本番配信環境での動作確認は別途必要。

今回の実行結果はFlutter全テスト828件成功・3件スキップ・失敗0件、Python 109件成功、Flutter analyze指摘なし。更新バンドルの実MP3 24件と同期データ48件をFlutterで照合し、ローカルのWebリリースビルドでWAVタイミングファイルが含まれないことを確認した。
