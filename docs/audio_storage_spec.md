# Issue #14 — Google Cloud Storage音声ファイル管理仕様

作成・公式資料確認日：2026-12-07。仕様版：`yorisoi-audio-storage-spec-v1`。
対象は将来の管理・取得契約とoffline検証。**bucket作成、billing有効化、upload、rules deploy、
既存Firebase設定変更、音声生成、原稿承認・公開を行わない。**

## 1. 既存構成と採用境界

実装確認先：`lib/main.dart`、`lib/domain/stories/story.dart`、
`lib/repositories/firestore_story_repository.dart`、`firestore/story.rules`、
[Issue #4方針](api_service_policy.md)、[Issue #11](story_data_management_spec.md)、
[Issue #13](story_audio_generation_spec.md)、[Version C](voicevox_story_audio_preview.md)。

- Firebase初期化→既存App Check初期化→Auth session復元という起動順を維持。
- 確定済みMVPはFirestore metadata + **bundled MP3 assets**。Storageは費用未承認で保留。
- 現在の24音声はVOICEVOX Version Cの**repo外WAV / localhost debug専用**。
  原稿、WAV、envelope、4pet animation、Home/Story List/Pet Radioやbackupを変更しない。
- `firebase_options.dart`のstorageBucket文字列は設定値であり、実bucketの存在・利用権限・
  課金状態の証明ではない。値・API keyをこの仕様へ転記しない。
- `firebase_storage`依存は現在ない。`firebase.story-data.json`はFirestore用。
  今回SDK追加、cloud用adapter、既存`firebase.json`へのStorage設定追加はしない。

Cloud移行は別途費用・設計承認後の段階導入であり、bundled MVPを暗黙に置換しない。

## 2. Cloud Storage for Firebase / Google Cloud Storage

Cloud Storage for FirebaseはGCS bucket上のobjectをFirebase SDK/Auth/Security Rulesで扱う経路。
別々に同じMP3を二重保存する製品構成ではない。

```text
制作担当者：事前TTS → 全文/権利/音声review → offline契約検証
  → [将来・承認後] IAM認証の管理toolでimmutable MP3をupload
  → source/config/audio hash・generation・decode/durationを照合
  → release担当者がFirestoreの採用版metadataを公開

Flutter：Firebase Auth → Firestoreの公開storyを最大3件選択
  → audio source resolver → 認証付きStorage SDK download
  → hash確認済みの一時bytes/file → player
```

- 制作・upload・削除は管理者の別workflow。利用者sessionからTTSやuploadを呼ばない。
- GCS IAM/Admin SDK経路にFirebase Storage Rulesが適用されると仮定しない。
  管理者IAMと、end-user SDKに適用するRulesを両方設計する。
- GCS RESTを公開URLで直接再生するとFirebase Auth/Rules境界を外れる場合がある。
  signed URLやdownload tokenをcatalogへ保存する方式は本案では採用しない。

## 3. MP3の配置・命名・既存互換

bucket名は未設定。既存Firebase default bucket名を推測して作成しない。

```text
gs://<approved-bucket>/
  audio/ja-JP/{emotion}/{petType}/{storyId}/rNNN/{configurationSha256}/
    {storyId}_rNNN.mp3
  staging/...       # 将来の管理者用。end-user read/list/writeは全面禁止
```

例（配置規則のみ。実MP3が存在するという意味ではない）：
`audio/ja-JP/sad/cat/sad_cat_001/r002/<64桁configuration hash>/sad_cat_001_r002.mp3`。

- emotion→petは既存の8対応を固定：sad/lonely→cat、anxious/stressed→rabbit、
  angry/happy→dog、calm/other→dolphin。各感情2〜3話、既存候補は3話ずつ。
- story IDの番号は再採番しない。`lonely_cat_004`等の既存IDもそのまま使用。
- filenameはIssue #13の`{storyId}_rNNN.mp3`と同じ。rNNNは本文revisionで、最低3桁zero-pad。
  同じ本文でもvoice/encoding設定が変われば別configuration hash directoryへ保存する。
- `configurationSha256`はIssue #13のMP3生成request identityを使用。
  同設定は同hashだが、provider更新を越える音声bytesの完全一致は保証しない。
- `assets/audio/{storyId}_rNNN.mp3`は**ローカルasset path**、`audio/ja-JP/...`は**bucket内object path**。
  `gs://...`、HTTPS URL、token URLをasset pathへ入れない。`..`、query、percent-encoding、
  任意filename、WAV拡張子への置換はvalidatorで拒否する。
- 現在のVOICEVOX WAVをMP3と拡張子だけ変えてuploadしない。MP3制作・conversion・
  新しい設定hash/許諾/全編reviewは別工程。今回既存音声を変換しない。

## 4. metadata契約と移行計画

管理用object descriptor：`yorisoi-audio-object-v1`。
[空のplanning template](audio_storage_plan_template.json)とvalidatorを参照。

| field | 内容 |
| --- | --- |
| storyId / emotion / petType / revision | Issue #11の識別子・対応を維持 |
| audioStorage.schemaVersion | `yorisoi-audio-object-v1` |
| bucket | 承認済みbucket名のみ。planning中はnull可。URLではない |
| objectPath / revisionTag | 第3節の完全一致path、例`r002` |
| sourceRevision / sourceContentSha256 | 元原稿のrevisionと本文SHA-256 |
| configurationSha256 / audioSha256 | 制作条件hashと実MP3 bytesのhash。別物 |
| generation | upload後にGCSが返す正の十進**文字列**。Web数値丸めを避ける |
| sizeBytes / durationSeconds | 最大10 MiB、実測0超600秒未満。未生成はnull |
| contentType | `audio/mpeg`。MIMEだけでMP3と認定しない |
| cacheControl | `private, no-store, max-age=0` |
| audioStatus / audioApproved | not_generated / in_review / ready / rejected。ready時だけaudioApproved=true |

generation・audio hash・size・durationは未生成ならすべてnull。
readyには実測値とbucketが必須。承認flagをvalidatorが変更することはない。
planning rootの`sourceArchiveCanonicalSha256`はkey順正規化JSONのfingerprintであり、
VOICEVOX manifestのraw file bytes hashとは比較しない。本文hashは既存Issue #13のものを維持。

### 既存Story / Firestoreとの互換性

現在の`Story.fromJson()`はasset pathを厳格に検証し、token/queryなしHTTPSをlegacy JSON用に
許容するが、Firestore repositoryは**audioPathあり・audioUrl=nullのbundled MP3のみ**を採用する。
`Story.toJson()`は未定義の`audioStorage`を保持しない。新fieldだけを書いても現appはcloud再生しない。

将来は別のschema版または明示audio source discriminatorを追加し、以下を同時に実装する：

1. asset / firebase_storageを区別するtyped source modelとserializer。
2. `audioStorage`、本文`contentSha256`、generation/hashの検証とFirestore adapter更新。
3. bundled版は現状のまま、cloud版だけresolverへ渡すrepository契約と存在確認。
4. 公開server metadataから認証付きdownloadを行うresolverとplayer lifecycle/cache tests。
5. Firestore/Storage Rulesのemulator・staging検証後にだけ別承認でrelease。

本Issueで既存model/repository・Firestore schemaVersionやRulesを変更しない。

## 5. 公開と人の承認

Storageへのuploadや`audioApproved=true`だけでは公開しない。必要な条件：

- `storyLibraries/current`：publicationStatus=approved、language=ja-JP、schemaVersion=yorisoi-story-data-v1。
- story：isActive=true、humanApproved=true、approvalStatus=approved_text、audioStatus=ready。
- audioSourceRevision=revision、audioStorage.sourceRevision=revision、本文hash一致。
- descriptor：audioApproved=true、audioStatus=ready、path/revision/hash/size/generation整合。
- 原稿の安全性・日本語・権利・読み、MP3 decode、全編聴取、voice利用条件・creditを人が確認。

現libraryはdraft、24候補も未承認。Version C設定を利用者が選んだことは原稿/音声公開の承認ではない。
planning toolは全24件をnot_generated/falseの予定参照として出力し、実WAVの存在をMP3生成成功へ
変換しない。アップロード権限・公開権限を発行する機能はない。

## 6. 権限・Rules案

| actor | 許可方針 |
| --- | --- |
| 未認証user | get/list/create/update/deleteすべて拒否 |
| Firebase Authで認証した利用者 | 公開済みmatching objectのgetのみ。list/write/delete拒否 |
| clientのadmin custom claim保有者 | client uploadも拒否。claimだけで制作経路にしない |
| 制作管理者のIAM identity | 対象bucket/prefixに限定したcreate/read。公開metadata更新とは職務分離 |
| 廃止担当者のIAM identity | 別の明示承認でgeneration指定delete。管理者全員へ広いOwner権限を配らない |

将来のIAMはADC/短期credentialを管理環境だけで利用する。service account JSON、
署名鍵、tokenをFlutter/repoへ入れない。objectCreatorを基礎としたcreate-only設計とし、
検証read/copy等は必要な権限だけ追加する。overwrite/delete権限は通常の制作identityに付けない。
[公式IAM role](https://cloud.google.com/storage/docs/access-control/iam-roles)で実際の権限を再確認する。

`storage/audio.rules`は**未配備の将来template**。client writesとlistを拒否し、
認証＋library公開＋story公開＋descriptor/path/MP3 metadataの一致があるgetだけを想定する。
draft/staging/未知pathはdefault deny。objectのcustom metadataに書いたapproval値だけでは許可しない。
RulesはMP3 bytesのdecode/hashを計算できないので、管理toolとdownload後のclient検証が必要。
revisionTagの数値との厳密な対応も管理validatorで保証する。

Rules内のFirestore参照はdefault databaseのlibraryとstoryの**2 documents**まで。
これらもFirestore quota/課金の対象であり、cross-product権限の初回設定が別途必要。
他database、bucket存在、認可の本番動作を確認したとはしない。
[公式cross-service条件](https://firebase.google.com/docs/storage/security/rules-conditions)を参照。

- Storage Rulesは条件がORで組み合わされる。末尾のdenyは別の広いallowを取り消さない。
  既存公開ruleとの安易な併合は禁止し、全体をemulatorで確認する。
- 将来bucketを選ぶ際はpublic access prevention、IAM/ACL、uniform bucket-level access、
  App Check、CORSを個別reviewする。Firebase Rulesだけでpublic IAMやtoken URLを保護できるとしない。
- 既存Gemini App Check設定・enforcementは変更しない。将来StorageのApp Check検証を別途行い、
  Auth/Rulesの代替にしない。今回はその設定を有効化しない。

## 7. Flutterからの安全な取得（将来実装）

1. 現在userを確認し、SDKのAuth token更新を利用。anonymous/public downloadを許可しない。
2. Firestore serverから公開gateと採用revisionを再確認。permission/失効/draftをoffline fallbackで隠さない。
3. allowlistのbucketをアプリ側設定と照合し、validated object pathだけを`ref(path)`へ渡す。
4. Webは認証付きFirebase Storage SDK `getData(10 * 1024 * 1024)`で取得。
   memory負荷を制限し、1話ずつ取得する。nativeはprivate cacheへの`writeToFile()`を候補とする。
5. size/hash、実metadata generation、source revision、MP3 decode/durationを照合。
   取得中にreleaseが変わった場合もplay前にserver gateを再確認し、不一致なら破棄。
6. Webでは検証済みbytesを一時Blob URLへ変換してplayerへ渡し、nativeではprivate fileを渡す。
   Home/Back/logout/disposeでplayer停止、download cancellation、Blob URL解放を行う。

これはAPI呼出し順の仕様であり、`firebase_storage`を今回実装したという意味ではない。
[公式Flutter download](https://firebase.google.com/docs/storage/flutter/download-files)が
示すようにgetDataは全bytesをmemoryに置くため、無制限downloadをしない。

`getDownloadURL()`の長期共有可能なtoken URLをFirestoreへ保存したり、
署名URLを恒久metadataとして発行したりしない。`just_audio.setUrl()`にgs://を渡さない。
Webのaudio elementがFirebase Auth headerを自動付与すると仮定しない。
将来Web SDK downloadで必要なCORSは承認済みapp origin/必要methodだけを検証し、
本番でlocalhost/debug originを広く許可しない。今回はCORS変更をしない。

## 8. cache / invalidation / offline

- object metadataはprivate/no-store/max-age=0。public CDN/browser shared cacheへ出さない。
  初期cloud版はWeb memory内の1話分だけ。Service Worker/IndexedDBへ音声を保存しない。
- nativeのprivate session cacheは最大4話/40 MiB、LRU、15分TTLを初期案とする。
  再起動・logout・user変更でpurge。copyされたbytesを完全に回収できるDRMではない。
- keyはuser namespace + bucket + objectPath + generation + audioSha256。
  利用者IDや署名URLをログへ出さず、cache filenameにはdigestだけを使う。
- cache hitでもplay/replay前に最新server gateを確認。revision/config hash/generationが変われば
  旧entryを使わない。network不通ならcloud音声の**新規playを許可しない**。
- 再生中に通信が切れた場合、取得済み1話のbufferは完了まで再生可能とする。
  logout/明示撤回通知では停止・破棄。offline中の即時撤回や既に保存されたbytesの回収は保証しない。
- 長期offline配信が必要なら別の明示的な許諾/失効方針を設計する。現bundled MVPのoffline挙動は変えない。

[公式cache制御](https://cloud.google.com/storage/docs/caching)：no-storeとno-cacheは別物。
認証されたbytesを明示的に保持するapp private cacheはHTTP shared cacheと分離して扱う。

## 9. upload・差替え・version・削除

費用/権利/対象bucket/担当者が承認された**将来の管理手順**：

1. 原稿・音声reviewとIssue #13のhash/config検証。未承認物はstaging相当で非公開。
2. MP3をdecodeして実測size/duration/SHA-256、source revisionを記録。
3. object名未存在のprecondition（`ifGenerationMatch=0`）でcreate。
   同じpathの既存objectはhash/記録を照合して再利用するか停止。無条件overwriteしない。
4. upload後のgeneration/hash/custom metadataを照合し、末尾欠損やWAV偽装を拒否。
5. 人のrelease review後、Firestore transactionで採用版referenceと承認metadataを切替。
   GCS uploadとFirestoreは横断atomicではない。upload→検証→metadata公開の順を守る。
   失敗したupload済み未参照objectは非公開のorphanとして記録し、自動publishしない。
6. 本文変更はrevision増加＋全承認やり直し。voice/encodingのみの変更は同revisionの別config hash、
   新しいaudio reviewとgenerationを使用。filename規則は同じでもdirectoryが異なる。
7. rollbackは以前に承認した、まだ存在するdescriptorへのmetadata切替。古い承認を新しい本文へ流用しない。
8. 廃止は先にisActive=false等で非公開化し、cache/client影響を確認。
   最低30日を初期grace案とし、参照がないgenerationだけ別担当者が条件付きdelete。
   soft delete/versioningの保持・復旧・費用は別承認する。今回それらを有効化しない。

現WAV/envelopeとbackup、旧configuration directoryはこの削除対象ではない。
生の利用者入力、email、UIDをobject名や音声metadataへ保存しない。

## 10. 料金・billing（2026-12-07公式確認）

**Spark/Cloud Billing未承認の現在はlive Storage利用を保留する。**
Firebase FAQではBlaze要件は2026-02-03から適用済み。
新bucketのprovisionだけでなくStorage資源のread/writeアクセス維持にもBlazeが必要。
無料利用量があることはbilling不要を意味しない。
[Firebase公式FAQ](https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024)

| 区分 | 公式料金表の無償利用量等（条件付き） |
| --- | --- |
| legacy `*.appspot.com` | 保存5 GB、download 1 GB/日、upload 20,000/日、download 50,000/日。超過例：$0.026/GB保存、$0.12/GB download、$0.05/10K upload、$0.004/10K download |
| 新形式`*.firebasestorage.app`・追加bucket | GCS料金。Always Free対象regionでStandard 5 GB-month、Class A 5,000/月、Class B 50,000/月等 |
| Always Free region | US-WEST1 / US-CENTRAL1 / US-EAST1で合算。東京/大阪を対象と仮定しない |
| eligible data transfer | 北米から各対象宛先へ100 GB/月（Australia/Chinaを除く）等。経路・宛先条件を確認 |

[Firebase料金表](https://firebase.google.com/pricing)、
[GCS料金・無料枠](https://cloud.google.com/storage/pricing)を併読。
regional storage/class、operations、egress、cross-region、backup/version保持が費用要因。
Firestore default databaseの所在地からbucket所在地を自動決定しない。
日本regionの単価は公式region選択/通貨SKUで別途確定する。US既定表示を日本の単価として転記しない。

見積りは実MP3 bytes×採用/保持版数のGB-month、Class A/B件数、download bytes×user回数、
経路別egress、Rules経由Firestore read数を分ける。24話が小さくても利用者数/再取得で費用が増える。
10 MiB×24=240 MiBは1版の安全上限例であり、実生成容量や請求見積りではない。
予算alertは停止上限ではなく、最大downloadサイズやapp cacheも請求のhard capではない。
[Firebase費用監視](https://firebase.google.com/docs/projects/billing/avoid-surprise-bills)

この作業でConsoleのbilling/実bucket/IAM/quotaへ接続・確認していない。
最新単価・実region・利用量・権利・費用許可を担当者が確認するまでcloud作成/取得/uploadを行わない。

## 11. error処理

| 状態 | 将来UI / 制御 |
| --- | --- |
| unauthenticated / expired session | 停止・cache破棄、既存login導線。password/tokenをログに出さない |
| unauthorized / library draft / withdrawn | 再生不可。公開gateを緩めず、別draft/公開URLへfallbackしない |
| object-not-found | 準備中と安全なretry。別storyや共有sampleを代用しない |
| network / retry-limit-exceeded / quota | 一回のユーザーretry。無限再試行・自動TTS生成なし |
| cancellation / Home / logout | task取消、player停止、Blob/file handle解放。late completionを捨てる |
| revision/hash/generation/MIME/size mismatch | bytesを破棄して再生しない。安全なintegrity error codeのみ |
| decode/duration failure | 音声準備中。検証済みmetadataへ偽装しない |

ログはstory ID/revision・safe code程度。本文、感情入力、account情報、API key、
download token、署名URLやAuthorization headerは記録しない。

## 12. ローカル検証・残る検証

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/validate_audio_storage_plan.py
python3 -B -m unittest discover -s tool/tests -p 'test_audio_storage_plan.py' -v
```

最初は実際の24draftとIssue #13 Google MP3 profileから予定pathを計算するだけ。
`cloud_requests=0 / generated_audio=0 / output_files_written=0 / upload_allowed=false`。
templateは空、bucketはnull、billingAuthorized=false。stdoutに本文・credentialsを出さない。
不正JSON、重複、path traversal、対応不一致、revision/hash/ready metadata不整合をnonzeroで拒否。

testsの`can_read()`は純粋な**仕様oracle**で、承認済み条件を表すtest-only metadataを使う。
本番認可/実Auth/SDK接続やStorage Rulesコンパイルの証明ではない。
`storage/audio.rules`は未配備・Firebase config未接続。新しいcloud-ready文書も作らない。

後続のlocal Rules emulator matrix：未認証/認証get、draft library、未承認story/audio、
別感情/path/revision/hash、欠落Firestore document、list、admin claim付きclient全writes、
size/MIME不正、default denyを実Storage emulatorとFirestore emulatorで検証する。
承認後のstagingではSDK Auth/App Check、cross-service IAM、CORS、実MP3 integrity、
cache失効・logout・Home・実機を検証する。これらは今回未実施で、templateのdeploy条件である。

### 要件の完了範囲

architecture、folder/name互換、認証付き取得案、admin/client権限、Rules案、cache/失効、
version/削除、既存公開gateとmigration、公式料金・billing、errors/offline test戦略を定義。
offline validator/tests以外のStorage runtime実装・live音声配信を完成と報告しない。
現在のMVP、24WAV/envelope、4pet animation、UI、Firebase settings、既存未commit作業を維持する。

## 13. 今回の検証結果（2026-12-07）

### 利用者による追加検証（報告結果）

- Issue #14 offline tests：**16/16 passed**。
- Flutter analyze：**No issues**。
- Full Flutter tests：**541 passed / 3 skipped / 0 failed**。
- Manual browser regression check：**passed**。

以上は利用者が実施し、報告した結果。この文書更新では開発者による再実行はしていない。
既存アプリのbrowser回帰確認は、実Cloud Storage接続やStorage Security Rulesの検証を意味しない。
**Live Cloud Storage、Security Rules deployment、native-device verificationは引き続き未検証。**
以下の初回検証の制限とRules templateの未認定状態を維持する。

### 初回実装時のローカル検証（開発者実施）

- 新規Issue #14 offline tests：16 passed。
- Python全regression：69 passed（既存53 + 新規16）。provider応答は既存のfake/local fixture。
- `flutter analyze --no-pub`：No issues found。
- 既存Story model / Firestore repository / local audioのfocused Flutter tests：74 passed。
  全Flutter suiteやlive Firebaseを今回再実行したという意味ではない。
- 実24draftのplanning CLI：24予定path、cloud requests/audio generation/file writesはすべて0、
  upload/publication allowedはfalse。
- Storage Rules emulator/compiler、実bucket認証・download、IAM/CORS/App Check、
  cache付き実再生・native device検証は未実施。Rules templateはdeploy-ready認定ではない。

実行command：

```sh
python3 -B -m unittest discover -s tool/tests -p 'test_*.py' -v
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 --reporter expanded \
  test/story_data_test.dart \
  test/firestore_story_repository_test.dart \
  test/local_story_audio_test.dart
```

## 14. 追加提案：初期cloud providerをSupabase Free Storageにする

追加設計・公式資料確認日：**2026-12-07**。
第1〜13節のGCS仕様、v1 template、`storage/audio.rules`、過去の検証結果はそのまま保存する。
追加案の優先順位は「現在のbundled MVPを維持 → 別途承認後にSupabase Freeを試験導入 →
必要なら将来GCSへ移行」。Supabaseを既に導入・接続したという意味ではない。

- Authと利用者sessionは**既存Firebase Authentication**、公開metadataの正本は**既存Firestore**。
  Supabase Authへユーザー/passwordを移さず、Postgresへ公開判定の正本を二重管理しない。
- Supabaseは将来のMP3 bytes置場と認可brokerの候補。Gemini/STT/TTSの実行先を変えない。
- proposed bucketは`yorisoi-audio`、**private**。作成・upload・account接続は今回行わない。
- cloud化しても、draft原稿・未承認音声が本番Story Listへ出ない条件は変わらない。
  現24候補とVersion C WAV/envelopeはlocal debugのまま。
- 「zero-cost」はFree枠内の試験運用提案。無制限配信・将来料金不変・本番SLAの保証ではない。

## 15. Supabase Freeの公式上限・運用条件

| 項目 | 確認値 / この設計への影響 |
| --- | --- |
| Free基本料金 | $0/month |
| file storage | 1 GB。過去revisionも含め容量管理 |
| uncached / cached egress | 5 GB / 5 GB。別枠であり、10 GBを自由に振替できない |
| upload上限 | Freeでは1 file最大50 MB。本案はさらに最大10 MiBのMP3に制限 |
| Edge Functions | 500,000 invocations含む。broker再試行も消費対象として監視 |
| database | 500 MB。本案はstory本文/metadataをPostgresに複製しない |
| Third-party Auth | 50,000 MAU含む（後述の任意連携を採用する場合） |
| project / inactivity | active projects最大2。1週間非稼働でpause対象 |
| availability | Freeにuptime SLAなし。pause/quota/network時に安全な未配信表示が必要 |

出典：[Supabase公式Pricing](https://supabase.com/pricing)、
[file limits](https://supabase.com/docs/guides/storage/uploads/file-limits)。
価格は実導入直前にも再確認し、自動upgradeや有料planへの移行を実行しない。

Storage容量はorganization単位の使用量を確認し、GB-hoursで集計される。
後から削除しても当月の利用量が即時ゼロにはならない。
[公式Storage size](https://supabase.com/docs/guides/platform/manage-your-usage/storage-size)

egressはStorageだけでなくAuth/DB/Edge等の共通枠に関係する。
private broker配信でcached枠が使えると見込まない。Storage→broker→clientの転送について
二重計上されないとは断定せず、承認後の少量stagingで各経路の実測が必要。
[公式egress](https://supabase.com/docs/guides/platform/manage-your-usage/egress)

運用提案：使用量を週次確認し、内部警戒値をstorage 600 MB / uncached egress 3 GB /
Edge 300,000 callsに設定する（公式上限ではない）。近づいたら新規uploadを止め、
管理者へ通知して計画を再評価する。有料upgradeで自動回避しない。
24×10 MiB=240 MiBは1版の最大値例。実MP3は未生成なので、収容数/配信回数を実績として報告しない。
backupを無制限にcloudへ複製せず、既存local backupを保護する。
Firebase Auth/Firestore自身の既存quotaも別途消費し、Supabase Freeでそれが無制限になるわけではない。

## 16. Firebase Auth・Firestoreを維持するprivate認可設計

### 16.1 採用案：Firestore gateを確認するaudio broker

Supabase RLSはFirestore Rulesを自動実行しない。
「ログイン済みならbucket全体をSELECT可」は採用しない。draftや取り下げたrevisionを漏らすため。
公開状態のPostgres mirrorだけを信用する案も、同期遅延時の誤公開を防げないため初期案にしない。

```text
Flutter: Firebase session → storyId + revisionを指定
  → HTTPS audio broker（将来のSupabase Edge Function候補）
      1. Firebase ID token / App Check tokenを検証
      2. 呼出者のFirebase ID tokenでFirestore server read
      3. current library + story + revision/hash/audio approvalを再確認
      4. server側のprivate Storage clientで特定objectのみdownload
      5. 最大bytes / SHA-256等を検証しMP3 bytesを返す
  → Flutterでもhash確認 → 一時Blob/private file → 既存player
```

brokerは利用者指定のURL/bucket/pathを受理しない。`storyId`と正整数revisionだけを受け、
設定済みFirebase project/databaseとFirestoreの正本descriptorから取得先を決める。
provider/project/bucketはserver allowlistに完全一致させる。外部redirectは拒否しSSRFを防ぐ。
Firebase ID tokenをSupabase Storageへそのまま転送する案ではない。

認証の必須条件（将来実装・未検証）：

1. maintained JWT libraryでGoogle公開鍵による署名検証。`alg=RS256`、正しい`kid`、
   pinned Firebase projectの`aud`/`iss`、非空`sub`、`exp`/`iat`/`auth_time`を検証する。
   JWT payloadのbase64 decodeだけでは認証にならない。鍵のcache expiry/rotationも扱う。
   [Firebase公式ID token検証](https://firebase.google.com/docs/auth/admin/verify-id-tokens)
2. ID tokenはHTTPSのAuthorization headerだけ。URL/query/logに入れない。
   Firebase App Checkも別に署名・期限・対象project/appをserver検証する。Authと代用しない。
   現在のFirebase側enforcement/debug設定は変更しない。
   [公式custom backend App Check検証](https://firebase.google.com/docs/app-check/custom-resource-backend)
3. Firestore RESTへのreadは**同じ呼出者のFirebase ID token**を使う。
   この方式は既存Firestore Security Rulesに従う。Google service accountのIAM readは
   Rulesを迂回するため、公開gate確認に置き換えない。
   [Firebase公式REST認証](https://firebase.google.com/docs/firestore/use-rest-api)
4. `storyLibraries/current`がapproved / ja-JP /既存schemaであり、対象storyがactive /
   humanApproved / approved_text / audio readyであることをserverで確認。
   加えて第5節のrevision/source hash/設定hash/実audio hash、duration、v2 descriptorの一致を確認する。
   Firestore Rulesのread許可だけで全integrity条件を満たすと仮定しない。
5. 欠落・draft・撤回・401/403・Firestore障害・不明providerはfail closed。
   stale cache、local draft、別のpublic URLへ自動fallbackしない。
6. 認可後のみserver secretを使うStorage clientを作動させる。返すのはbytesと安全なmetadata。
   public/signed URLやStorage credentialsをFlutter/Firestoreへ返さない。

署名検証だけでは失効済みFirebase tokenの即時拒否まで保証しない。通常の期限内tokenの
revocation検出方針はstagingの必須review項目。logout時はclientのtask/audio/cacheを破棄する。
配信中の撤回や既にdownload済みbytesを遡って回収できないことも第8節と同じ。

### 16.2 Edge gatewayと第三者認証を混同しない

Supabase Edgeの既定`verify_jwt`が任意Firebase JWTを自動受理すると仮定しない。
gatewayの認証とhandler内認可は別の境界。
[公式Edge Authorization headers](https://supabase.com/docs/guides/functions/auth-headers)

本brokerを外部Firebase JWT検証方式で実装する場合、新規functionだけのcustom-auth routingが
必要になる場合がある（gatewayの`verify_jwt=false`とhandlerの厳密な検証を組み合わせる方式）。
これは**未配備の設計案**であり、既存Firebase App Checkの無効化ではない。
独立した認証middlewareが全protected requestに先に走り、失敗時はStorage/Firestore accessを
一切行わないことを負のテストで証明するまでdeploy禁止。
preflightは許可origin/method/headerだけを返し、audioを返さない。CORSは認証の代用にしない。
認証前のrequestもquotaを消費するので、size制限、timeout、per-user/IP rate limitが必要。

別案としてSupabaseの公式Firebase Third-party Auth連携も存在するが、
integration登録とFirebaseの`role: authenticated` custom claim付与が必要。
これは本作業では設定せず、既存claimsを上書きしない。
この連携を使ってもFirestore公開gateのbroker確認は省略できない。
Firebase UIDをSupabaseのUUIDや`auth.users` rowと同一視しない。
[公式Firebase連携](https://supabase.com/docs/guides/auth/third-party/firebase-auth)

### 16.3 private bucket・管理者権限・RLS方針

| 呼出元 | 許可すること |
| --- | --- |
| unauthenticated / anon / authenticated Storage client | 対象bucketの直接get/list/sign/upload/update/deleteすべて拒否 |
| 認証・Firestore gate確認済みbroker | allowlist上の1 object downloadのみ。upload endpointなし |
| 制作管理者の別tool | 権利/容量/検証後のimmutable upload。承認権限と制作権限を分ける |
| release管理者 | 既存review手順でmetadata切替。upload成功だけでは承認しない |

RLSは`storage.objects`に適用する。private bucketでもsigned URLは有効期限内に再利用されるため、
本案は発行しない。public bucketも使わない。
[公式Storage access control](https://supabase.com/docs/guides/storage/security/access-control)、
[private buckets](https://supabase.com/docs/guides/storage/buckets/fundamentals)

将来のSQL review用例（**未実行・未検証。deploy用完成品ではない**）：

```sql
-- Default denyに加え、他のpermissive policyがあっても対象bucketをclientに開かない。
create policy yorisoi_audio_no_direct_client_objects
on storage.objects as restrictive for all to anon, authenticated
using (bucket_id <> 'yorisoi-audio')
with check (bucket_id <> 'yorisoi-audio');

create policy yorisoi_audio_no_client_bucket_management
on storage.buckets as restrictive for all to anon, authenticated
using (id <> 'yorisoi-audio')
with check (id <> 'yorisoi-audio');
```

この例は他bucketへの権限を新たに付与しない。既存policies/roles/grants全体との実SQL検証が必要。
server secret/service_roleはRLSを迂回できるため、RLSだけでbrokerを保護できない。
secretは専用server環境のみ。repo、Flutter dart-define、browser、ログへ置かず、管理者toolも
用途を制限する。直接SQLでStorage metadataを変更してuploadしたことにしない。

## 17. provider-independent metadata v2

第3節のobject path・filename・emotion/pet対応は両providerで共通にする。
既存GCS v1を削除せず、追加のplanning契約を`yorisoi-audio-storage-plan-v2`、
descriptorを`yorisoi-audio-object-v2`とする。
[空のSupabase template](audio_storage_supabase_plan_template.json)には実projectやsecretを入れない。

| v2 field | 契約 |
| --- | --- |
| provider | `supabase` / `google_cloud_storage`。任意URL providerを許さない |
| projectRef | Supabaseのproject ref / GCP project ID。credentialsではない。計画中はnull |
| bucket / access | allowlistのprivate bucket / `private`のみ |
| objectPath | 第3節と同じ。storyId、revision、configuration hashを維持 |
| objectVersion | GCSなら実generationの十進文字列。Supabaseならupload/readback確認時のimmutable manifest version ID |
| sourceRevision / sourceContentSha256 | 既存原稿revision/本文hash。不変 |
| configurationSha256 / audioSha256 | TTS/encoding条件hashと実配信MP3 bytesのSHA-256。別物 |
| sizeBytes / durationSeconds / contentType / cacheControl | 第4節と同じ上限・実測値・audio/mpeg・private no-store |
| audioStatus / audioApproved | 第4節と同じ。cloud copyだけでready/trueにしない |

SupabaseのETagはSHA-256と同じだと仮定しない。manifest version IDもhashの代用品ではない。
同じobjectPathをupsertしない。server allowlist + immutable upload + readback hashでbindingを保つ。
planningはpayload未生成を示すnullのみ。existing debug WAVがあることをcloud MP3 readyと解釈しない。
旧GCS`generation`→v2`objectVersion`は文字列のまま変換し、実generationを捏造しない。
cloud移行時にstory IDや本文revisionを再採番しない。

現在のStory serializer/repositoryは第4節のとおりcloud descriptorに未対応。
v2 JSONをFirestoreへ追加するだけでは再生できず、未知fieldが消える危険がある。
将来のtyped source/serializer/repository/resolverの同時導入と別schema migrationを必須にする。
今回`lib/`・Firestore Rules・Firebase configには変更を加えない。

## 18. Audio Storage Serviceの将来契約（runtime未実装）

以下は設計用interfaceであり、現appへ追加したDart codeではない。
`AudioIdentity`はstoryId/revision/source hash/config hash/audio hash、`AudioObjectRef`はv2 locator、
`VerifiedAudio`は検証済みbytes/private handleと解放処理を持つ型として将来定義する。

```dart
abstract interface class AudioStorageService {
  Future<VerifiedAudio> load(AudioIdentity expected, AudioObjectRef source);
  Future<void> cancel();
  Future<void> clearForSignOut();
}
```

- `SupabaseBrokerAudioStorageService`：Firebase token/App Check→broker→検証済みbytes。
- `FirebaseAudioStorageService`：第7節の認証付きFirebase Storage SDK→検証済みbytes。
- `BundledAudioStorageService`：既存assetを維持。provider障害時に未承認draftを代用しない。
- 共通責務：serverの最新公開gate、取消、最大10 MiB、MP3 decode/duration、SHA-256、
  Home/logout時の停止・memory解放。呼出者はproviderのURLやsecretを扱わない。
- Webは全bytes検証後にBlob→既存player。seek/replayは同一検証済みBlob内で行う。
  nativeはprivate file。未検証remote URLを直接HTMLAudioへ渡さない。
- private cache keyは`uid + provider + projectRef + bucket + objectPath + objectVersion + audioSha256`。
  provider切替/異なるaccount/改版で衝突させない。第8節のTTL/再認可条件を維持。
- timeout/cancel/auth/quota/paused/missing/integrityは共通errorへ変換。retryは利用者操作1回まで。
  認証失敗はtoken refresh後1回までで、無限再取得しない。ログにtoken/本文/email/secretを出さない。

Edgeのmemory/time等の制限もあるため、10 MiBを必ず配信できると未検証で断定しない。
[公式Edge limits](https://supabase.com/docs/guides/functions/limits)
broker streaming、Web CORS、cancel、pause/seek、cache失効、負荷/quotaをstagingで試験してから採用する。

## 19. Supabase → GCS移行・rollback

1. 別途GCS/Blaze費用承認、IAM、Rules、App Check、CORSを確認。承認まではresourceを作らない。
2. approved manifestのstoryId/revision/source/config/audio hashと採用bytesを固定してinventory作成。
   local originals/backupと既存Supabase objectを消さない。
3. 同一MP3 bytesを第3節と同じpathへ管理者がcopy。再TTS・再encode・ID変更はしない。
   新GCS generationを記録し、size/SHA-256/decode/durationをreadbackで照合。
4. destinationは`in_review / audioApproved=false`。既存storyのhuman approvalは変更せず、
   destinationを自動採用しない。公開metadataとは別の管理manifestで検証する。
5. 認証/未認証・draft/撤回・revision不一致・cache・playbackを試験し、管理者が移行を承認。
   Firestoreのsource locatorと採用manifest版を整合的に切替える（可能な範囲でtransaction）。
   物理copyとFirestore切替は跨るtransactionではないので、途中失敗は旧sourceを維持する。
6. client cacheをprovider/versionで失効。rollbackは検証済み旧locatorを復元し再認可する。
   別providerのpublic URLへ勝手にfallbackしない。
7. 安定確認後、第9節の保管期間/参照確認/削除承認で旧copyを整理。既存backupは削除しない。

offlineの`validate_migration()`は識別子/hash/size/duration/path一致と新しいreview状態を確認するだけ。
実copy成功・byte整合性・公開許可・cloud権限を証明しない。

## 20. VOICEVOX権利・credit・公開前確認

VOICEVOX本体規約は音声libraryごとの規約遵守とcreditを要求する。
Free Storage採用やVersion C試聴承認は、音声のcloud配布・商用利用・原稿公開の許可を代行しない。
[VOICEVOX公式利用規約](https://voicevox.hiroshiba.jp/term/)

既存`docs/voicevox_story_profiles.json`のvoiceを維持し、公開担当者が各権利者の最新条件を確認する：

| pet / style | 必要なcredit記録 | 個別規約確認先 |
| --- | --- | --- |
| Cat / 3 | VOICEVOX:ずんだもん | https://zunko.jp/con_ongen_kiyaku.html |
| Rabbit / 10 | VOICEVOX:雨晴はう | https://amehau.com/rules/amehare-hau-rule |
| Dog / 51 | VOICEVOX:†聖騎士 紅桜† | https://commons.nicovideo.jp/works/nc296132 |
| Dolphin / 12 | VOICEVOX:白上虎太郎 | https://virvoxproject.wixsite.com/official/voicevox%E3%81%AE%E5%88%A9%E7%94%A8%E8%A6%8F%E7%B4%84 |

管理manifestにterms URL/確認日/規約版/voice/style/engine/profile/credit/確認者/配布可否を記録する。
`local_generation_permitted=true`をproduction redistribution permissionと読み替えない。
アプリのcredit表示方法、動物characterへの利用、商用/非商用、再配布、禁止用途、原稿/画像の権利を
個別に確認し、不明ならそのvoiceのcloud公開を止める。各権利者の今回の公開許諾取得は未実施。
MP3変換時も元WAVを保持し、新encoding設定hash/実MP3 hash/duration/full-listening reviewを記録する。
音声と本文のhuman approval、権利確認、library公開の各gateを別々に満たしてから配信する。

## 21. 追加offline検証と未完了事項

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/validate_provider_audio_storage_plan.py
python3 -B -m unittest discover -s tool/tests -p 'test*audio_storage_plan.py' -v
python3 -B -m unittest discover -s tool/tests -p 'test_*.py' -v
flutter analyze --no-pub
```

新plannerは実24draftと既存Issue #13 Google MP3構成からprovider-neutralな予定metadataを作るだけ。
Version C WAVのhashをMP3のhashに流用しない。既存Google v1 CLI/template/testsは変更しない。
新templateも空、projectRef/bucketはnull、billingAuthorized=false、全件not_generated/未承認。
cloud_requests / generated_audio / output_files_writtenは0、upload/publication allowedはfalse。

今回の追加確認結果（開発者実行、2026-12-07）：

- 新しいprovider-neutral offline tests：**14 passed**。
- 既存GCS 16件を含むstorage focused tests：**30 passed**。
- Python全regression：**83 passed / 0 failed**。既存local HTTP testは一時localhost socketを使用。
- `flutter analyze --no-pub`：**No issues found**。
- 新planning CLI：実24draftを検証、cloud requests / file writes / audio generationはすべて0。
- 全Flutter suite/browser/live cloudを今回再実行していない。第13節の541件等は以前の利用者報告であり、
  今回の新しい実行結果とは区別する。

追加testsはprivate provider、欠落/余分なfield、24件のID/hash/path/revision保持、重複、
metadata上限、draft/未認証/list拒否、cache分離、移行時の同一identityと再reviewを検証する。
`can_read()`はofflineのpolicy oracleであり、JWT/実Firestore/RLSを実行する認可serviceではない。

未完了：Supabase account/project作成、private bucket/RLS SQL/Edge deploy、JWT/App Check middleware、
実Firebase tokenとのgateway互換、revocation検出、broker実転送・quota計測、権利許諾、MP3制作・
cloud upload、runtime adapter/serializer移行、実音声配信、native検証。今回はすべて未実施。
Firebase/GCSの既存制限（第13節）は維持し、本追加設計をlive cloud PASSと報告しない。
