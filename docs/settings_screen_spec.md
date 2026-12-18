# Issue #17 — 環境設定画面仕様

## 1. 概要・対象ユーザー

ログイン中のユーザーが Home 右上の設定ボタンから利用する。既存の Yorisoi の淡い背景、白い角丸カード、ピンクの操作色、Zen Maru Gothic を再利用する。承認済み Figma「05 - Settings」（node 2:175、390×844）を基準とし、専用背景とSVGアイコンを原本から書き出して同梱する。既存の Home・認証・4つのペットルームのデザインは変更しない。

## 2. 項目・初期値

|項目|目的・初期値|
|---|---|
|音量|0〜100%、1%刻み。初期値100%。既存の再生音量を維持する。|
|自動再生|初期値OFF。ONは選択したお話のプレーヤー入室時に一度だけ再生を試みる。ブラウザの再生制限は回避しない。|
|ニックネーム|ログイン中のFirebaseユーザーのdisplayName。1〜30文字、前後空白を除去し制御文字を拒否。欄内のチェックまたはキーボード完了で保存。|
|ミュート|初期値OFF。ONでは出力音量0。元の音量は保持し、OFFで復元する。|
|プライバシーポリシー|承認済み文書・URL未登録と明示する。架空の文章やリンクは表示しない。|
|利用規約|同上。正式な規約同意・公開手続きの代替ではない。|
|アプリ情報|Yorisoi、現在の開発版0.1.0+1、事前収録音声であること、各再生画面のクレジット案内。|
|ログアウト|既存のFirebase Authentication signOut処理を確認後に呼び出す。|

通知サービス・通知権限・トークン管理が未実装のため通知設定は設けない。

## 3. 保存・復元

`shared_preferences 2.5.6` の `SharedPreferencesAsync` を使用する。Webは同一originのLocalStorage、Androidは標準DataStore Preferences、iOSはNSUserDefaults。保存キーは `yorisoi.audio_preferences.v1`。値は `{ "version": 1, "volume": 1.0, "muted": false, "autoPlay": false }` のJSON文字列で音声設定を一度に保存する。旧version 1のautoPlay未定義レコードはOFFとして後方互換で読み込む。連続操作の保存は直列化し、最後の操作を最終状態にする。

音量・ミュート・自動再生はアカウント別のクラウド設定ではなく端末・ブラウザorigin単位。ニックネームはこのローカル領域に保存しない。Firebase Authenticationの当該ユーザープロファイルに保存し、セッション復元後のdisplayNameを読み込む。保存開始時と完了時にUIDを照合し、別アカウントへの誤更新や誤った成功表示を防ぐ。保存中は重複操作・logout・戻るを抑止し、失敗を日本語で表示する。設定から戻るとHomeの名前を再描画する。`localhost:8891` と別portの設定は共有されない。ユーザーの感情・原稿・認証情報は保存しない。ログアウトでも設定は保持する。ブラウザデータ削除やprivate modeでは保存が失われる場合がある。重要データ向けの永続性保証ではない。

参考: [公式shared_preferencesドキュメント](https://pub.dev/packages/shared_preferences)。本番公開前にnative各OSで復元を検証する。

## 4. プレーヤー連携

`AudioPreferenceBinding` が設定変更を購読し、`just_audio.AudioPlayer.setVolume()` に適用する。Cat/Rabbit/Dog/Dolphinすべての実音声再生は共通の `JustAudioPreviewBackend` を利用するため、同じ設定が適用される。読み込み・再生の前に設定復元と音量適用を待つ。ミュートは一時停止ではなく音量0で、再生位置・mouth-sync・既存アニメーション処理は変更しない。短い音声サンプルにも適用する。

プレーヤー破棄前に購読を外す。音量のnative適用に失敗した場合は、既知でない音量のまま再生を継続せず停止方向に処理する。設定はHomeから変更する。ルームに新しい設定ボタンは追加しない。Homeへの既存遷移は先に音声を停止・破棄する。

## 5. ログアウト・ナビゲーション

Homeから設定を開く前に音声認識を取消す。テキスト入力はHomeの一時状態として保持し、設定から戻って編集を続けられる。ログアウトタップで確認ダイアログを出し、キャンセルでは認証操作を行わない。

確認後はボタンと戻る操作を無効にして重複送信を防ぐ。既存 `FirebaseAuthService.signOut()` が成功した時だけ認証前画面へ遷移し、Home・設定など保護された古いrouteを除去する。失敗時は設定画面に日本語の再試行可能なエラーを表示し、セッションを成功扱いしない。UI-onlyプレビューではログアウトを無効にする。

## 6. エラー・アクセシビリティ

保存データの形式・version・0〜1の有限音量・boolを検証する。不正/読込失敗は初期値で継続し、画面に警告と読込再試行を表示する。保存失敗では現在のセッションの音量は適用しつつ、次回復元できない可能性を明示し「現在の設定を保存」で再試行できる。例外本文、個人情報、トークンは表示・記録しない。

Sliderの日本語semantic label、音符アイコンのミュート切替、標準ダイアログ、スクロール可能な最大幅390のレイアウトを利用する。320px幅や大きな文字設定でも項目・ログアウトに到達できる。

## 7. MVP範囲・今後

実装済み: ローカル音量/ミュート、復元、4ルーム/サンプルへの適用、確認付きログアウト、準備状況を明示した情報項目。通知、アカウント同期、環境音とナレーション別音量、正式な法務文書、再生画面の設定導線は将来の検討事項。素材/音声の公開承認ゲート、Firestore、App Check、Firebaseの設定は変更しない。

## 8. 検証

自動: 保存と復元、連続更新、壊れた値、保存/読込失敗、4プレーヤーの反映、購読破棄、音量適用失敗、確認取消/重複防止、認証ナビゲーション、small/large-text UIを対象とする。

実測した最終結果とChrome screenshotは作業完了レポートに記載する。Fakeによる認証・音量テストと、実ブラウザのlocal storage/HTML media検証を区別する。実際のFirebaseセッションのlogoutを検証していない場合は未確認と明記する。

### 2026-12-15 実施結果

- Full Flutter suite: **701 passed / 3 skipped / 0 failed**。既存のskipを追加・変更していない。
- `flutter analyze --no-pub`: **No issues found**。
- 初回Settings/AudioPreferences focused tests: **11 passed**。追補のNickname/Auth/Auto Play/再生状態focused tests: **52 passed**。追加の遅延設定読み込み・手動Pause優先testを含むAuto Play tests: **5 passed**。
- 独立Chrome profileで実際のHome→設定を表示。音量40%とミュートを保存し、ページ再読込後の復元を確認した。
- 同じtest originに保存した設定で、4種類すべての実HTML audio playerを再生し、音量`0.4`とミュート`0`をそれぞれ確認した（計8ケース）。UIの数値だけで成功と判断していない。
- 確認ダイアログと取消をChromeで確認。logout成功/失敗・重複防止・認証前routeへの遷移は注入した認証actionを使う自動テストで検証。**実FirebaseアカウントのChrome logoutは未確認**。
- native端末では未検証。通知機能および正式なprivacy/terms文書は未提供。localhostのportが違うと設定保存領域も異なる。

## 9. 原本Figmaとの対応

背景、戻る・各項目アイコン、sliderつまみ、角丸カード、色、余白は原本を使用する。ニックネームは既存FirebaseユーザーのdisplayNameを編集できる同じ角丸フィールドとし、欄内に保存チェックを配置する。未ログインのUIプレビューでは読み取り専用。未設定時は「未設定」とする。Volumeの音符アイコンでミュートを切り替える。Privacy information内に未提供のプライバシーポリシー・利用規約を案内する。Auto Playは原本のハート付きトグルを操作可能にし、ON/OFFと保存済み値を表示する。例示のSumudu・70%・ONを実データとして固定しない。文字拡大時はカードが縦方向に伸びてスクロールする。完全なpixel一致は主張しない。

最終Figma照合: 390×844で原本背景・専用アイコン・カード配置を実Chromeに表示し確認。320×568でも情報項目へスクロール可能。原本SVGのdrop-shadow filterはflutter_svg非対応のため、sliderつまみのみ原本SVGをChromeでPNG化し影を保持した。原本SVGも保存している。

## 10. 選択した音声の自動再生

ローカルdebugの既存PetRadioPreviewScreenに接続する。選択したstoryId・revisionの検証済み音声の読み込み後、保存値がONなら入室につき一度だけ再生を試みる。公開ゲート・hash照合・音声選択は変更しない。読み込み再試行、設定変更、再生完了では自動再生を繰り返さない。ユーザーが既に手動再生/一時停止/seekした場合、その操作を優先する。退出、別routeへの移動、読み込み世代の変更後は開始しない。

口の動きに使うデータは音声とは独立して取得する。取得に失敗した場合や15秒以内に取得できない場合も、口を閉じたまま音声を再生できる。別の物語や改訂版に切り替えた後は、以前の取得結果を反映しない。

ミュートと自動再生は、設定の読み込み後にTabキーで選択できる。フォーカスを枠で示し、Enterキーまたはスペースキーで切り替える。

ブラウザ/OSが自動再生を拒否した場合は、再生中の表示を解除し、「自動再生できませんでした。再生ボタンを押してください。」を表示し、同じ音声の手動Playを維持する。ブラウザのセキュリティ制限を変更したり、強制解除する実装は行わない。将来のproduction cloud playerは未実装であり、その接続を完了扱いにしない。

参考: [Firebase公式プロフィール更新](https://firebase.google.com/docs/auth/flutter/manage-users)、[公式Auth Emulator接続](https://firebase.google.com/docs/emulator-suite/connect_auth)。Chromeの独立profileとローカルAuth Emulatorで保存・再読み込み・別ユーザー分離を検証する。これは本番Firebaseアカウントでの確認とは区別する。

### 追補の検証結果（2026-12-15）

- Full Flutter suite: **701 passed / 3 skipped / 0 failed**。`flutter analyze --no-pub`: **No issues found**。
- 独立Chromeと実Firebase Auth SDK＋ローカルAuth Emulatorを使用し、nickname保存、Home表示更新、reload復元、2ユーザーのプロフィール分離を確認。本番Firebaseプロジェクトのユーザー更新は未実行。Emulator設定・検証hostは一時フォルダのみで、main.dart/Firebase設定は変更していない。
- 同じブラウザoriginでAuto Play ON/OFFのreload復元を確認。ONではCat/Rabbit/Dog/Dolphinすべての実HTML audioがstory選択後に開始した。OFFでは自動開始せず、Playで開始した。
- ブラウザ拒否、退出中のロード、遅延した設定読み込みが手動Pauseを上書きしないことはfake transportの自動テストで検証。すべてのブラウザ/OSの自動再生ポリシーを実機確認したとはしない。
- 本番アカウントでの最終確認: 8891にログインし、設定のnickname欄のチェックで保存→戻ってHomeの名前確認→reloadして復元確認。自動再生ONでstoryを選択し、OFFで手動再生になることを確認する。
