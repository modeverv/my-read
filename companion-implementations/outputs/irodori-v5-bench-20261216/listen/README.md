# Listening pack (reading text)

All files: mono, 48 kHz, 16-bit, each clip RMS-matched to -20 dBFS (active speech frames),
soft peak limiter at -0.3 dBFS only where needed. 0.7 s silence between clips.

Text: 午後三時、駅前の小さな喫茶店で友人を待っていました。温かいコーヒーを一口飲むと、雨に濡れた街の景色が、少しだけ明るく見えました。「お待たせ。久しぶりだね」と、懐かしい声が聞こえます。

## Per-config files: reading-<config>.wav = speed 1, speed 2, speed 3

- reading-mlx-v3-8bit.wav (35.9 s)
- reading-mlx-v3-8bit-rerun.wav (35.9 s)
- reading-mlx-v5mf-8bit.wav (39.2 s)
- reading-mlx-v5mf-fp16.wav (39.2 s)
- reading-mlx-v5rf-8bit.wav (39.2 s)
- reading-speechcpp-v5mf-q8-metal.wav (39.2 s)
- reading-speechcpp-v5mf-q6k-metal.wav (39.5 s)
- reading-speechcpp-v5rf-q8-metal.wav (39.2 s)
- reading-speechcpp-v5mf-q8-cpu.wav (39.2 s)
- reading-ane-v5mf.wav (39.2 s)
- reading-ane-v5rf.wav (39.2 s)
- reading-ane-v5mf-cpu.wav (39.2 s)
- reading-torch-v5mf-mps.wav (39.2 s)
- reading-torch-v5mf-mps-nowm.wav (39.2 s)
- reading-torch-v5mf-cpu.wav (39.2 s)
- reading-torch-v5mf-cpu-nowm.wav (39.2 s)

## reading-all-configs-s3.wav

Every config's model-generated speed-3 reading clip in this order, 1.0 s silence between.

| # | starts at | config |
|---:|---:|---|
| 1 |    0.0 s | mlx-v3-8bit |
| 2 |    7.3 s | mlx-v3-8bit-rerun |
| 3 |   14.6 s | mlx-v5mf-8bit |
| 4 |   22.4 s | mlx-v5mf-fp16 |
| 5 |   30.3 s | mlx-v5rf-8bit |
| 6 |   38.2 s | speechcpp-v5mf-q8-metal |
| 7 |   46.1 s | speechcpp-v5mf-q6k-metal |
| 8 |   54.0 s | speechcpp-v5rf-q8-metal |
| 9 |   61.9 s | speechcpp-v5mf-q8-cpu |
| 10 |   69.7 s | ane-v5mf |
| 11 |   77.6 s | ane-v5rf |
| 12 |   85.5 s | ane-v5mf-cpu |
| 13 |   93.4 s | torch-v5mf-mps |
| 14 |  101.2 s | torch-v5mf-mps-nowm |
| 15 |  109.1 s | torch-v5mf-cpu |
| 16 |  117.0 s | torch-v5mf-cpu-nowm |

## reading-all-configs-s1-atempo3x.wav

Control: every config's speed-1 reading clip played 3x with ffmpeg atempo=2.0,atempo=1.5 (pitch preserving), same order.

| # | starts at | config |
|---:|---:|---|
| 1 |    0.0 s | mlx-v3-8bit |
| 2 |    7.3 s | mlx-v3-8bit-rerun |
| 3 |   14.5 s | mlx-v5mf-8bit |
| 4 |   22.4 s | mlx-v5mf-fp16 |
| 5 |   30.3 s | mlx-v5rf-8bit |
| 6 |   38.2 s | speechcpp-v5mf-q8-metal |
| 7 |   46.1 s | speechcpp-v5mf-q6k-metal |
| 8 |   54.0 s | speechcpp-v5rf-q8-metal |
| 9 |   61.8 s | speechcpp-v5mf-q8-cpu |
| 10 |   69.7 s | ane-v5mf |
| 11 |   77.6 s | ane-v5rf |
| 12 |   85.5 s | ane-v5mf-cpu |
| 13 |   93.3 s | torch-v5mf-mps |
| 14 |  101.2 s | torch-v5mf-mps-nowm |
| 15 |  109.1 s | torch-v5mf-cpu |
| 16 |  117.0 s | torch-v5mf-cpu-nowm |
