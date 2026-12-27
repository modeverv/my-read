# Irodori-TTS speed benchmark (Apple M4 Max, asuka.wav reference voice)

Timed = wall clock per call, warm (model already loaded), median of 3 runs. RTFx = audio_seconds / warm_median.
Keep-up margin at 3x = audio_seconds(speed 3) / warm_median(speed 3); > 1 means generation keeps ahead of 3x playback.

## Overview

| config | load s | short s1 RTFx | reading s1 RTFx | long s1 RTFx | margin@3x reading | margin@3x long | warm s (long, speed 3) | load avg before |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| mlx-v3-8bit | 0.50 | 5.2 | 5.1 | 4.8 | 4.1 | 4.5 | 2.02 | 5.99 20.86 24.30 |
| mlx-v5mf-8bit | 2.58 | 16.4 | 15.9 | 15.4 | 14.8 | 14.8 | 0.68 | 4.57 16.36 22.20 |
| mlx-v5mf-fp16 | 1.95 | 15.5 | 15.4 | 15.3 | 14.3 | 14.6 | 0.70 | 3.89 14.70 21.32 |
| speechcpp-v5mf-q8-metal | 0.68 | 19.2 | 22.6 | 22.0 | 17.5 | 16.2 | 0.62 | 3.14 13.16 20.45 |
| speechcpp-v5mf-q6k-metal | 0.85 | 18.6 | 19.4 | 17.4 | 11.8 | 15.5 | 0.65 | 4.05 12.38 19.91 |
| ane-v5mf | 3.54 | 23.5 | 12.2 | 15.6 | 21.8 | 25.7 | 0.39 | 13.93 13.85 20.14 |
| torch-v5mf-mps | 17.03 | 8.6 | 10.0 | 11.3 | 9.0 | 10.7 | 0.95 | 11.92 13.46 19.71 |
| mlx-v3-8bit-rerun | 0.51 | 4.8 | 5.2 | 4.7 | 3.6 | 4.1 | 2.24 | 12.14 13.31 19.13 |

## Per config

### mlx-v3-8bit

mlx-audio 0.5.6 (mlx 0.32.2) / mlx-community/Irodori-TTS-500M-v3-8bit / gpu (Metal, MLX) / 8bit (MLX affine quantized) / load 0.50 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 3.28 | 1.68 | 1.65, 1.68, 1.77 | 8.80 | 5.2 |
| short | 2 | 1.06 | 1.11 | 1.08, 1.11, 1.13 | 4.40 | 4.0 |
| short | 3 | 0.88 | 0.90 | 0.90, 0.90, 0.90 | 2.92 | 3.2 |
| reading | 1 | 3.63 | 3.67 | 3.68, 3.67, 3.65 | 18.80 | 5.1 |
| reading | 2 | 2.08 | 2.11 | 2.11, 2.29, 2.03 | 9.40 | 4.5 |
| reading | 3 | 1.50 | 1.52 | 1.52, 1.52, 1.51 | 6.28 | 4.1 |
| long | 1 | 5.17 | 5.65 | 5.65, 5.82, 5.25 | 27.28 | 4.8 |
| long | 2 | 2.80 | 2.81 | 2.85, 2.78, 2.81 | 13.64 | 4.9 |
| long | 3 | 1.96 | 2.02 | 2.04, 1.98, 2.02 | 9.08 | 4.5 |

### mlx-v5mf-8bit

mlx-audio / mlx-community/Irodori-TTS-v5-Small-MF-8bit / mlx-gpu (Metal) / 8bit (MLX affine quant), MeanFlow / load 2.58 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 1.48 | 0.57 | 0.57, 0.57, 0.57 | 9.36 | 16.4 |
| short | 2 | 0.31 | 0.32 | 0.32, 0.32, 0.32 | 4.68 | 14.6 |
| short | 3 | 0.22 | 0.23 | 0.23, 0.23, 0.23 | 3.12 | 13.7 |
| reading | 1 | 1.30 | 1.30 | 1.30, 1.30, 1.31 | 20.64 | 15.9 |
| reading | 2 | 0.67 | 0.68 | 0.69, 0.68, 0.68 | 10.32 | 15.1 |
| reading | 3 | 0.47 | 0.46 | 0.46, 0.47, 0.46 | 6.88 | 14.8 |
| long | 1 | 1.95 | 1.96 | 1.97, 1.96, 1.96 | 30.32 | 15.4 |
| long | 2 | 1.03 | 1.04 | 1.05, 1.04, 1.02 | 15.16 | 14.5 |
| long | 3 | 0.68 | 0.68 | 0.68, 0.69, 0.68 | 10.12 | 14.8 |

### mlx-v5mf-fp16

mlx-audio / mlx-community/Irodori-TTS-v5-Small-MF-fp16 / mlx-gpu (Metal) / fp16, MeanFlow / load 1.95 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 1.18 | 0.61 | 0.62, 0.61, 0.59 | 9.36 | 15.5 |
| short | 2 | 0.31 | 0.33 | 0.35, 0.33, 0.33 | 4.68 | 14.0 |
| short | 3 | 0.24 | 0.24 | 0.24, 0.24, 0.24 | 3.12 | 12.9 |
| reading | 1 | 1.34 | 1.34 | 1.34, 1.32, 1.34 | 20.64 | 15.4 |
| reading | 2 | 0.68 | 0.68 | 0.68, 0.68, 0.69 | 10.32 | 15.2 |
| reading | 3 | 0.48 | 0.48 | 0.48, 0.49, 0.48 | 6.88 | 14.3 |
| long | 1 | 2.01 | 1.98 | 1.98, 1.97, 2.00 | 30.32 | 15.3 |
| long | 2 | 1.03 | 1.03 | 1.03, 1.03, 1.03 | 15.16 | 14.7 |
| long | 3 | 0.70 | 0.70 | 0.70, 0.69, 0.70 | 10.12 | 14.6 |

### speechcpp-v5mf-q8-metal

speech.cpp 0.18.1 (macos-arm64-metal release) / irodori-tts-v5-mf:q8_0 (Irodori-TTS-v5-Small-MF) / gpu (MTL0) / Q8_0 weights, F32 codec / load 0.68 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 0.49 | 0.49 | 0.49, 0.49, 0.49 | 9.32 | 19.2 |
| short | 2 | 0.32 | 0.32 | 0.32, 0.32, 0.32 | 4.68 | 14.8 |
| short | 3 (seconds=3.107) | 0.17 | 0.17 | 0.17, 0.17, 0.17 | 3.11 | 18.3 |
| reading | 1 | 0.91 | 0.91 | 0.91, 0.91, 0.91 | 20.60 | 22.6 |
| reading | 2 | 0.53 | 0.53 | 0.53, 0.53, 0.54 | 10.28 | 19.3 |
| reading | 3 | 0.39 | 0.39 | 0.39, 0.39, 0.39 | 6.88 | 17.5 |
| long | 1 | 1.40 | 1.38 | 1.36, 1.38, 1.41 | 30.28 | 22.0 |
| long | 2 | 0.74 | 0.76 | 0.75, 0.76, 0.77 | 15.16 | 20.0 |
| long | 3 | 0.57 | 0.62 | 0.60, 0.62, 0.62 | 10.08 | 16.2 |

### speechcpp-v5mf-q6k-metal

speech.cpp 0.18.1 (macos-arm64-metal release) / irodori-tts-v5-mf:q6_k (Irodori-TTS-v5-Small-MF) / gpu (MTL0) / Q6_K weights, F32 codec / load 0.85 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 0.51 | 0.50 | 0.51, 0.50, 0.50 | 9.36 | 18.6 |
| short | 2 | 0.33 | 0.33 | 0.33, 0.33, 0.33 | 4.68 | 14.3 |
| short | 3 (seconds=3.120) | 0.18 | 0.18 | 0.18, 0.18, 0.18 | 3.12 | 17.6 |
| reading | 1 | 1.02 | 1.07 | 1.02, 1.07, 1.11 | 20.76 | 19.4 |
| reading | 2 | 0.65 | 0.76 | 0.66, 0.76, 0.96 | 10.40 | 13.7 |
| reading | 3 | 0.70 | 0.59 | 0.63, 0.59, 0.55 | 6.92 | 11.8 |
| long | 1 | 1.83 | 1.75 | 1.81, 1.75, 1.71 | 30.44 | 17.4 |
| long | 2 | 0.93 | 0.91 | 0.91, 0.93, 0.91 | 15.24 | 16.7 |
| long | 3 | 0.65 | 0.65 | 0.65, 0.65, 0.67 | 10.12 | 15.5 |

### ane-v5mf

irodori-ane 0.4.0 / irodori-tts-v5-mf (Q8_0 GGUF + coreml-v4.2) / Core ML (CPU+ANE, OS-assigned) + CPU (text/cond) / Core ML W8A16 DiT+codec (coreml-v4.2); GGUF Q8_0 for CPU parts / load 3.54 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 0.39 | 0.40 | 0.40, 0.41, 0.40 | 9.32 | 23.5 |
| short | 2 | 0.29 | 0.31 | 0.31, 0.31, 0.29 | 4.68 | 15.2 |
| short | 3 | 0.25 | 0.25 | 0.25, 0.24, 0.25 | 3.12 | 12.5 |
| reading | 1 | 1.90 | 1.69 | 1.75, 1.69, 1.67 | 20.60 | 12.2 |
| reading | 2 | 0.71 | 0.50 | 0.50, 0.50, 0.50 | 10.28 | 20.4 |
| reading | 3 | 0.31 | 0.32 | 0.32, 0.32, 0.31 | 6.88 | 21.8 |
| long | 1 | 1.94 | 1.94 | 1.94, 1.96, 1.94 | 30.28 | 15.6 |
| long | 2 | 0.62 | 0.61 | 0.62, 0.61, 0.61 | 15.12 | 24.6 |
| long | 3 | 0.40 | 0.39 | 0.39, 0.39, 0.40 | 10.08 | 25.7 |

### torch-v5mf-mps

official-pytorch (Aratako/Irodori-TTS) / Aratako/Irodori-TTS-v5-Small-MF / model=mps codec=mps / fp32 / load 17.03 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 2.22 | 1.09 | 0.99, 1.10, 1.09 | 9.36 | 8.6 |
| short | 2 | 0.83 | 0.63 | 0.61, 0.64, 0.63 | 4.68 | 7.4 |
| short | 3 | 0.69 | 0.48 | 0.47, 0.48, 0.50 | 3.12 | 6.5 |
| reading | 1 | 2.29 | 2.07 | 2.11, 2.07, 2.07 | 20.64 | 10.0 |
| reading | 2 | 1.29 | 1.08 | 1.05, 1.08, 1.11 | 10.32 | 9.5 |
| reading | 3 | 0.96 | 0.76 | 0.75, 0.77, 0.76 | 6.88 | 9.0 |
| long | 1 | 2.99 | 2.69 | 2.69, 2.71, 2.69 | 30.32 | 11.3 |
| long | 2 | 1.51 | 1.38 | 1.38, 1.38, 1.38 | 15.16 | 11.0 |
| long | 3 | 1.05 | 0.95 | 0.92, 0.95, 0.95 | 10.12 | 10.7 |

### mlx-v3-8bit-rerun

mlx-audio 0.5.6 (mlx 0.32.2) / mlx-community/Irodori-TTS-500M-v3-8bit / gpu (Metal, MLX) / 8bit (MLX affine quantized) / load 0.51 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 3.78 | 1.83 | 1.84, 1.83, 1.77 | 8.80 | 4.8 |
| short | 2 | 1.08 | 1.14 | 1.09, 1.14, 1.16 | 4.40 | 3.9 |
| short | 3 | 0.89 | 0.91 | 0.92, 0.90, 0.91 | 2.92 | 3.2 |
| reading | 1 | 3.65 | 3.59 | 3.53, 3.59, 3.94 | 18.80 | 5.2 |
| reading | 2 | 2.07 | 2.13 | 2.07, 2.13, 2.24 | 9.40 | 4.4 |
| reading | 3 | 1.65 | 1.74 | 1.74, 1.76, 1.71 | 6.28 | 3.6 |
| long | 1 | 5.80 | 5.80 | 5.80, 5.80, 5.76 | 27.28 | 4.7 |
| long | 2 | 3.12 | 3.02 | 3.02, 2.99, 3.05 | 13.64 | 4.5 |
| long | 3 | 2.14 | 2.24 | 2.25, 2.14, 2.24 | 9.08 | 4.1 |

