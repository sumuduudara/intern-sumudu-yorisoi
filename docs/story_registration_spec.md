# Issue #46 ストーリー・音声データの登録と公開

## 実装範囲

[Issue #45のローカルレビュー一式](production_audio_lipsync_spec.md)を登録の入力とする。実データ24話について、原稿ID・版・感情・ペット・本文と読みのSHA-256、MP3・音素・振幅データのSHA-256、再生時間、同梱ファイル一覧を読み取り専用で照合した。原本は変更せず、実データは公開・登録していない。

既存のStory List、Figma画面、デバッグWAV再生、従来の同梱MP3参照を維持する。本Issueで通常画面に追加したのは、公開済みFirestore音声の参照を選択先へ引き渡す契約まで。再生はIssue #47、口の描画はIssue #48で扱う。

## 保存先と無料枠

[Issue #14の保管仕様](audio_storage_spec.md)を参照した。承認済みファイルだけを同梱する方式は小規模で簡単だが、配布済みアプリ内のファイルをFirebaseルールで取得制御できない。Cloud Storage for FirebaseにはBlazeが必要。Supabaseを使う場合はFirebase Authとの照合を行う別サービスが必要になる。今回の24話は、既存のFirestoreとFirebase Authで認可を一元化するため、Firestoreのバイナリフィールドを利用する。請求設定、Cloud Storage、外部サービスには変更を加えない。 [Cloud Storageの請求要件](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024)

1話あたりMP3を3つの連続したバイナリ文書に分け、音素とエンベロープを1文書ずつ登録する。各文書のデータ上限は768 KiBで、Firestoreの1 MiB文書上限に余裕を持たせる。大容量フィールドのインデックスを除外する。24話の音声と同期データは合計約45.7 MBで、Firestoreのメタデータやインデックス分は別途必要。全データ取得は1話で5文書以上を読む。公開判定時のルール内参照や一覧読み取りも使用量に含まれる。第三者が同時に多数再生する用途やストリーミングには、利用量を計測して承認済みの別方式へ移行する。 [文書サイズ制限](https://firebase.google.com/docs/firestore/quotas)

Firestoreの無料枠は対象データベース1つで、保存1 GiB、読み取り50,000件/日、書き込み・削除各20,000件/日、転送10 GiB/月。既存のアプリ利用分と共通であり、常時無料や大規模配信を保証する数値ではない。24話の初回登録は候補24文書とデータ120文書、承認24文書、公開24文書が目安。無料枠の超過時には利用を止め、請求設定の変更は別途判断する。 [Firestore料金と無料枠](https://firebase.google.com/docs/firestore/pricing)

## 状態・参照・権限

| 状態 | 保管場所と読み取り条件 |
|---|---|
| 登録済みドラフト | `storyCandidates/{buildId}` と `parts/{part}`。制作担当の登録のみ。一般利用者は原稿・音声・同期データとも取得不可 |
| 承認済み・未公開 | `storyApprovals/{buildId}` に、登録担当と異なるレビュアーのUID、本文・MP3のハッシュ、サーバー時刻を保存。一般利用者への公開条件は成立しない |
| 公開 | 公開担当が `stories/{storyId}` に承認された候補を反映。公開担当とレビュアーは別UID。ライブラリーが `approved`、本文承認済み、音声 `ready`、`isActive=true` の全条件で取得可能 |
| 非公開化 | 対象ストーリーの `isActive=false`、またはライブラリーを `draft` に戻す。以降の一般利用者のサーバー読み取りを拒否する |

`buildId` は `{storyId}_rNNN_{configurationSha256}`。公開ドキュメントの `audioDelivery` に、対象版のbuild ID、MP3全体のハッシュ、クレジット、分割ごとのSHA-256とサイズを保持する。音声・音素・振幅を示す文書IDは `mp3_0`、`mp3_1`、`mp3_2`、`phonemes`、`envelope`。時間はIssue #45のデコード実測値（秒）。Storage URLやトークンは登録しない。

[Firestoreルール](../firestore/story.rules)はログイン済み利用者に、現在公開されているbuildの指定文書だけを許可する。データ領域の一覧取得は不可。登録・承認・公開はFirebase Authの独立したカスタムクレーム `storyRegistrar`、`storyReviewer`、`storyPublisher` に限定する。候補、メディア、承認記録はクライアントから更新・削除不可。通常のアプリユーザーは管理操作を実行できない。

ルールはデータを公開状態と版に結び付け、SHA-256の再計算は登録・承認・公開ツールで行う。後続の取得側も検証契約を引き継ぐ。公開済みのファイルを利用者が取得済みの場合、サーバーでの非公開化はその端末に保存済みのコピーを消す機能ではない。管理者権限やIAMでルールを迂回して編集した場合の整合性は、管理ツールによる操作と同等には扱わない。

## 実行手順

1. **ローカル照合だけを実行する。** 次のコマンドはFirestoreに接続しない。出力に原稿が含まれるため必要時だけローカル一時領域へ保存する。

   ```bash
   BUNDLE="$HOME/Yorisoi_Local_Story_Audio/issue45-production-review"
   python3 -B tool/story_registration_plan.py "$BUNDLE" > /tmp/yorisoi-registration-plan.json
   python3 -c 'import json; print("\n".join(r["buildId"] for r in json.load(open("/tmp/yorisoi-registration-plan.json"))["stories"]))'
   (cd "$BUNDLE" && shasum -a 256 -c SHA256SUMS)
   ```

2. **実データの登録・公開とは分けて、エミュレーターで合成データを確認する。** Node 20以降、Firebase CLI対応Java、Firestore Emulator、Python 3.9以降、FFmpegを用意する。

   ```bash
   npm install --prefix /tmp/yorisoi-rules-deps firebase@11 @firebase/rules-unit-testing@4
   export NODE_PATH=/tmp/yorisoi-rules-deps/node_modules
   export YORISOI_FFMPEG="$(command -v ffmpeg)"
   firebase emulators:exec --only firestore --project demo-yorisoi-rules \
     --config firebase.story-rules-test.json \
     'node --test --test-concurrency=1 tool/firestore_rules_test.cjs tool/story_registration_rules_test.cjs'
   ```

   合成データの全8感情について登録、審査、公開後の一覧、MP3と同期ファイルの再構成を確認する。未認証・下書き・承認待ち・公開停止・旧版への直接アクセスも確認する。Flutterの通常一覧では誤った参照を除外し、公開済みのペットと再生情報を既存の選択先に渡す。ネットワークや権限エラーは既存のエラー・再試行表示を使い、正常な0件と区別する。他の感情やサンプル音声で補わない。

3. **本番操作は承認取得後に担当者が実施する。** 事前に、対象環境でのFirestoreルールとインデックス、管理用クレーム、対象プロジェクトのAuth / App Check要件を個別に検証する。以下は実行例。今回の実データに対しては実行していない。認証設定と担当者の短命なCustom Tokenは、管理者が各担当者へ安全に渡し、`YORISOI_FIREBASE_CONFIG` と `YORISOI_STORY_CUSTOM_TOKEN` に設定する。トークンをコード、引数、ログへ書かない。

   ```bash
   # 担当者ごとに認証情報を切り替えて1ビルドずつ実行
   node tool/story_registration.cjs register "$BUILD" --bundle "$BUNDLE" --project "$PROJECT" --confirm "register:$BUILD"
   node tool/story_registration.cjs approve "$BUILD" --project "$PROJECT" --confirm "approve:$BUILD"
   node tool/story_registration.cjs publish "$BUILD" --project "$PROJECT" --confirm "publish:$BUILD"
   node tool/story_registration.cjs open-library current --project "$PROJECT" --confirm open-library:current
   ```

登録と5分割データはトランザクションで一括作成する。同一内容への再実行は変更なしで終わり、異なる内容は拒否する。公開を置き換える場合は明示的な `unpublish` を先に実行し、より新しい版を `--previous-build` で旧buildを指定して公開する。同一版への別のMP3のすり替えは禁止。停止操作は `unpublish <buildId>`、または `close-library current`。いずれも公開操作と同様にプロジェクト指定と確認文字列が必要。

## 検証と残作業

- Issue #45候補24件を入力検証し、MP3・音素・振幅とmanifestの73 SHA-256項目を照合した。
- Firestore Security Rulesは既存テストと新規の実エミュレーター試験で確認した。Issue #14のStorageルールは別のエミュレーターで回帰確認した。Firestoreルール32件、Storageルール17件、Python 108件が合格。Flutterは790件合格・既存スキップ3件・失敗0件。Flutter analyzeとgit diff --checkは指摘なし。
- 本番デプロイ、実データ登録、実ユーザーの権限・インデックス・App Check、クラウド配信の性能は未検証。MP3の全編試聴、日本語・安全性・権利とクレジットの確認、メンター承認が残る。Issue #44・#45の承認が完了するまで、実データを公開しない。
