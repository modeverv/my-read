# Irodori-TTS v5 速度・品質ベンチマーク

実行日: 2026-12-16 / Apple M4 Max / 参照音声 assets/asuka.wav（WAV本体と参照音声は含めない）

この結果から、readerのIrodoriを`mlx-community/Irodori-TTS-500M-v3-8bit`から
`mlx-community/Irodori-TTS-v5-Small-MF-fp16`（mlx-audio 0.6.11 / MLX 0.32.5）へ移行しました。

## ファイル

- `summary.md` / `summary.json`: 全16構成の速度（本走）。高負荷時（load average 20〜50）の値。
- `pass2/summary.md`: 主要構成の再計測（load average 3〜14）。数値の比較はこちらを優先。
- `quality.md` / `quality.json`: 信号チェックとmlx-whisper（large-v3-turbo）によるCER。
- `listen/README.md`: 試聴用WAVの構成（WAVは含めない）。
- `texts.json`: 計測文（short / reading / long）。
- `integration/e2e.json` / `integration/asr.json`: 移行後の`kokoro_server.py`経由の確認結果。

## 主な結果

- 1倍のRTFx（音声秒 / 生成秒、pass2）: mlx-v5mf-fp16 約15、mlx-v3-8bit 約5。
  speech.cpp Metal（v5 MF q8）が最速で約22。irodori-ane（ANE）は約12〜24、
  Mac上のCPUのみではirodori-ane `--cpu`が約7〜9で最良。
- `duration_scale` < 1 は速く話すのではなく本文の後半を落とす（v3・v5、全エンジン共通）。
  speed 3の生成はWhisperで本文の約1/3しか認識されない。
  1倍生成を`atempo=2.0,atempo=1.5`で3倍にした音声は全文が認識される。
- そのためreaderは常に1倍で生成し、速度はffmpeg atempoで後から変える。

## 移行後の確認（integration）

`kokoro_server.py`（8765番）へHTTPで送信、warm 3回の中央値。測定中のload averageは約10〜13。

|ケース|生成秒|音声秒|RTFx|
|---|---:|---:|---:|
|Irodori reading 1倍|1.80|20.64|11.5|
|Irodori reading 3倍|1.75|6.88|3.9|
|Irodori long 1倍|2.53|29.55|11.7|
|Irodori long 3倍|2.19|9.85|4.5|
|Kokoro 英語|0.12|5.85|48.4|
|Kokoro 日本語|0.16|8.88|55.9|

3倍の音声は1倍の1/3の長さで、Whisperでも全文を認識（CER reading 0.16、long 0.12）。
同じreadingをプロセス内で直接呼ぶと1倍1.39秒（RTFx約15）、3倍1.60秒でした。
