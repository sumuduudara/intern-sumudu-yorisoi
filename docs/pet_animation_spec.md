# Issue #16 — ペットアニメーションと感情サポートRadio体験仕様

> **Cat Roomの確定方針（2026-12-14追記）:** 承認済みCatは同じ場所に座る。walking・jumping・room traversalは意図的に無効とする。
> 音声のready/playing状態をwalking enable flagへ接続しない。元のseated portraitの口同期・まばたき・呼吸・小さな頭/尾の動き、背景効果を維持する。
> walking rig/素材は削除せず、明示的なtest-only hostでのみ旧実験のassertionを検証する。以下の旧walking記述より本方針を優先する。


更新日：2026-12-14。対象branchは`feature/issue-16-pet-animation`（Git操作は行わない）。

## 1. コンセプトと実装範囲

**主人公は利用者。ペットは物語の語り手であり、心の伴走者である。**
動物の自伝を利用者に聞かせる旧方針から、自然な二人称「あなた」の創作へ改める。
物語の中の利用者が出来事に出会い、自分で選び、小さくても意味のある結果を得る。
これは医療、相談、実際のライブ配信、利用者ごとのリアルタイムAI生成ではない。
事前収録したwelcome〜物語〜closingを、Radio風の部屋で再生する。
4部屋の原画・背景・承認済みanimation design・playerの構成を維持する。

## 2. 原稿と来歴

- 現行：`content/story_draft_candidates/yorisoi_24_story_draft_candidates_revision3_2026-12-14.json`。
- 全24件のID・感情・petを維持し、revisionを2から3へ更新。各感情3話。
- complete spoken textは686〜743文字。welcome/closingを含み、空白・改行を除く句読点込みのUnicode文字数。
- 原稿はCodexによるAI-assisted editorial rewrite。今回の新しいGemini実行結果と偽らない。
- `generation`は元原稿の歴史的な生成来歴として保持し、`editorial`でr2のID/revision/content hash、
  source file hash、元のgeneration、改訂方法・日付・人の確認待ちを明示する。
- 全件`status=draft`、`human_approved=false`。reviewの確認flagはfalse、approvalは未記入。
- r2の元JSONは元のパスにそのまま保持。旧Prompt v4・旧examples・旧preview indexも履歴を保存する。
- r3の`audio_handoff=not_generated`はproduction向け未承認の状態。別のlocal debug manifestに実際のWAVを記録する。
  local音声生成を、本文・音声の公開承認へ変換しない。

## 3. 語りと感情への適合

自然なspoken Japanese、柔らかなです・ます調を基本とし、会話には自然な短い発話を使う。
ペットの自己紹介で「ぼく」を使うこと自体は禁止しないが、主筋を動物の経験へ戻さない。
人間の主人公に前足・尾びれ等を与えず、海の景色は岸辺・窓・想像の安全な船から描く。
利用者の年齢・性別・家族・職業・実体験を決めつけない。

| 感情 | 物語で大切にすること |
| --- | --- |
| 悲しい / Cat | 失われた形や寂しさを否定せず、大切なものを残す選択 |
| 寂しい / Cat | 短い交流・無理のない距離・自分の居場所。帰還や関係継続の保証なし |
| 不安 / Rabbit | 確かめる範囲や順序、止まれる場所を本人が選ぶ |
| ストレス / Rabbit | 重なる用事や役割を具体化し、余白・分担・区切りを描く |
| 怒り / Dog | 希望・境界を尊重。怒りを悪とせず攻撃以外の伝え方を選ぶ |
| 嬉しい / Dog | 発見・創作・共有の喜びを抑えず、その人の大きさで味わう |
| 安心 / Dolphin | 新たな不安を無理に起こさず、穏やかさ・好奇心・自然な距離を保つ |
| その他 / Dolphin | 名前や単一感情を強要せず、混ざった気持ちや未決定を残す |

診断、治療、服薬、回復の保証、感情の比較・非難、強制的な前向きさ、危険行動、監視や排他的依存を避ける。
物語内の出来事と、現実の聞き手への指示・医療的助言を混同しない。
機械チェックの通過は、人による適合性・自然さ・権利・pronunciation確認の代わりではない。

## 4. 24話の編集確認表

以下は実際のr3本文に対応する編集上の要約であり、承認結果ではない。
同じpetの6話でも、主要な出来事・選択・結果を変える。動物を眺めるだけの反復を避ける。

| storyId | title | 文字数 | 実測秒 | 主人公の選択 / 結果 |
| --- | --- | ---: | ---: | --- |
| `sad_cat_001` | 雨の駅に置いた小さな手紙 | 704 | 164.544 | 一行だけ書いて自分で預ける / 悲しさを消さず思いを置く場所を得る |
| `sad_cat_002` | つぎはぎの布に残る花 | 717 | 168.320 | 元通りではなく自分の模様で繕う / 変化した形で大切なものを残す |
| `sad_cat_003` | 花びらで作る帰り道 | 743 | 172.640 | 落ちた花びらを道の目印にする / 失われた形を惜しみつつ新しい役割を見つける |
| `lonely_cat_001` | 縁側にひらいた小さな席 | 703 | 158.443 | 近すぎない隣の席を空ける / 言葉が少なくても時間を分け合える |
| `anxious_rabbit_001` | 霧の地図と次の目印 | 709 | 156.448 | 次の目印まで進むか休むか選ぶ / 全部分からなくても自分の範囲を選べる |
| `anxious_rabbit_002` | 影の舞台と紙の小鳥 | 700 | 156.896 | 完成を急がず位置を一つずつ試す / 変化を観察し自分で確かめる手がかりを得る |
| `anxious_rabbit_003` | 風の戸口と小さな音の正体 | 707 | 153.280 | 安全な場所から人と一緒に確かめる / 理由が分かっても残る不安を急かさず扱う |
| `stressed_rabbit_002` | 机の上にできた余白 | 715 | 161.099 | 今日扱う一枚と保留箱を分ける / 未完のものが残っても居場所を作れる |
| `angry_dog_001` | あなたの足あとが続く道 | 726 | 132.053 | 行きたい場所を落ち着いて伝える / 気持ちを消さず自分の希望を扱える |
| `angry_dog_002` | 川の橋で選んだ言葉 | 731 | 133.931 | 嫌だった点と望むことを書いて伝える / 相手と具体的な修正を相談する |
| `angry_dog_003` | 戸口に置いた赤い札 | 714 | 133.888 | 作業中の札と話す順番を提案する / 尊重される境界を皆で共有する |
| `happy_dog_001` | 風をつかまえた紙の羽 | 686 | 130.283 | 羽の折り角度を試す / 発見の喜びを誰かと分け合う |
| `happy_dog_002` | 砂浜の小さな町づくり | 725 | 136.533 | 偶然できた形を広場に生かす / 一緒に作る楽しさと完成を味わう |
| `happy_dog_003` | 丸いパンと朝の祝い | 734 | 135.883 | 小さな食卓を自分で整える / 理由が大きくなくても喜びを味わえる |
| `calm_dolphin_001` | 波打ちぎわの光の時計 | 725 | 161.312 | 何も完成させず景色を楽しむ / いまある安心を急いで変えず味わう |
| `calm_dolphin_002` | 海の窓とゆっくり選ぶ席 | 689 | 154.432 | 見たい景色に合わせ自分の席を選ぶ / 穏やかな好奇心を満たす |
| `calm_dolphin_003` | 並んだ影と別々の歩幅 | 711 | 152.747 | 同じ速さを求めず見える距離を選ぶ / 無理のないつながりの中で安心を味わう |
| `lonely_cat_004` | 青いしおりに届いた返事 | 699 | 160.277 | 自分の好きな一節のページを記す / 顔を知らない相手との控えめな交流 |
| `lonely_cat_006` | 庭の鈴から始まる帰り道 | 706 | 163.765 | 気になった工房へ自分で挨拶する / 無理のない短い接点を作る |
| `stressed_rabbit_003` | 雨宿りの店と置いた荷物 | 736 | 159.691 | 荷物を預けて一つの鉢の手入れを手伝う / すべてを急がず短い交流を持てる |
| `stressed_rabbit_004` | 小さな音楽会の一つの音 | 710 | 160.192 | 役割を分け自分の一音を選ぶ / 全部を担わず仲間と完成できる |
| `other_dolphin_003` | 白い羽と名前のない港 | 705 | 157.899 | 見つけた形を言葉以外で描く / 名前を決めず体験を大切に残す |
| `other_dolphin_004` | まだ名前のない貝の地図 | 718 | 159.659 | 題を空白にして変化を残す / 決めきれなさを失敗にせず形を保つ |
| `other_dolphin_005` | 月の橋で選んだ帰り道 | 721 | 157.728 | 二つの気持ちを残して短い寄り道を選ぶ / 一つの感情にまとめず時間を閉じる |

全文をAI-assistedで読み直し、主体・感情・出来事・選択・結果・spoken welcome/closingを確認した。
同一pet内の主筋の文字列類似度も機械確認するが、この数値で文学的品質や人の承認を保証しない。
英語・日本語の数え方やmetadataを使った水増しをせず、全spoken textだけをcount/hashする。

## 5. Prompt・parser・retry

共通Promptは`yorisoi-story-v5`。旧v4は`docs/history/story_generation_prompt_v4.md`に保持する。
通常Promptと長さ調整Promptの両方で、利用者の出来事・選択・結果を維持する。
最大2 requests（長さ調整1回）を変えない。今回はGeminiを呼んでいない。
parserは「ぼく」必須を外し、「あなた」を含む日本語の構造を確認する。
短すぎる/長すぎる生成物は従来どおり未承認draftのwarningとして扱い、library候補へ採用しない。
r3 archive保存/TTS計画では600〜900文字、役割、場面・出来事・選択・結果、welcome/closing境界、hashを厳密に検証する。

## 6. 音声制作・identity・履歴

実VOICEVOX Engine 0.26.2をloopback限定、CPU 2 threadsで使用。課金cloud APIは使用しない。
承認済みVersion C（`yorisoi-voicevox-local-v2-c`）は変更しない。

| pet | style ID / voice | speedScale |
| --- | --- | ---: |
| Cat | 3 / ずんだもん | 0.82 |
| Rabbit | 10 / 雨晴はう | 0.80 |
| Dog | 51 / †聖騎士 紅桜† | 0.74 |
| Dolphin | 12 / 白上虎太郎 | 0.81 |

pitch=0、intonation=0.95、pauseLengthScale=1.3、pre=0.14秒、post=0.22秒、24kHz mono PCM16 WAV。
sentence-80-v1の分割と、全文の順序・文字を保つ。声のidentity・既存利用条件・creditを維持する。

- r2：`~/Yorisoi_Local_Story_Audio/voicevox-local-v1/`を保持。旧sampleやbackupも変更しない。
- r3：`~/Yorisoi_Local_Story_Audio/voicevox-user-centered-r3/`へ別途生成。
- 24/24生成成功、blocked=0。durationは130.283〜172.640秒で、全件120〜180秒目安内。
- 全WAVから40ms amplitude envelopeを再計測。r2 envelopeは流用しない。
- ID/revision/content hash/voice settings/engine version/chunkingをconfiguration hashへ結合する。
- 各queryのhashとすべてのVersion C control値、実PCM形式・duration・audio hash、envelope/audio hashを検証する。
- `revision3_validation.json`に個別結果を保存する。これは人による全編試聴の記録ではない。
- `narrations.json`は完全な未承認本文をlocal serverだけで提供。Flutter bundleには本文を加えず、
  preview indexのID/revision/content hashと厳密照合する。
- 同じID/revisionでも本文hashが違えば再生拒否。r2音声や別のpet sampleへ代替しない。
- local serverは変更されたWAV bytesや別音声のsidecarも拒否する。

Google Cloud MP3とproduction cloud playbackは既存Issue #13/#14の計画のままであり、今回実装・実検証したと主張しない。

## 7. 一つのRadio体験

`main.dart → 認証 → Home → 感情分析 → Story List → 選択したr3 → Pet Radio`を維持する。
Story Listのheading/補助文は、pet4種類の一律文から主感情8種類に対応する文へ更新する。
画像、色、geometry、card/player形状、選択とnavigationの契約は変更しない。

Playを押すまで発声しない。welcome・物語中の自然なsupport・closingは同じWAVと同じpositionに含める。
別タイマーの励ましpopupや音声の割込みは追加しない。seekで飛ばした導入を強制的に再生しない。
再生画面に「事前収録のお話です（生配信ではありません）」を明示する。
終了後の再再生は同じstoryを先頭から再生する。Home/Backではclosingを強制せず、直ちに安全な終了処理を使う。

## 8. アニメーション・lifecycle・accessibility

承認済み4キャラクター、顔のlayers、部屋、背景、呼吸、耳・尾、庭・海の演出を維持する。
新音声のaudio hashに対応するenvelopeを、実position/stateへ接続する。
無音・pause・buffering・completion・再生失敗で閉口する。seek/replayでは実positionに追従する。

今回確認したCatの回帰：reduced-motion時にrigの口だけ動き続けた。
`CatRoomWalker`の振幅利用条件へreduced-motion・foreground・TickerModeを加え、原画やrig形状を変えずに修正した。
seek失敗もpauseとエラー状態へ統一し、音声だけが動き続けないようにする。
Homeのpause/dispose、連打遮断、遅延load/replay後の再生防止は既存の検証を維持する。
screen readerの実機確認、OS割込み・background audio policyの本番検証は別途必要。

## 9. ローカル再現手順

通常の再生にTTS engine起動や再生成は不要。既存の8891/8895があれば二重起動しない。

```sh
cd /Users/sumuduudara/intern-sumudu-yorisoi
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

`http://localhost:8891/`を既存のlogin sessionで開く。App Check enforcement、credentials、billingを変更しない。
原稿・音声は明示的なdebug経路だけで表示し、production公開条件を解除しない。
制作物を再監査するだけなら以下を実行する（合成なし）：

```sh
python3 -B tool/prepare_local_narrations.py
```

## 10. 検証結果

最終実行結果を下記へ記録する。自動test、実Chrome decoder、認証済み実アプリ操作、human approvalを区別する。

| 検証 | 実際の結果 / 限界 |
| --- | --- |
| Flutter全suite | **667 passed / 3 skipped / 0 failed**。3件は既存live Gemini opt-in。新規skipなし |
| flutter analyze --no-pub | **No issues found** |
| Python全suite | **95 passed**。fake TTS・local HTTPを含み、cloud課金APIなし |
| 実r3 WAV/envelopeを使うwidget監査 | **24/24 passed**。実ファイルhash・envelopeを読み、transportはfakeとして明示 |
| rendered room確認 | Cat/Rabbit/Dog/Dolphin各17frameをcapture。背景のnative decode完了後に確認。mouth/state、body/environment motionを検査 |
| 実Chrome media decoder | **24ファイルを検証済み（2 runs）**。実bytes SHA、duration、play/pause/seek/ended/replay、envelope binding |
| 最初のChrome監査の一時的失敗 | 初回は23/24。sad_cat_001だけfocused retryで成功。audio/app変更なしで再現せず、初回原因は未確定。単一runで24/24成功とは記録しない |
| 実authenticated main-app E2E | **今回は未実施**。既存sessionのコピーや認証情報取得はしない |
| 原稿・全音声の人による最終審査 | **未完了**。自動テストを承認と扱わない |

現行コードの追加修正：local narration serverの不在をEmpty Stateと混同せず、error/retryを表示する。
重複loadを遮断し、成功時のみ3件の実draftを表示する。debug画面にはDRAFTを明記する。
旧短いpet sampleは明示的な声テストとして残し、個別storyのfallbackには使わない。

```sh
flutter test --no-pub --concurrency=2 --reporter expanded
flutter analyze --no-pub
PYTHONDONTWRITEBYTECODE=1 python3 -B -m unittest discover -s tool/tests -p 'test_*.py' -v
```

実ローカル24件のwidget/identity監査（再生成なし）：

```sh
flutter test --no-pub --concurrency=1 --reporter expanded \
  --dart-define=YORISOI_REAL_AUDIO_ROOT=/Users/sumuduudara/Yorisoi_Local_Story_Audio/voicevox-user-centered-r3 \
  test/issue16_pet_radio_experience_test.dart
```

`tool/verify_local_story_audio.cjs`はisolated Chromeのlocalhost CDP endpointを明示して使うdeveloper監査。
main originでの実media decodingであり、Auth/Gemini/Flutterの全UI操作成功を代替しない。


## 11. 残る制約

- 全文・emotional suitability・権利・実際の読みや間の**人による最終審査は未完了**。全件draft/unapprovedのまま。
- isolated Chromeでの実media検証と、利用者の既存login sessionからのAuth→Gemini→再生E2Eは別の検証。
  sessionやcredentialのコピーを行わない。
- native iOS/Android、production cloud、MP3、公開済みFirestore libraryの再生は未実施。
- 今回は新規Gemini API実行、cloud変更、公開承認、Git/GitHub/stash操作をしない。
