# Irodori-TTS v5 bench: audio quality and intelligibility check

Source WAVs: `results/<config>/<text>-s<speed>.wav` (main pass, 16 configs x 3 texts x 3 speeds = 144). Control: each config's speed-1 WAV sped up 3x with ffmpeg `atempo=2.0,atempo=1.5` (pitch preserving), in `asr/control/<config>/<text>-s1x3.wav`.

ASR: mlx-whisper 0.4.3, `mlx-community/whisper-large-v3-turbo`, language ja, temperature 0, no previous-text conditioning. CER = Levenshtein / reference length after NFKC, digits -> kanji numerals, punctuation/space removal. Kana CER converts reference and hypothesis to hiragana with pykakasi 2.3.0 (long-vowel mark dropped, 今日 forced to きょう). The trailing Whisper hallucination `ご視聴ありがとうございました` / `ありがとうございました` was stripped before scoring (12 files, all v5 long speed 1; it is triggered by the clip ending right at the last word). Coverage = fraction of the reference kana up to the last aligned run of >= 3 characters (how far into the text the ASR got).

Whisper CER is an intelligibility proxy, not a listening test. ~0.05-0.10 on speed 1 is ASR noise (e.g. 書架 -> 書家, 喫茶店 -> 起点).

## Main finding: model-native speed 2/3 drops text, it does not speak faster

For every engine and both model generations (v3 baseline and v5 MF/RF), the speed-2 and speed-3 WAVs have the right length (1/2, 1/3) but contain only the first ~1/speed of the text, spoken at roughly the normal rate; the rest is missing or turns into mumble at the end.

Evidence:
- Recognised kana per second of speech is ~5-7 at speeds 1, 2 and 3 alike (v5 ~5.3 at s1, ~6 at s2/s3), while the full text at speed 3 would need ~15-17 kana/s. The 1x-then-atempo-3x control is recognised at ~15-16 kana/s, so Whisper can decode 3x Japanese speech.
- Word timestamps on the long text: the first sentence (…わけではない) ends at ~4.5-5.5 s in the speed-1, -2 and -3 files alike (speechcpp-v5mf-q8-metal 5.2 / 4.8 / 4.5 s; ane-v5mf 5.2 / 5.1 / 5.2 s). Speed-3 ends after sentence 2 (近い) at ~10 s.
- The ane-v5mf short-text RMS envelopes of s1/s2/s3 are identical for the first ~1.3 s (こんにちは at the same pace).
- Transcripts at speed 3 are clean prefixes, e.g. long-s3 (speechcpp, torch, ane, mlx-v5): `人間の記憶は図書館の書家のように整然と並んでいるわけではないむしろそれは絶えず書き換えられる下書きの束に近い` and nothing else.
- The v3 baseline is the same or worse (long s3 is unrecognisable: `どうかをこうしろ私がとすまだなかしらねねね`).

Consequence: the speed-2/3 timing rows in summary.md measure generation of truncated audio. For 3x listening, generate at speed 1 and speed up playback (atempo / player rate). The relevant budget is then speed-1 RTFx >= 3 (all v5 MF configs on GPU/ANE are at 10-23).

## CER by config and speed (mean of short, reading, long)

| config | s1 raw | s1 kana | s2 raw | s2 kana | s3 raw | s3 kana | s3 coverage | control 1x->3x raw | control kana | control coverage |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| mlx-v3-8bit | 0.006 | 0.000 | 0.501 | 0.471 | 0.686 | 0.678 | 0.58 | 0.130 | 0.091 | 0.99 |
| mlx-v3-8bit-rerun | 0.006 | 0.000 | 0.501 | 0.471 | 0.686 | 0.678 | 0.58 | 0.130 | 0.091 | 0.99 |
| mlx-v5mf-8bit | 0.032 | 0.024 | 0.443 | 0.423 | 0.660 | 0.660 | 0.32 | 0.224 | 0.176 | 1.00 |
| mlx-v5mf-fp16 | 0.002 | 0.000 | 0.434 | 0.419 | 0.656 | 0.639 | 0.35 | 0.213 | 0.152 | 1.00 |
| mlx-v5rf-8bit | 0.011 | 0.007 | 0.416 | 0.403 | 0.628 | 0.611 | 0.39 | 0.082 | 0.084 | 0.99 |
| speechcpp-v5mf-q8-metal | 0.010 | 0.010 | 0.398 | 0.389 | 0.675 | 0.655 | 0.34 | 0.144 | 0.126 | 0.99 |
| speechcpp-v5mf-q6k-metal | 0.098 | 0.082 | 0.402 | 0.392 | 0.675 | 0.655 | 0.34 | 0.264 | 0.214 | 0.99 |
| speechcpp-v5rf-q8-metal | 0.002 | 0.000 | 0.398 | 0.389 | 0.638 | 0.618 | 0.52 | 0.203 | 0.104 | 1.00 |
| speechcpp-v5mf-q8-cpu | 0.018 | 0.011 | 0.398 | 0.389 | 0.671 | 0.640 | 0.36 | 0.117 | 0.095 | 0.99 |
| ane-v5mf | 0.020 | 0.014 | 0.450 | 0.447 | 0.675 | 0.652 | 0.35 | 0.088 | 0.084 | 0.99 |
| ane-v5rf | 0.002 | 0.000 | 0.406 | 0.395 | 0.633 | 0.615 | 0.39 | 0.107 | 0.103 | 1.00 |
| ane-v5mf-cpu | 0.025 | 0.014 | 0.486 | 0.475 | 0.662 | 0.652 | 0.34 | 0.083 | 0.056 | 0.99 |
| torch-v5mf-mps | 0.002 | 0.000 | 0.412 | 0.380 | 0.615 | 0.594 | 0.41 | 0.064 | 0.047 | 0.99 |
| torch-v5mf-mps-nowm | 0.002 | 0.000 | 0.412 | 0.380 | 0.615 | 0.594 | 0.41 | 0.096 | 0.051 | 0.99 |
| torch-v5mf-cpu | 0.019 | 0.013 | 0.463 | 0.450 | 0.660 | 0.656 | 0.34 | 0.150 | 0.129 | 0.99 |
| torch-v5mf-cpu-nowm | 0.019 | 0.013 | 0.463 | 0.450 | 0.660 | 0.656 | 0.34 | 0.130 | 0.111 | 1.00 |

## Kana CER per text (s1 / s2 / s3 / control)

| config | short | reading | long |
|---|---|---|---|
| mlx-v3-8bit | 0.00 / 0.27 / 0.46 / 0.15 | 0.00 / 0.54 / 0.65 / 0.04 | 0.00 / 0.61 / 0.93 / 0.09 |
| mlx-v3-8bit-rerun | 0.00 / 0.27 / 0.46 / 0.15 | 0.00 / 0.54 / 0.65 / 0.04 | 0.00 / 0.61 / 0.93 / 0.09 |
| mlx-v5mf-8bit | 0.00 / 0.44 / 0.77 / 0.15 | 0.06 / 0.39 / 0.57 / 0.24 | 0.01 / 0.44 / 0.64 / 0.14 |
| mlx-v5mf-fp16 | 0.00 / 0.44 / 0.71 / 0.25 | 0.00 / 0.39 / 0.57 / 0.08 | 0.00 / 0.43 / 0.64 / 0.12 |
| mlx-v5rf-8bit | 0.02 / 0.44 / 0.62 / 0.10 | 0.00 / 0.39 / 0.57 / 0.05 | 0.00 / 0.38 / 0.64 / 0.10 |
| speechcpp-v5mf-q8-metal | 0.00 / 0.44 / 0.65 / 0.00 | 0.03 / 0.25 / 0.68 / 0.17 | 0.00 / 0.48 / 0.64 / 0.21 |
| speechcpp-v5mf-q6k-metal | 0.00 / 0.44 / 0.65 / 0.06 | 0.20 / 0.26 / 0.68 / 0.43 | 0.04 / 0.48 / 0.64 / 0.15 |
| speechcpp-v5rf-q8-metal | 0.00 / 0.44 / 0.65 / 0.08 | 0.00 / 0.25 / 0.57 / 0.12 | 0.00 / 0.48 / 0.64 / 0.11 |
| speechcpp-v5mf-q8-cpu | 0.00 / 0.44 / 0.65 / 0.00 | 0.00 / 0.25 / 0.62 / 0.10 | 0.03 / 0.48 / 0.66 / 0.18 |
| ane-v5mf | 0.00 / 0.44 / 0.65 / 0.19 | 0.00 / 0.38 / 0.67 / 0.00 | 0.04 / 0.52 / 0.64 / 0.06 |
| ane-v5rf | 0.00 / 0.44 / 0.65 / 0.15 | 0.00 / 0.27 / 0.56 / 0.08 | 0.00 / 0.48 / 0.64 / 0.08 |
| ane-v5mf-cpu | 0.00 / 0.44 / 0.65 / 0.08 | 0.00 / 0.46 / 0.67 / 0.01 | 0.04 / 0.52 / 0.64 / 0.08 |
| torch-v5mf-mps | 0.00 / 0.33 / 0.58 / 0.08 | 0.00 / 0.28 / 0.56 / 0.01 | 0.00 / 0.52 / 0.64 / 0.05 |
| torch-v5mf-mps-nowm | 0.00 / 0.33 / 0.58 / 0.08 | 0.00 / 0.28 / 0.56 / 0.02 | 0.00 / 0.52 / 0.64 / 0.05 |
| torch-v5mf-cpu | 0.00 / 0.44 / 0.73 / 0.21 | 0.04 / 0.40 / 0.60 / 0.06 | 0.00 / 0.51 / 0.64 / 0.12 |
| torch-v5mf-cpu-nowm | 0.00 / 0.44 / 0.73 / 0.19 | 0.04 / 0.40 / 0.60 / 0.07 | 0.00 / 0.51 / 0.64 / 0.08 |

## Signal checks (144 generated WAVs)

All files: finite, non-silent, 48 kHz, mono, PCM 16-bit. Silence threshold for lead/trail/pause: 10 ms frames below max(-50 dBFS, loudest frame - 40 dB).

| config | files with clipped samples (abs >= 0.999) | max clipped samples in a file | longest clip run | active-speech RMS dBFS | max lead silence s | max trail silence s | longest internal pause s |
|---|---:|---:|---:|---|---:|---:|---:|
| mlx-v3-8bit | 5/9 | 3 | 2 | -17.6 to -15.4 | 1.01 | 1.04 | 1.10 |
| mlx-v3-8bit-rerun | 5/9 | 3 | 2 | -17.6 to -15.4 | 1.01 | 1.04 | 1.10 |
| mlx-v5mf-8bit | 8/9 | 7 | 2 | -18.3 to -14.2 | 0.32 | 0.68 | 1.52 |
| mlx-v5mf-fp16 | 8/9 | 5 | 2 | -18.3 to -14.2 | 0.33 | 0.68 | 1.57 |
| mlx-v5rf-8bit | 8/9 | 16 | 2 | -17.8 to -13.9 | 0.34 | 0.76 | 1.66 |
| speechcpp-v5mf-q8-metal | 8/9 | 12 | 2 | -17.5 to -14.9 | 0.28 | 0.01 | 0.41 |
| speechcpp-v5mf-q6k-metal | 8/9 | 13 | 2 | -18.3 to -15.1 | 0.29 | 0.00 | 0.49 |
| speechcpp-v5rf-q8-metal | 9/9 | 26 | 3 | -17.5 to -14.5 | 0.26 | 0.06 | 0.33 |
| speechcpp-v5mf-q8-cpu | 8/9 | 11 | 2 | -17.4 to -15.4 | 0.28 | 0.00 | 0.39 |
| ane-v5mf | 9/9 | 11 | 2 | -17.8 to -14.6 | 0.38 | 0.54 | 0.51 |
| ane-v5rf | 9/9 | 23 | 2 | -17.8 to -14.1 | 0.30 | 0.00 | 0.27 |
| ane-v5mf-cpu | 9/9 | 11 | 2 | -17.7 to -14.7 | 0.38 | 0.54 | 0.51 |
| torch-v5mf-mps | 7/9 | 11 | 2 | -18.2 to -14.7 | 0.26 | 0.38 | 0.43 |
| torch-v5mf-mps-nowm | 8/9 | 14 | 2 | -18.2 to -14.7 | 0.26 | 0.37 | 0.43 |
| torch-v5mf-cpu | 6/9 | 8 | 2 | -18.0 to -14.3 | 0.29 | 0.80 | 1.83 |
| torch-v5mf-cpu-nowm | 6/9 | 9 | 2 | -18.0 to -14.3 | 0.29 | 0.80 | 1.83 |

Notes:
- Clipping is light everywhere (<= 26 samples per file, runs of <= 3 samples): outputs are peak-normalised to full scale. Not audible as distortion in ASR terms, but a -1 dB headroom would be cleaner.
- mlx-v3-8bit has ~1 s leading and trailing silence at speed 1 (eats into the timing budget and playback).
- 1.3-1.8 s internal pauses: mlx-v5 reading s1 / long s3, torch-cpu reading s1-s2 / long s1 (long breath pause after a sentence).
- speech.cpp ends files with essentially no trailing silence; together with the long-s1 Whisper hallucination this suggests v5 tails are cut tight (not a defect for concatenated playback).
- `mlx-v3-8bit` vs `-rerun`, `torch-*` vs `-nowm`: identical transcripts (deterministic seed; the watermark is inaudible to ASR).

## Other defects found

- speechcpp-v5mf-q6k-metal reading s1 is garbled in the middle (kana CER 0.20; Whisper hears `暖かい風雨を通ってしまうと…景色が冷やかにくっていました` for `温かいコーヒーを一口飲むと…景色が少しだけ明るく見えました`). Its 3x control is the worst of all (0.43). Q8_0 with the same seed is clean (0.03). One sample only, but a hint that Q6_K costs quality.
- mlx-v5mf-8bit reading s1: `久しぶりだね` heard as `一作りならね` (kana CER 0.06); fp16 is clean.
- v3 baseline at speed 3 is worse than v5 (long s3 unintelligible; reading s3 repeats 友人を). Its s3 coverage of 0.58 is inflated by a matched fragment near the end, not by real content.
- Speed-2 files lose roughly 40-50 % of the text for every engine; speech.cpp/ane-rf keep a little more of reading (coverage ~0.75).
- The second-pass WAVs in results/pass2 were not analysed (same configs and seed).

## Listening pack

`~/.cache/irodori-bench/listen/` (see its README.md for the spoken order and start times):
- `reading-<config>.wav`: reading text at speed 1, 2, 3, 0.7 s gaps, mono 48 kHz, RMS-matched to -20 dBFS on speech frames.
- `reading-all-configs-s3.wav`: every config's model-generated speed-3 clip in sequence.
- `reading-all-configs-s1-atempo3x.wav`: the control (speed-1 clip played 3x) in the same order.

