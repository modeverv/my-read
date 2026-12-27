# 日本語Irodori MLX音声

参照音声の声を再現するローカル音声合成です。日本語と英語を読めます。
追加学習は行いません。参照WAVは`.gitignore`で除外しています。

## 導入

```sh
make my-read-irodori-setup
```

uvと、このプロジェクト対応のPythonが必要です。`uv.lock`のMLX環境を同期し、
モデル・コーデックをHugging Faceから取得します。
既存Kokoroと同じ仮想環境で動き、追加のPyTorchサーバーは不要です。
参照音声と本文はローカルで処理します。

- モデル: `mlx-community/Irodori-TTS-v5-Small-MF-fp16`（MeanFlow、4ステップ）
- ランタイム: `mlx-audio` 0.6.11 / MLX 0.32.5（`uv.lock`で固定）
- 生成設定: チェックポイント既定のステップ数、`duration_scale=1.0`、seed固定
- 音声: `default`（既定）= Irodoriが参照なしで生成した`companion-implementations/assets/irodori-default.wav`、
  `asuka` = 録音`companion-implementations/assets/asuka.wav`
- 出力: 48kHz・モノラル

参照WAVは初回にDACVAE潜在へ変換して保持し、以後の生成で再利用します。
WAVの更新（更新時刻・サイズの変化）を検出すると変換し直します。
1回の生成は最大60秒のため、約120文字ごとに文の切れ目でまとめて生成し、
0.15秒の間を入れて連結します。

### 声（default / asuka）

v5は参照音声なしでも生成できますが、文ごとに別の話者になります。
同じseedでも本文が変わると声が変わり、音高の中央値は108〜286Hzまでばらつきました（男女も入れ替わる）。
Style文（話し方の指定）を付けても167〜254Hzのばらつきが残りました。

そのため`default`は、Irodoriが参照なしで1回だけ生成した約12秒の音声を参照にします。
録音した人の声は使いません。この方式では187〜235Hzに収まり、日本語・英語ともWhisperで全文を認識しました。
`assets/irodori-default.wav`がなければ初回のリクエストで
固定の本文とseedから生成して保存します。消せば次回に作り直します。
好みの声に変えたい場合は、このファイルを別の生成音声に置き換えます。

## Emacs

`M-x my-read-set-japanese-speech-backend`（英語は`M-x my-read-set-english-speech-backend`）で
`irodori`を選択し、本文で`s`を押します。
声は`my/read-irodori-voice`（`"default"`または`"asuka"`）で日英共通です。

閉じかぎ括弧`」`はEmacs側で音声送信前に除去します。表示本文は変更せず、
先読みにも同じ処理を適用します。除去後に空になる区間は送信せず、
連続読み上げでは音声の完了を待たずに次へ進みます。
Irodoriで読み上げている本文で`M-x my-read-change-speed`（または`C-c +` / `C-c -`）を使うと、
日本語は`my/read-japanese-irodori-speed`、英語は`my/read-english-irodori-speed`を
0.5〜3.0倍で変更します（Kokoroは0.5〜2.0倍）。
`my/read-japanese-speech-backend`が別の値でも、実際に読み上げているエンジンが対象です。
Apple音声へ戻すときは同じバックエンド選択で`macos`、Kokoroは`kokoro`を選びます。
日本語と英語の設定は互いに影響しません。

再起動後もIrodoriを既定にする場合:

```elisp
(with-eval-after-load 'my-read
  (setq my/read-japanese-speech-backend 'irodori
        my/read-irodori-voice "default"
        my/read-japanese-irodori-speed 2.5
        my/read-english-irodori-speed 2.5))
(with-eval-after-load 'kokoro-reader
  ;; 英語。voice・speedなど他のkokoro-reader-*はKokoro用のまま残る
  (setq-default kokoro-reader-backend 'irodori))
```

Irodoriの速度は言語ごとに独立管理します。既定値は1.0です。
Appleの毎分語数やKokoroの倍率は保持します。

### 速度は生成後に変える

Irodori（v3・v5とも、全エンジン）は`duration_scale`を1未満にしても速く話しません。
音声が短くなる代わりに本文の後半が欠けます。speed 3で生成した音声をWhisperで
書き起こすと本文の約1/3しか残りません。

そのため常に1倍で生成し、指定速度へffmpegの`atempo`で音程を保ったまま伸縮します。
3倍は`atempo=2,atempo=1.5`のように段を分けます。1倍ではffmpegを呼びません。
ffmpegは`make setup`が仮想環境へリンクしたものを優先し、なければPATHから探します。

## 動作経路と確認

Emacs → 既存のローカルAPI（8000番）→ MLXでIrodori生成 →
WAV → 既存のネイティブ再生・ハイライト・先読み処理。
KokoroとIrodoriのモデルロード・推論は同じ専用スレッドで直列化します。
Irodoriモデルは初回リクエストで読み込み、以後再利用します。

M4 Maxでの計測（warm 3回の中央値）:

|文|1倍の音声秒|1倍の生成秒|3倍の生成秒|
|---|---:|---:|---:|
|reading（91文字）|20.6|1.39（API経由1.80）|1.60（API経由1.75）|
|long（159文字）|29.6|API経由2.53|API経由2.19|

1倍のRTFx（音声秒 / 生成秒）は約15で、旧v3（24ステップ）は約5でした
（他プロセスの負荷がある状態。API経由の計測時はload average約10〜13）。
初回はモデル読込と参照音声の変換を含め約9.5秒です。
3倍で生成した音声もWhisperで全文を認識しました。
詳細は`companion-implementations/outputs/irodori-v5-bench-20261216/`にあります。

### 検討した選択肢

- speech.cpp（Metal）: v5 MFで最速、RTFx約22。別バイナリの導入が必要。
- irodori-ane（ANE）: RTFx約12〜24。約20秒を超える音声はCPUへ戻り遅くなる。
- irodori-cpu: x86専用でApple Siliconでは使えない。
- CPUのみなら irodori-ane `--cpu`（Accelerate）がRTFx約7〜9で最良。
- 既存のmlx-audio環境で動き、Kokoroと同じワーカーで直列化できるため、
  mlx-audio + v5 MF fp16を採用しました（8bitは速くならず品質が下がった）。

`asuka`を選んでいて`companion-implementations/assets/asuka.wav`がない場合は生成を中止します。
エラーはEmacsの`*kokoro-server*`バッファで確認できます。

```sh
make reader-python-test
make my-read-k-ert
git check-ignore -v companion-implementations/assets/asuka.wav
```

資料:
- [mlx-audio](https://github.com/Neywa-Labs/mlx-audio)
- [Irodori MLXモデル](https://huggingface.co/mlx-community/Irodori-TTS-v5-Small-MF-fp16)
