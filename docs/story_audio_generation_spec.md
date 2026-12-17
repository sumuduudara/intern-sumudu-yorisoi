# Issue #13 — 日本語ストーリー音声の事前生成仕様

> **2026-12-14 Issue #16更新:** 現行原稿は利用者が主人公のrevision 3（24話、686〜743文字）。
> 共通Promptはv5、旧v4とrevision 2の実行結果は履歴として保持する。
> spoken welcome〜closingを一つの本文・content hash・音声へ結合する。
> 現行local outputは`~/Yorisoi_Local_Story_Audio/voicevox-user-centered-r3/`。
> 旧`voicevox-local-v1/`は回復可能なr2履歴であり、r3へ流用しない。
> 詳細・今回の実検証結果は[Issue #16](pet_animation_spec.md)を参照。以下の日付付き過去結果は新たな実行結果ではない。


作成日：2026-11-22 / 仕様版：`yorisoi-tts-spec-v1`

## 1. 目的・実装範囲

人が承認したStory Libraryの原稿を、コンテンツ制作時にGoogle Cloud
Text-to-Speech（第一候補）でMP3にする。アプリ利用者のセッション中には生成しない。
OllamaはTTSに使用しない。Geminiによる原稿制作（Issue #10）と音声合成を分離する。

本仕様と[音声設定](story_tts_profiles.json)、offline検証に加え、Google REST生成CLI、
MP3検査、最大24話のresumable batchとmock testsを実装する。CLIはdefault dry-run。
実API・音声生成はまだ実施していない。player、Firestore書込、公開処理は追加しない。
既存Flutter UI・認証・App Checkは変更しない。具体的な手順・要件別判定は
[実行runbook](story_audio_generation_runbook.md)を参照する。

## 2. 現在の原稿と既存仕様

入力候補：`content/story_draft_candidates/yorisoi_24_story_draft_candidates_corrected_2026-11-14.json`。
rootは`yorisoi-local-drafts-v1`、`drafts`内は`yorisoi-story-record-v2`。
実ファイルを確認した結果、24話、各感情3話、全件revision 2、本文622〜883文字、
最大UTF-8本文2657 bytes。本文hashは24件とも一致する。
全件`status: draft`、`human_approved: false`、`audio_handoff.status: not_generated`。
**音声化・公開の承認済み原稿ではない。** 技術検証は内容・権利・日本語の人の承認を代替しない。

| 感情キー | 日本語 | pet | 現在の候補数 |
| --- | --- | --- | --- |
| sad | 悲しい | cat | 3 |
| lonely | 寂しい | cat | 3 |
| anxious | 不安 | rabbit | 3 |
| stressed | ストレス | rabbit | 3 |
| angry | 怒り | dog | 3 |
| happy | 嬉しい | dog | 3 |
| calm | 安心 | dolphin | 3 |
| other | その他 | dolphin | 3 |

[Issue #10](emotion_pet_story_spec.md)の原稿revision/hash・承認、
[Issue #11](story_data_management_spec.md)のmetadata/publication gateを継承する。
2〜3話/感情というMVP方針を維持し、今回は既存24候補を検証する。32組へ拡大しない。

## 3. providerと費用の前提

- 候補：Google Cloud Text-to-Speech v1、`text:synthesize`、plain text、`ja-JP`、`MP3`。
- 公式の[導入手順](https://docs.cloud.google.com/text-to-speech/docs/get-started)は
  **billing有効化を前提**としている。無料利用枠があってもbilling不要とはしない。
- 現在のSpark維持・課金禁止条件では、**実生成は保留**する。API有効化、billing link、
  Blaze変更、別project作成をこの作業では行わない。将来の費用承認なしに実行しない。
- Firebase AI LogicのGeminiやFirebase App Check debug tokenはCloud TTSの認証方式ではない。
  制作用CLIはgcloud経由のADCによるGoogle Cloud IAM認証を使用する。必要最小限のTTS利用権限と
  quota project利用権限を管理者が確認する。サービスアカウント秘密鍵をrepo/Flutterへ入れない。
- 利用者の入力、Auth UID、email、tokenを送らない。承認済み創作本文だけを送る。
  ログはID/revision・安全なerror code・hashまでとし、資格情報や本文を出さない。

## 4. ペット別音声設定（初期提案・聴取承認前）

音声IDは[公式voice一覧](https://docs.cloud.google.com/text-to-speech/docs/list-voices-and-types)
で確認したStandard系列。動物そのものの鳴き声ではなく、日本語の語りの声として扱う。
人の声・著名人の模倣やvoice cloningを行わない。

| pet | voice.name | speakingRate | pitch（半音） | 意図 |
| --- | --- | --- | --- | --- |
| cat | ja-JP-Standard-A | 0.90 | -1.0 | 静かな観察、急がない語り |
| rabbit | ja-JP-Standard-B | 0.88 | +1.0 | 柔らかく慎重な語り |
| dog | ja-JP-Standard-D | 0.95 | 0.0 | 親しみやすく穏やかな語り |
| dolphin | ja-JP-Standard-C | 0.85 | -2.0 | ゆったりした落ち着く語り |

これらは**未試聴の提案値**。快適さ・区別しやすさ・日本語の自然さは人が確認する。
共通：languageCode=`ja-JP`、audioEncoding=`MP3`、volumeGainDb=`0.0`。
sampleRateHertzとeffectsProfileIdは指定しない（既定の変換を増やさない）。
APIのspeakingRate許容範囲0.25〜2.0、pitch -20〜20を検証する。
[AudioConfig](https://docs.cloud.google.com/text-to-speech/docs/reference/rest/v1/AudioConfig)参照。
Chirp等へ無断変更しない。声の種類でpitch/rateの対応が違うため、切替時は再設計・試聴が必要。

## 5. 再現可能な生成configuration

1. 承認対象本文をUTF-8、CRLF/CR→LF、末尾の改行なしへ正規化する。空白・段落・句読点を
   勝手に書き換えない。タイトルやmetadataは読み上げ本文へ含めない。
2. `content_sha256`を本文bytesで再計算し、承認hash・audio source hashと照合する。
   文字数は本文の空白・改行を除いたUnicode code pointsで600〜900。
3. 原稿ID/revision、provider、endpoint、profile_version、本文hash、完全なrequest構造を
   key昇順・空白なし・UTF-8 JSON（ensure_ascii=false）で直列化しSHA-256を保存する。
   `configuration_sha256`はこの制作条件の識別子。認証情報・実行日時はhash入力に含めない。
4. 同じ本文・版・設定なら同じconfiguration hashになる。provider側更新により
   **MP3 bytesの完全一致は保証しない**。採用済みMP3を保存し、同じ音声が必要なら再生成しない。
5. profileを変えたら版を上げる。既存音声の上書きはしない。同じ原稿版で設定比較する場合は
   制作用保管先のconfiguration hash別directoryに分け、採用版を人が選ぶ。

request構造（CLI実装と同じ形式。本文は説明用の置換値）：

```json
{
  "input": {"text": "承認済み本文そのもの"},
  "voice": {"languageCode": "ja-JP", "name": "ja-JP-Standard-A"},
  "audioConfig": {
    "audioEncoding": "MP3", "speakingRate": 0.90,
    "pitch": -1.0, "volumeGainDb": 0.0
  }
}
```

読み指定が必要なら人が読み上げ用原稿を別途承認し、原稿hashと読み上げ入力hashを両方保存する。
現validatorは空でないpronunciation_notesを検出すると停止する。SSMLへの暗黙変換はしない。
APIの[入力上限](https://docs.cloud.google.com/text-to-speech/quotas)は5000 **bytes**。
今回24本文は上限内。超過したら停止して編集へ戻し、勝手な分割・再結合はしない。

## 6. filenamesと保管

- 論理名：`sad_cat_001.mp3`のようにstory IDから決定する。
- **既存model互換の採用asset名**：`assets/audio/{story_id}_rNNN.mp3`。
  現候補は例`assets/audio/sad_cat_001_r002.mp3`。revisionは原稿版、話番号とは別。
- `Story.fromJson()`はこのversioned pathを既に許容する。Issue #11の別形式
  `assets/audio/sad/cat/story_001.mp3`も既存互換だが、新規制作ではversioned pathへ統一する。
  単純名や設定hash付き名をproduction metadataに直接入れると現modelに合わないため使わない。
- 将来の制作用保管先案：`content/audio_builds/{story_id}/rNNN/{configuration_sha256}/`。
  request条件、生成履歴、未承認MP3、review結果を別保管。今回はdirectory/audioを作らない。
- 同じ配置先があればhash/履歴を確認し、再利用または停止する。上書き・自動再生成しない。
- 採用後のMP3はFlutter assetsへ同梱。Firestoreはmetadataのみ。
  Firebase Storage、GCS出力、利用者向け生成APIは今回不要。
- 最終assetをpubspec.yamlへ明示登録し、存在確認・MP3 decode/再生テストを行う。
  directory指定が任意の深さのsubdirectoryを自動登録すると仮定しない。

## 7. 制作パイプラインと承認gate

```text
既存draft → 人の全文・安全性・権利・読み確認
 → 別紙TTS制作authorization（対象revision/本文hash/config hash一致）
 → offline plan検証 → 費用・IAM・voice availability確認と人の実行許可
 → 制作用CLIで一話生成 → MP3検査・実測duration → 未承認audio in_review
 → 原稿の正式採用・人の全編試聴 → ready → release review → metadata/asset同時配布
```

**現在のoffline validatorはdraft専用のplanning auditであり、approved_text入力を拒否する。**
`generation_allowed=false`を常に出力し、承認権限を持たない。
追加した実行CLIは別紙のTTS制作review・費用許可・入力hashを厳格に検証する。
元JSONはdraft/falseのまま保存し、TTS制作reviewを公開承認として扱わない。
Issue #10/#11の正式採用・公開条件は一切緩和しない。

人が開始/停止する一話ずつの非並列ジョブとする。429だけ最大一回retryする。
タイムアウトや不明な結果で自動再送せず、
既存出力を調査してから人が再試行する。401/403は認証/IAM、429はquota、400は入力/voice、
5xx/通信エラーはprovider failureとして安全なcodeで記録する。エラーから公開flagを変更しない。
成功レスポンスのaudioContentをbase64 decodeし、非空・MP3 decode可能・実測duration>0を確認する。
拡張子だけでMP3成功としない。出力sha256、作成日時、provider/client版、source/config hashを記録する。
無音、途中切れ、誤読、音量差、速度、感情を否定しない語り、権利を人が全編確認する。
目標120〜180秒は文字数やrateから保証しない。長さの例外は理由・人の承認を記録する。

音声manifestに必要な項目：story_id、source_revision、source_content_sha256、
configuration_sha256、profile_version、provider、voice/rate/pitch/encoding、generated_at、
asset_path、actual_duration_seconds、audio_sha256、audio_review（担当ID・時刻・結果）。
未生成値はnull。生成しただけではreadyやhuman approvalへ進めない。

Issue #11への最終変換：`storyId/revision`を維持し、`audioPath`は採用asset、`audioUrl=null`、
`duration`は実測秒数、`audioSourceRevision=revision`。`audioStatus=ready`は聴取承認後のみ。
`approvalStatus=approved_text`、`humanApproved=true`、`isActive=true`およびlibrary公開gateも
満たす場合だけproduction Story List対象となる。**TTS成功単独では公開しない。**
原稿修正時は新revisionで承認・音声検査をやり直し、古い履歴を保存する。

## 8. 安全なローカル検証

Python 3の標準ライブラリのみ。依存追加・API・認証・音声生成・ファイル書込なし。

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/validate_tts_plan.py
python3 -B -m unittest discover -s tool/tests -p 'test_tts_plan.py' -v
```

最初のcommandは24件のID/revision・hash・予定pathと`api_calls: 0`、`generated_audio: 0`、
`generation_allowed: false`を表示する。本文・credentialを表示しない。
不正schema/ID/対応/本文hash/文字数/音声source、重複、欠落、非対応設定は非zero exit。
近いプロット・誤読・快適さは自動テストで保証しない。

## 9. 受入条件・保留事項

- [x] Google Cloud TTS第一候補、ja-JP、MP3、4petの明示設定。
- [x] deterministic filename、revision/hash、同条件のconfiguration再現。
- [x] runtime生成なし、Ollama TTSなし、人の承認と既存公開gate維持。
- [x] 実24draftのoffline検証と境界テストを用意。
- [ ] 人の原稿承認、音声profileの試聴・承認。
- [ ] 費用の別途許可、Cloud TTS API/IAM/ADC設定・実voice一覧確認。
- [x] 実Google REST生成CLI、MP3検査、retry/batch/resume、mock tests。
- [ ] 実Cloud TTS MP3生成/聴取/実測時間・device再生確認。

後半は**実音声制作の前提**であり、今回の仕様作成を実生成成功として報告しない。
既存Spark設定のままCloud TTS APIを使えるとは主張しない。billingを変更せず仕様・offline検証で止める。

### 実装追加の検証範囲

[runbook](story_audio_generation_runbook.md)にexact Issue本文（利用者提供）の各要件を対応付けた。
mock HTTP/MP3 fixture testsは実Cloud TTS成功を意味しない。
全24候補と既存production公開gateは変更しない。

## 10. VOICEVOXによる音声サンプル検証（2026-11-26）

課金を伴わない代替候補として、VOICEVOXで
4種類のペットの日本語音声サンプルを作成した。

| pet | ファイル名 | 再生時間 |
| --- | --- | --- |
| cat | cat_test.wav | 3.360秒 |
| dog | dog_test.wav | 7.147秒 |
| dolphin | dolphin_test.wav | 1.493秒 |
| rabbit | rabbit_test.wav | 6.485秒 |

共通形式：WAV / Mono / 24000 Hz / 16-bit PCM

保存先：assets/audio/test/

### 検証結果

- Python tests：39件成功
- Flutter tests：498件成功、3件スキップ
- Flutter analyze：問題なし
- Flutter assets登録済み
- just_audio 0.10.6 導入済み

### 今後の対応

- メンターによる音声サンプルの確認
- VOICEVOXおよび各音声の利用規約・クレジット確認
- 音声設定の正式決定
- 承認済み原稿のMP3生成
- 実機での再生確認

現時点では試聴用サンプルであり、正式採用・公開は
行っていない。Google Cloud TTSの実生成も未実施。
既存の公開承認条件は変更しない。

## 11. 個別storyのVOICEVOXローカル検証（2026-11-28）

[個別音声の制作・試聴手順と実測結果](voicevox_story_audio_preview.md)を参照。
元の24draftを変更せず、Cat=3、Rabbit=10、Dog=51（speedScale=0.85）、Dolphin=12で
24個の個別WAVを生成した。voice利用条件とcreditを確認し、repo外のlocal folderで保存する。
Google Cloud TTSによる実MP3生成成功を意味しない。本文・音声は未承認で公開しない。
Chrome実media検証24/24、Pet Radioの自然終了後replay、Python48件、Flutter506件成功/3skip、
analyze問題なし。24話の人による全編試聴、MP3化、iOS/Android、production公開は未実施。
