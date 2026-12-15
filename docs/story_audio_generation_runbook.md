# Issue #13 — TTS制作CLI・安全な実音声確認手順

> **2026-12-14 Issue #16更新:** 現行原稿は利用者が主人公のrevision 3（24話、686〜743文字）。
> 共通Promptはv5、旧v4とrevision 2の実行結果は履歴として保持する。
> spoken welcome〜closingを一つの本文・content hash・音声へ結合する。
> 現行local outputは`~/Yorisoi_Local_Story_Audio/voicevox-user-centered-r3/`。
> 旧`voicevox-local-v1/`は回復可能なr2履歴であり、r3へ流用しない。
> 詳細・今回の実検証結果は[Issue #16](pet_animation_spec.md)を参照。以下の日付付き過去結果は新たな実行結果ではない。


2026-11-22。原稿24件のJSON、Flutter UI、Firestore公開flagを変更しない制作専用ツール。
**実Cloud TTS呼出し・日本語MP3・試聴の成功は未検証。** 以下の実行手順は必要な許可後だけ使用する。

## 1. 実装と安全境界

`tool/generate_story_audio.py`はPython 3標準ライブラリを使い、
Google Cloud TTS v1 RESTの`text:synthesize`へ`ja-JP`/MP3を要求する。
[音声profile](story_tts_profiles.json)と[offline validator](../tool/validate_tts_plan.py)を再利用する。
Gemini、Firebase App Check、Ollamaで音声を代用しない。Flutter runtimeから呼ばない。

- defaultはdry-run。ネットワーク、ADC読込、音声書込を行わない。
- `--execute`、`--allow-billable`、人が記入したauthorization、project、repo外のoutputがすべて必要。
- `gcloud auth application-default print-access-token --quiet`のstdoutをメモリ内でのみ使用する。
  tokenを引数、ログ、journal、ファイルへ保存しない。Google endpoint以外のredirectは拒否する。
- original draftは`draft / human_approved=false / not_generated`のまま維持する。
  別authorizationは**当該本文をTTS制作へ送ってよいという人の記録**であり、公開承認ではない。
- 制作結果もsidecarの`status=draft / human_approved=false / audio_status=in_review`。
  Pubspec登録、assetsへのcopy、Firestore書込、Story Listの公開gate変更は一切しない。

## 2. 今すぐ実行できる安全なcommands

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/generate_story_audio.py --story-id sad_cat_001
python3 -B tool/generate_story_audio.py
python3 -B -m unittest discover -s tool/tests -p 'test_*tts*.py' -v
python3 -B -m unittest discover -s tool/tests -p 'test_story_audio_generation.py' -v
```

最初は一話、次は24話のplanのみ。`api_calls=0`と`generation_allowed=false`を表示する。
同じ本文・revision・profileは同じconfiguration SHA-256。
原稿本文やcredentialsはconsoleへ出さない。JSON出力はID・hash・予定path・長さのみ。

## 3. 実生成前のBLOCKERS

1. **費用承認**：Cloud TTS APIはbilling有効なprojectが必要。無料枠内かどうかも事前確認する。
   既存Spark projectのbillingを勝手に有効化しない。本作業ではAPI有効化・billing変更なし。
2. **認証**：この環境では`gcloud`がPATHにない。管理者が選んだprojectとCloud TTS利用権限、
   quota project用`serviceusage.services.use`を確認する。必要なADCログインはユーザー自身が行う。
   FirebaseのWeb API keyやApp Check tokenを渡してもCloud TTS認証にはならない。
3. **decoder**：この環境では`ffmpeg`がPATHにない。実行前に信頼できる配布元のFFmpegを用意する。
   これはローカルdecode用。Cloud APIではない。CLIはdecoderなしで課金requestを送らない。
4. **人の本文review**：24候補は未承認。安全性、権利、日本語、読み上げを人が確認し、
   source revision/content hashとconfiguration hashを対象にTTS用authorizationを作る。
   AIや本CLIはこのauthorizationを自動作成・承認しない。

公式：[API/billing前提](https://docs.cloud.google.com/text-to-speech/docs/get-started)、
[ADC/認証](https://docs.cloud.google.com/text-to-speech/docs/authentication)、
[REST契約](https://docs.cloud.google.com/text-to-speech/docs/reference/rest/v1/text/synthesize)。
権限・費用の許可がなければここで停止する。セットアップcommandsを今回実行したわけではない。

## 4. 人のauthorization（repo外）

[空template](story_tts_authorization_template.json)をrepo外の安全な作業場所へコピーして記入する。
`billing_authorized=false`、stories空のtemplateは必ず拒否される。
以下は**項目説明**であり、既存原稿の承認済みrecordではない。

- project_id：費用・API・権限を確認した実project ID。
- reviewer_id：メールではなく内部ID（英数字/underscore/hyphen）。reviewed_at：timezone付きISO8601。
- billing_authorized：別途費用承認を得た時だけtrue。
- max_requests：一話実験では1。24話batchでは最大48（各話初回+429時のみ追加1回）。
- stories：選択する全話のstory_id、revision、content_sha256、configuration_sha256。
  human review後に限りtext_reviewed、safety_reviewed、rights_reviewed、read_aloud_reviewedをtrueにする。
  hashはdry-runの値と一致させる。本文/profile変更後の旧reviewを使い回さない。

原稿JSONのhuman_approvedをtrueにする必要はなく、CLIも変更しない。
これはローカルの人のattestationであり、署名付き遠隔承認システムではない。作業directoryを信頼できる担当者のみが操作する。

## 5. 一話の実検証（承認後のみ・今回は未実行）

以下の`APPROVED_PROJECT_ID`とauthorization pathは担当者が実値へ置換する。
このcommand自体は費用を生じ得るため、事前の明示許可なしに実行しない。

```bash
cd /Users/sumuduudara/intern-sumudu-yorisoi
python3 -B tool/generate_story_audio.py \
  --story-id sad_cat_001 \
  --execute --allow-billable \
  --project APPROVED_PROJECT_ID \
  --authorization "$HOME/Yorisoi_TTS_Review/authorization.json" \
  --output "$HOME/Yorisoi_TTS_Review/audio-builds"
```

まずmax_requests=1で一話だけ確認する。同じoutputを使い続ける。
configuration hash別folderの`*_r002.mp3`とjournalを確認する。
実行成功だけで日本語の自然さ・全編品質・公開可能性をPASSにしない。
全文試聴、誤読・無音・途中切れ・速さ・音量、実測時間、権利・内容を人が確認する。
120〜180秒外はwarning（`duration_target_met=false`）。時間は文字数から推定しない。

## 6. 24話batch / stop / resume

全24話について人のTTS reviewとhashが揃ったauthorizationを用意し、同じcommandから
`--story-id sad_cat_001`だけを除くと非並列batchになる。**今回24話は生成していない。**

- Ctrl+Cで停止。実行途中のrequestはサーバーで処理済みかもしれないためjournalを保持する。
- 同じoutputと同じ条件で再実行：完了済みはhash・MP3 decodeを再検証して再利用し、APIを再呼出ししない。
- output rootのlockで同時batchを拒否。全journalのdispatch数でbudgetを計数する。
  source24件のID/revision/hashは固定。重複原稿を新規storyとして追加しない。
- `429 rate_limited`に限り2秒待って最大一回追加。各story/config最大2dispatch、全体max_requests。
- 401/403/credential failureはbatch停止。429が2回でも停止。
- timeout、5xx、redirect等は`delivery_unknown`。自動retryしない。
  再実行時も再送しない。`dispatching`が残った場合も不明結果としてblockする。
- invalid JSON/base64/MP3/decode errorは安全なcodeで記録し、勝手に再生成しない。
  返ってきたbytesは未承認outputとして保持。他の独立した話は継続できる。
- journal作成→dispatchの順で保存する。中断でpendingになったら、ログ・既存出力を担当者が調査する。
  **journal削除や別outputでの再実行はduplicate billing防止を無効にするので行わない。**
  曖昧なrequestの再試行は今回のCLIでは自動提供しない。人の確認と別途許可が必要。
- 同一原稿revisionでvoiceを変えると別configuration hashとなり新しい制作物になる。
  過去結果を上書きしないが、別途費用になる。採用assetは別途reviewで一つ選ぶ。

## 7. MP3検査と保存物

HTTPのaudioContentはstrict base64 decodeし、10 MiBまで。
MP3 Layer III frame/tag境界・truncationを検証してからFFmpegで全編decodeする。
PCM実測時間>0、600秒未満、実質的な無音でないことを確認する。
FFmpeg stderr/SDK error bodyはconsoleに出さない。MP3の拡張子やHTTP 200だけで成功としない。

journalにはsource ID/revision/hash、configuration hash、provider/profile、voice/audioConfig、
attempts、時刻、audio hash、実測秒数、時間target判定を保存する。本文/token/emailは保存しない。
`planned_asset_path`は**将来の配置先**であり、assetsへのコピー成功を意味しない。
raw MP3もjournalもrepo外・非公開の制作用outputに保存する。

## 8. Issue #13の要件別判定

利用者が提示したIssue本文（2026-11-22）を正確な受入基準として使用する。
GitHubページはこの環境で取得できなかったため、GitHub本文を直接確認済みとはしない。

| 要件 | 判定 | 証拠 / 残り |
| --- | --- | --- |
| Google Cloud TTS第一候補 | PASS（実装・mock） | 固定Google REST client。実APIは未実行 |
| 日本語ja-JP | PASS（設定・mock） | profile/request tests。実発音はBLOCKED |
| MP3出力 | PASS（実装・mock）/ BLOCKED（実TTS音声） | base64/frame/decode実装、実TTS outputなし |
| OllamaをTTSに使わない | PASS | TTS経路にOllamaなし |
| pet別voice/rate/pitch | PASS（設定） | 4profileをrequestへ渡す。音質試聴はBLOCKED |
| deterministic filename | PASS | story ID+revision、既存Story modelと互換 |
| app runtimeでなく事前生成 | PASS | Python制作CLIのみ、Flutter変更なし |
| 同本文から一貫した設定 | PASS（local） | canonical request/config hash、版・原稿hash照合 |
| 追加要求：retry/batch/dedup | PASS（mock） | 24job、429一回、resume/budget/lock、失敗test |
| 追加要求：draft維持 | PASS（local） | 元JSON無変更、sidecarもfalse/draft、公開処理なし |
| 実日本語MP3・試聴・24話制作 | BLOCKED | 費用許可、認証/API、decoder、人のreviewが必要 |

実API end-to-endがBLOCKEDのため、**Issue全体を検証完了・本番readyとはしない**。
PR作成を推奨する段階ではない。残りは上記許可・設定を揃えた一話の実生成と人の試聴から始める。

## 9. 今回の実測検証結果（2026-11-22）

- `python3 -B -m unittest discover -s tool/tests -p 'test_*.py' -v`：39 passed
  （既存11 + 新規28）。HTTP/認証/batchのprovider応答はfake。
- 一話dry-run：1 plan、API calls 0。全件dry-run：24 plans、API calls 0。
- 既存のoriginal sine-tone MP3 fixtureは実frame検査PASS。
  **日本語TTS音声ではない。** 全decodeの成功/失敗テストはmock FFmpeg/PCM。
  native `afconvert`によるfixture decodeの試行はformat errorとなり、成功とはしない。
  FFmpeg未導入のため実decoderによる全編確認はBLOCKED。
- `flutter analyze --no-pub`：No issues found。
- `flutter test --no-pub test/story_data_test.dart test/story_generation_service_test.dart test/story_list_screen_test.dart`：151 passed。
- 候補JSONのSHA-256は変更前と同じ
  `6a7c3a5e6321e67adc93cae990943c55655c7c1ef5fc4fc9518295ada88079cd`。
- 実Cloud API calls 0、日本語TTS生成0。billing/credentials/API有効化は変更・検証していない。
  全24話の実音声制作・人の試聴・公開は未実施。
