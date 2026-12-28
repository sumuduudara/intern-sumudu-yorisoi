# Issue #45 本番用MP3音声とリップシンクデータの生成

## 対象と公開状態

[Issue #45](https://github.com/sumuduudara/intern-sumudu-yorisoi/issues/45) の対象は、再生用音声と口の開閉データを作るローカルのバッチ処理。入力は [Issue #44 最終試聴候補](story_audio_review.md) の24話。犬・猫・うさぎ・イルカのWAV、読み指定、VOICEVOXクエリ、原稿ID、版、感情対応を引き継いだ。第3版19話、第4版5話。音声は再合成していない。

入力は `~/Yorisoi_Local_Story_Audio/issue44-final-review/`。成果物は `~/Yorisoi_Local_Story_Audio/issue45-production-review/`。すべて未公開の試聴候補で、`status=draft`、`approvalStatus=draft`、`isActive=false`、`humanApproved=false`、`audioStatus=in_review`、`audioApproved=false`。レビュー用manifestから公開設定を書き込む処理は持たない。

## 変換条件

| 項目 | 実績 |
|---|---|
| エンコーダ | FFmpeg 7.1 / libmp3lame |
| 形式 | MPEG-2 Layer III、96 kbps CBR、24 kHz、モノラル |
| 互換性情報 | 先頭Infoフレームにフレーム数、バイト数、シーク索引、遅延、パディングを記録 |
| メタデータ | ID3v2なし。クレジット・ハッシュはmanifestで管理 |
| 音声処理 | 音量フィルター、速度変更、無音の追加・削除、音楽、効果音なし |

## 同期データ

- `.lipsync.json` は `yorisoi-phoneme-timeline-v1`。 `runs` の各要素は `[継続サンプル数, VOICEVOX音素, 口形キー]`。配列を先頭から累積して再生位置に対応させる。 `sampleRateHz=24000`、`clock=gapless-decoded-pcm`。先頭の再生位置0はMP3デコーダが遅延を取り除いた最初のサンプルを指す。
- クエリから、前後の無音、モーラの子音・母音、句の休止、速度、ポーズ長を展開する。各音素の長さを24 kHzの256サンプル単位で丸め、合計が元WAVと実デコードMP3の両方に一致することを要求する。無音・促音・唇を閉じる子音を `closed`、日本語母音を `open`、`wide`、`rounded_small`、`wide_open`、`rounded`、その他を `rest` とする。無声化母音は音素として保持する。口形の具体的な描画は後続の実装で行う。
- Infoフレームのencoder delayは全話576サンプル、encoder paddingは576–1,088サンプル。FFmpegが適用した先頭trimは1,105、末尾trimは47–559サンプル。どちらの組から計算しても、デコード後のサンプル数は同じ。ギャップレス再生時にクライアント側で同じ遅延を再度引くとずれる。
- `.envelope.json` は既存の `yorisoi-speech-envelope-v1` に準拠する。元WAVの値をコピーせず、デコード後のMP3 PCMを40 ms窓で測定する。既存の `audioSha256`、`frameMs`、`durationMs`、`levels` に加えてstory IDとrevisionを記録する。
- 両方のsidecarにMP3そのもののSHA-256を記録し、manifestにも各sidecarのSHA-256を記録する。後続の再生ではシーク、再開、速度変更時にもメディアの再生位置から時刻を引く。Issue #48のコードはローカルコミット `454abdd` を参照した。Dolphinの既存debug loaderは WAV hashをキーにした別形式なので、そのまま代用しない。

## 命名と後続工程への引き渡し

```text
manifest.json
SHA256SUMS
audio/ja-JP/{emotion}/{petType}/{storyId}/rNNN/{configurationSha256}/
  {storyId}_rNNN.mp3
  {storyId}_rNNN.lipsync.json
  {storyId}_rNNN.envelope.json
```

[音声保管仕様](audio_storage_spec.md)のID、版、命名を引き継ぐ。manifestは `yorisoi-production-audio-review-v1`。各行に `storyId`、`emotion`、`petType`、`revision`、`sourceRevision`、`sourceContentSha256`、`spokenTextSha256`、`configurationSha256`、MP3の `audioSha256`、`durationSeconds`、`decodedSamples`、`sizeBytes`、`contentType`、クレジットとsidecar参照がある。設定ハッシュには元WAV、クエリ、元の生成設定、エンコード条件とFFmpeg版を含める。

`proposedAssetPath` と `proposedObjectPath` は後続登録用の候補。現行Storyへの `audioPath` と `audioUrl` はnull。アップロード後にしか得られないStorageのgenerationは作らない。Issue #46で承認と現行スキーマを照合してから登録する。Issue #47では実端末のギャップレス読取り、認証付き解決、シーク・再開・失敗時処理を検証する。現行の [再生仕様](podcast_player_spec.md)やplayerの経路は変更していない。

## 実行・再検証

Python 3.9以降とlibmp3lameを含むFFmpegを用意する。既存のWAVと成果物を保持するため、`generate` の出力には未作成の外部ディレクトリーを指定する。全24話の検証後、完成したディレクトリーを指定先に移す。 `verify` は出力を再書き込みせずに、MP3・sidecar・manifestを照合する。再現性の比較には同じFFmpegビルドを使用する。

```bash
SRC="$HOME/Yorisoi_Local_Story_Audio/issue44-final-review"
OUT="$HOME/Yorisoi_Local_Story_Audio/issue45-production-review"
FFMPEG="$(command -v ffmpeg)"
# 初回の生成時のみ
python3 -B tool/prepare_production_story_audio.py generate --source "$SRC" --output "$OUT" --ffmpeg "$FFMPEG"
python3 -B tool/prepare_production_story_audio.py verify --source "$SRC" --output "$OUT" --ffmpeg "$FFMPEG"
(cd "$OUT" && shasum -a 256 -c SHA256SUMS)
YORISOI_FFMPEG="$FFMPEG" python3 -B -m unittest discover -s tool/tests
git diff --check
```

## 検証結果

| 項目 | 結果 |
|---|---|
| 出力件数 | MP3 24、音素sidecar 24、振幅sidecar 24 |
| サイズ | MP3計43,066,080 bytes。全パッケージ45,788,560 bytes |
| 1話のサイズ・時間 | 1,373,760–2,072,736 bytes、114.40–172.64秒 |
| 時間の一致 | VOICEVOXクエリ、元WAV、FFmpegのギャップレスデコード後PCMで全24話一致 |
| 波形の一致 | 各話9区間、計216区間。測定オフセットは全区間0サンプル、最小相関係数0.997926 |
| 音量・ピーク | −26.9〜−23.3 LUFS、元WAVとの差 −0.5〜−0.4 LUFS。最大 −2.4 dBTP、クリップ0サンプル |
| ファイル照合 | Issue #45 SHA-256 73件、元のIssue #44 SHA-256 127件すべて一致 |
| Chrome | ループバックの検証ページで全24話の再生開始と再生位置の進行を確認。Web Audioのデコード後長さは全話一致 |
| 自動テスト | Python 105件合格。実MP3の往復処理、ずれ・改変・ファイル混入の拒否を含む |

犬6話の2分未満とイルカの相対的な音量差は [Issue #44 のレビュー](story_audio_review.md)から継続する。MP3での測定差は記録し、ゲイン補正は加えていない。Chromeは冒頭の再生を確認し、FFmpegは全編デコードした。全編の人によるMP3試聴、Android/iOSでのデコード、口の実描画は別途確認する。

## クレジットと公開前の承認

猫は `VOICEVOX:ずんだもん`、犬は `VOICEVOX:雀松朱司`、うさぎは `VOICEVOX:雨晴はう`、イルカは `VOICEVOX:白上虎太郎`。配布の形態ごとの規約と表示場所は [Issue #44 の公式規約整理](story_audio_review.md#voicevox-音声の利用条件)を参照する。原稿・発音の日本語母語話者レビュー、コンテンツ安全性、配布条件・クレジット、MP3の全編試聴、メンター承認を公開の前に個別に記録する。
