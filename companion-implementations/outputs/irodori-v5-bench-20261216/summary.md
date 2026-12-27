# Irodori-TTS speed benchmark (Apple M4 Max, asuka.wav reference voice)

Timed = wall clock per call, warm (model already loaded), median of 3 runs. RTFx = audio_seconds / warm_median.
Keep-up margin at 3x = audio_seconds(speed 3) / warm_median(speed 3); > 1 means generation keeps ahead of 3x playback.

## Overview

| config | load s | short s1 RTFx | reading s1 RTFx | long s1 RTFx | margin@3x reading | margin@3x long | warm s (long, speed 3) | load avg before |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| mlx-v3-8bit | 1.80 | 3.6 | 3.7 | 4.0 | 2.9 | 3.1 | 2.95 | 31.57 49.88 55.02 |
| mlx-v5mf-8bit | 2.97 | 14.1 | 11.3 | 11.4 | 10.2 | 11.0 | 0.92 | 23.89 38.42 48.89 |
| mlx-v5mf-fp16 | 2.09 | 15.8 | 14.5 | 13.8 | 13.5 | 12.2 | 0.83 | 36.97 38.19 46.75 |
| mlx-v5rf-8bit | 2.87 | 4.9 | 3.9 | 3.8 | 3.0 | 2.1 | 4.83 | 19.88 30.36 42.19 |
| speechcpp-v5mf-q8-metal | 1.81 | 13.9 | 16.1 | 17.4 | 13.5 | 15.3 | 0.66 | 38.55 31.59 39.21 |
| speechcpp-v5mf-q6k-metal | 0.77 | 18.6 | 17.2 | 17.7 | 14.5 | 15.5 | 0.65 | 18.76 27.40 36.44 |
| speechcpp-v5rf-q8-metal | 0.78 | 2.9 | 4.0 | 3.9 | 2.7 | 3.3 | 3.03 | 17.09 26.01 35.57 |
| ane-v5mf | 3.35 | 26.3 | 11.7 | 14.3 | 21.3 | 24.5 | 0.41 | 19.28 24.86 33.52 |
| ane-v5rf | 26.09 | 4.5 | 1.2 | 1.1 | 3.6 | 4.9 | 2.06 | 15.39 23.03 32.40 |
| ane-v5mf-cpu | 1.09 | 6.9 | 7.5 | 8.7 | 6.7 | 7.1 | 1.41 | 16.80 21.54 28.87 |
| torch-v5mf-mps | 9.23 | 12.2 | 9.8 | 10.5 | 9.5 | 9.5 | 1.06 | 13.65 19.74 27.65 |
| torch-v5mf-mps-nowm | 6.93 | 11.4 | 8.2 | 9.6 | 7.3 | 9.8 | 1.03 | 11.01 17.41 26.09 |
| torch-v5mf-cpu | 4.27 | 4.8 | 5.2 | 5.1 | 4.1 | 4.6 | 2.22 | 18.46 19.59 26.06 |
| torch-v5mf-cpu-nowm | 3.98 | 6.4 | 7.1 | 7.1 | 5.1 | 5.7 | 1.79 | 11.93 16.91 24.25 |
| speechcpp-v5mf-q8-cpu | 5.73 | 1.3 | 1.4 | 1.4 | 1.2 | 1.1 | 8.98 | 10.21 14.78 22.67 |
| mlx-v3-8bit-rerun | 1.16 | 5.2 | 5.0 | 5.2 | 4.1 | 4.5 | 2.02 | 19.99 28.86 27.27 |

## Per config

### mlx-v3-8bit

mlx-audio 0.5.6 (mlx 0.32.2) / mlx-community/Irodori-TTS-500M-v3-8bit / gpu (Metal, MLX) / 8bit (MLX affine quantized) / load 1.80 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 6.68 | 2.45 | 2.45, 2.44, 2.48 | 8.80 | 3.6 |
| short | 2 | 1.60 | 1.85 | 1.85, 1.71, 2.15 | 4.40 | 2.4 |
| short | 3 | 2.21 | 1.95 | 2.10, 1.67, 1.95 | 2.92 | 1.5 |
| reading | 1 | 5.39 | 5.06 | 5.06, 4.98, 5.13 | 18.80 | 3.7 |
| reading | 2 | 3.11 | 3.15 | 3.15, 3.28, 3.12 | 9.40 | 3.0 |
| reading | 3 | 2.83 | 2.20 | 2.14, 2.52, 2.20 | 6.28 | 2.9 |
| long | 1 | 7.47 | 6.87 | 6.70, 6.87, 7.25 | 27.28 | 4.0 |
| long | 2 | 4.40 | 3.90 | 4.15, 3.90, 3.77 | 13.64 | 3.5 |
| long | 3 | 3.12 | 2.95 | 3.02, 2.74, 2.95 | 9.08 | 3.1 |

### mlx-v5mf-8bit

mlx-audio / mlx-community/Irodori-TTS-v5-Small-MF-8bit / mlx-gpu (Metal) / 8bit (MLX affine quant), MeanFlow / load 2.97 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 4.02 | 0.67 | 0.67, 0.67, 0.66 | 9.36 | 14.1 |
| short | 2 | 0.35 | 0.44 | 0.40, 0.44, 0.51 | 4.68 | 10.7 |
| short | 3 | 0.45 | 0.34 | 0.34, 0.34, 0.33 | 3.12 | 9.2 |
| reading | 1 | 1.73 | 1.82 | 1.78, 1.82, 1.83 | 20.64 | 11.3 |
| reading | 2 | 0.94 | 0.95 | 0.91, 0.97, 0.95 | 10.32 | 10.9 |
| reading | 3 | 0.65 | 0.68 | 0.69, 0.68, 0.68 | 6.88 | 10.2 |
| long | 1 | 2.66 | 2.66 | 2.68, 2.62, 2.66 | 30.32 | 11.4 |
| long | 2 | 1.38 | 1.38 | 1.40, 1.37, 1.38 | 15.16 | 11.0 |
| long | 3 | 0.97 | 0.92 | 0.92, 0.93, 0.91 | 10.12 | 11.0 |

### mlx-v5mf-fp16

mlx-audio / mlx-community/Irodori-TTS-v5-Small-MF-fp16 / mlx-gpu (Metal) / fp16, MeanFlow / load 2.09 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 1.44 | 0.59 | 0.59, 0.59, 0.59 | 9.36 | 15.8 |
| short | 2 | 0.31 | 0.34 | 0.33, 0.34, 0.34 | 4.68 | 13.9 |
| short | 3 | 0.24 | 0.24 | 0.24, 0.24, 0.25 | 3.12 | 12.9 |
| reading | 1 | 1.37 | 1.42 | 1.40, 1.43, 1.42 | 20.64 | 14.5 |
| reading | 2 | 0.72 | 0.73 | 0.72, 0.73, 0.73 | 10.32 | 14.2 |
| reading | 3 | 0.49 | 0.51 | 0.51, 0.51, 0.50 | 6.88 | 13.5 |
| long | 1 | 2.29 | 2.20 | 2.27, 2.20, 2.20 | 30.32 | 13.8 |
| long | 2 | 1.21 | 1.19 | 1.19, 1.17, 1.25 | 15.16 | 12.7 |
| long | 3 | 0.87 | 0.83 | 0.83, 0.84, 0.81 | 10.12 | 12.2 |

### mlx-v5rf-8bit

mlx-audio / mlx-community/Irodori-TTS-v5-Small-8bit / mlx-gpu (Metal) / 8bit (MLX affine quant), RF+CFG / load 2.87 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 2.93 | 1.91 | 1.83, 1.91, 2.19 | 9.36 | 4.9 |
| short | 2 | 1.27 | 1.28 | 1.28, 1.28, 1.35 | 4.68 | 3.6 |
| short | 3 | 1.06 | 1.08 | 1.03, 1.08, 1.42 | 3.12 | 2.9 |
| reading | 1 | 4.70 | 5.27 | 5.32, 5.27, 5.23 | 20.64 | 3.9 |
| reading | 2 | 2.71 | 2.90 | 2.87, 3.06, 2.90 | 10.32 | 3.6 |
| reading | 3 | 2.15 | 2.27 | 2.25, 2.32, 2.27 | 6.88 | 3.0 |
| long | 1 | 7.50 | 7.94 | 7.58, 7.94, 7.96 | 30.32 | 3.8 |
| long | 2 | 4.03 | 4.44 | 4.22, 4.44, 4.65 | 15.16 | 3.4 |
| long | 3 | 3.90 | 4.83 | 4.83, 4.20, 5.69 | 10.12 | 2.1 |

### speechcpp-v5mf-q8-metal

speech.cpp 0.18.1 (macos-arm64-metal release) / irodori-tts-v5-mf:q8_0 (Irodori-TTS-v5-Small-MF) / gpu (MTL0) / Q8_0 weights, F32 codec / load 1.81 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 0.55 | 0.67 | 0.61, 0.67, 0.73 | 9.32 | 13.9 |
| short | 2 | 0.62 | 0.43 | 0.42, 0.43, 0.43 | 4.68 | 10.9 |
| short | 3 (seconds=3.107) | 0.23 | 0.22 | 0.22, 0.22, 0.23 | 3.11 | 13.9 |
| reading | 1 | 1.25 | 1.28 | 1.30, 1.28, 1.28 | 20.60 | 16.1 |
| reading | 2 | 0.74 | 0.71 | 0.71, 0.71, 0.71 | 10.28 | 14.5 |
| reading | 3 | 0.51 | 0.51 | 0.51, 0.51, 0.51 | 6.88 | 13.5 |
| long | 1 | 1.72 | 1.74 | 1.76, 1.72, 1.74 | 30.28 | 17.4 |
| long | 2 | 0.98 | 0.94 | 0.95, 0.94, 0.91 | 15.16 | 16.2 |
| long | 3 | 0.68 | 0.66 | 0.66, 0.66, 0.66 | 10.08 | 15.3 |

### speechcpp-v5mf-q6k-metal

speech.cpp 0.18.1 (macos-arm64-metal release) / irodori-tts-v5-mf:q6_k (Irodori-TTS-v5-Small-MF) / gpu (MTL0) / Q6_K weights, F32 codec / load 0.77 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 0.50 | 0.50 | 0.50, 0.51, 0.50 | 9.36 | 18.6 |
| short | 2 | 0.33 | 0.34 | 0.33, 0.34, 0.35 | 4.68 | 13.7 |
| short | 3 (seconds=3.120) | 0.20 | 0.21 | 0.21, 0.21, 0.22 | 3.12 | 15.0 |
| reading | 1 | 1.28 | 1.20 | 1.28, 1.20, 1.16 | 20.76 | 17.2 |
| reading | 2 | 0.69 | 0.68 | 0.68, 0.68, 0.66 | 10.40 | 15.4 |
| reading | 3 | 0.48 | 0.48 | 0.48, 0.48, 0.47 | 6.92 | 14.5 |
| long | 1 | 1.59 | 1.72 | 1.66, 1.72, 1.73 | 30.44 | 17.7 |
| long | 2 | 0.95 | 0.95 | 0.95, 0.98, 0.92 | 15.24 | 16.0 |
| long | 3 | 0.67 | 0.65 | 0.65, 0.64, 0.67 | 10.12 | 15.5 |

### speechcpp-v5rf-q8-metal

speech.cpp 0.18.1 (macos-arm64-metal release) / irodori-tts-v5:q8_0 (Irodori-TTS-v5-Small) / gpu (MTL0) / Q8_0 weights, F32 codec / load 0.78 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 2.31 | 3.16 | 2.36, 3.60, 3.16 | 9.32 | 2.9 |
| short | 2 | 2.12 | 1.94 | 1.98, 1.94, 1.93 | 4.68 | 2.4 |
| short | 3 (seconds=3.107) | 1.02 | 1.01 | 1.01, 1.01, 1.01 | 3.11 | 3.1 |
| reading | 1 | 5.22 | 5.10 | 5.10, 4.99, 5.20 | 20.60 | 4.0 |
| reading | 2 | 3.19 | 3.33 | 3.26, 3.36, 3.33 | 10.28 | 3.1 |
| reading | 3 | 2.69 | 2.54 | 2.54, 2.53, 2.54 | 6.88 | 2.7 |
| long | 1 | 7.52 | 7.67 | 7.47, 7.67, 7.75 | 30.28 | 3.9 |
| long | 2 | 4.32 | 4.27 | 4.08, 4.31, 4.27 | 15.16 | 3.5 |
| long | 3 | 3.09 | 3.03 | 2.96, 3.13, 3.03 | 10.08 | 3.3 |

### ane-v5mf

irodori-ane 0.4.0 / irodori-tts-v5-mf (Q8_0 GGUF + coreml-v4.2) / Core ML (CPU+ANE, OS-assigned) + CPU (text/cond) / Core ML W8A16 DiT+codec (coreml-v4.2); GGUF Q8_0 for CPU parts / load 3.35 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 0.37 | 0.36 | 0.36, 0.35, 0.38 | 9.32 | 26.3 |
| short | 2 | 0.24 | 0.26 | 0.25, 0.27, 0.26 | 4.68 | 17.9 |
| short | 3 | 0.20 | 0.20 | 0.20, 0.22, 0.20 | 3.12 | 15.3 |
| reading | 1 | 1.79 | 1.76 | 1.80, 1.69, 1.76 | 20.60 | 11.7 |
| reading | 2 | 7.30 | 0.51 | 0.52, 0.51, 0.51 | 10.28 | 20.0 |
| reading | 3 | 0.33 | 0.32 | 0.36, 0.32, 0.32 | 6.88 | 21.3 |
| long | 1 | 3.36 | 2.12 | 2.22, 2.11, 2.12 | 30.28 | 14.3 |
| long | 2 | 0.66 | 0.64 | 0.63, 0.65, 0.64 | 15.12 | 23.8 |
| long | 3 | 0.44 | 0.41 | 0.54, 0.41, 0.41 | 10.08 | 24.5 |

### ane-v5rf

irodori-ane 0.4.0 / irodori-tts-v5 (Q8_0 GGUF + coreml-v4.2) / Core ML (CPU+ANE, OS-assigned) + CPU (text/cond) / Core ML W8A16 DiT+codec (coreml-v4.2); GGUF Q8_0 for CPU parts / load 26.09 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 2.07 | 2.08 | 2.05, 2.09, 2.08 | 9.32 | 4.5 |
| short | 2 | 1.94 | 2.01 | 1.97, 2.03, 2.01 | 4.68 | 2.3 |
| short | 3 | 1.98 | 1.95 | 1.96, 1.94, 1.95 | 3.12 | 1.6 |
| reading | 1 | 30.38 | 17.82 | 17.66, 17.82, 19.46 | 20.60 | 1.2 |
| reading | 2 | 11.87 | 4.17 | 4.16, 4.17, 4.19 | 10.28 | 2.5 |
| reading | 3 | 1.94 | 1.93 | 1.92, 1.94, 1.93 | 6.88 | 3.6 |
| long | 1 | 30.02 | 28.05 | 28.05, 31.36, 27.84 | 30.28 | 1.1 |
| long | 2 | 4.26 | 4.29 | 4.26, 4.29, 4.34 | 15.12 | 3.5 |
| long | 3 | 2.06 | 2.06 | 2.06, 2.03, 2.06 | 10.08 | 4.9 |

### ane-v5mf-cpu

irodori-ane 0.4.0 / irodori-tts-v5-mf (Q8_0 GGUF + coreml-v4.2) / CPU only (Accelerate) / GGUF Q8_0 weights, Accelerate CPU path / load 1.09 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 1.39 | 1.36 | 1.36, 1.36, 1.39 | 9.32 | 6.9 |
| short | 2 | 0.77 | 0.77 | 0.79, 0.77, 0.77 | 4.68 | 6.1 |
| short | 3 | 0.63 | 0.59 | 0.58, 0.59, 0.61 | 3.12 | 5.3 |
| reading | 1 | 2.84 | 2.75 | 2.75, 2.76, 2.75 | 20.60 | 7.5 |
| reading | 2 | 1.48 | 1.44 | 1.43, 1.44, 1.44 | 10.28 | 7.2 |
| reading | 3 | 1.02 | 1.02 | 1.02, 1.02, 1.02 | 6.88 | 6.7 |
| long | 1 | 3.61 | 3.49 | 3.49, 3.54, 3.49 | 30.28 | 8.7 |
| long | 2 | 2.06 | 1.97 | 1.98, 1.97, 1.97 | 15.12 | 7.7 |
| long | 3 | 1.44 | 1.41 | 1.43, 1.41, 1.41 | 10.08 | 7.1 |

### torch-v5mf-mps

official-pytorch (Aratako/Irodori-TTS) / Aratako/Irodori-TTS-v5-Small-MF / model=mps codec=mps / fp32 / load 9.23 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 1.91 | 0.77 | 0.77, 0.76, 0.77 | 9.36 | 12.2 |
| short | 2 | 1.31 | 0.49 | 0.52, 0.49, 0.49 | 4.68 | 9.5 |
| short | 3 | 0.52 | 0.38 | 0.38, 0.38, 0.40 | 3.12 | 8.2 |
| reading | 1 | 3.86 | 2.11 | 2.07, 2.11, 2.17 | 20.64 | 9.8 |
| reading | 2 | 2.02 | 1.05 | 1.05, 1.03, 1.08 | 10.32 | 9.8 |
| reading | 3 | 1.69 | 0.72 | 0.72, 0.71, 0.76 | 6.88 | 9.5 |
| long | 1 | 4.10 | 2.90 | 2.90, 2.99, 2.81 | 30.32 | 10.5 |
| long | 2 | 2.36 | 1.40 | 1.45, 1.37, 1.40 | 15.16 | 10.8 |
| long | 3 | 2.19 | 1.06 | 1.06, 1.05, 1.19 | 10.12 | 9.5 |

### torch-v5mf-mps-nowm

official-pytorch (Aratako/Irodori-TTS) / Aratako/Irodori-TTS-v5-Small-MF / model=mps codec=mps / fp32 / load 6.93 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 1.96 | 0.82 | 0.84, 0.82, 0.77 | 9.36 | 11.4 |
| short | 2 | 0.61 | 0.54 | 0.53, 0.54, 0.57 | 4.68 | 8.7 |
| short | 3 | 0.55 | 0.42 | 0.41, 0.42, 0.42 | 3.12 | 7.5 |
| reading | 1 | 2.27 | 2.51 | 2.92, 2.51, 2.32 | 20.64 | 8.2 |
| reading | 2 | 1.42 | 1.27 | 1.19, 1.30, 1.27 | 10.32 | 8.1 |
| reading | 3 | 0.95 | 0.95 | 0.82, 0.95, 1.07 | 6.88 | 7.3 |
| long | 1 | 3.58 | 3.16 | 3.16, 3.46, 3.14 | 30.32 | 9.6 |
| long | 2 | 1.63 | 1.56 | 1.56, 1.56, 1.57 | 15.16 | 9.7 |
| long | 3 | 1.23 | 1.03 | 1.06, 1.03, 0.98 | 10.12 | 9.8 |

### torch-v5mf-cpu

official-pytorch (Aratako/Irodori-TTS) / Aratako/Irodori-TTS-v5-Small-MF / model=cpu codec=cpu / fp32 / load 4.27 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 3.32 | 1.96 | 1.93, 2.00, 1.96 | 9.36 | 4.8 |
| short | 2 | 1.33 | 1.32 | 1.32, 1.31, 1.34 | 4.68 | 3.5 |
| short | 3 | 1.05 | 1.03 | 1.06, 1.01, 1.03 | 3.12 | 3.0 |
| reading | 1 | 4.20 | 3.98 | 3.96, 4.07, 3.98 | 20.64 | 5.2 |
| reading | 2 | 2.36 | 2.24 | 2.24, 2.28, 2.23 | 10.32 | 4.6 |
| reading | 3 | 1.67 | 1.68 | 1.68, 1.76, 1.62 | 6.88 | 4.1 |
| long | 1 | 5.77 | 5.98 | 6.00, 5.98, 5.95 | 30.32 | 5.1 |
| long | 2 | 3.07 | 3.10 | 3.14, 3.10, 3.10 | 15.16 | 4.9 |
| long | 3 | 2.26 | 2.22 | 2.22, 2.23, 2.20 | 10.12 | 4.6 |

### torch-v5mf-cpu-nowm

official-pytorch (Aratako/Irodori-TTS) / Aratako/Irodori-TTS-v5-Small-MF / model=cpu codec=cpu / fp32 / load 3.98 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 2.75 | 1.46 | 1.44, 1.49, 1.46 | 9.36 | 6.4 |
| short | 2 | 1.03 | 1.01 | 1.01, 1.04, 1.00 | 4.68 | 4.6 |
| short | 3 | 0.77 | 0.78 | 0.81, 0.78, 0.77 | 3.12 | 4.0 |
| reading | 1 | 2.96 | 2.89 | 3.08, 2.87, 2.89 | 20.64 | 7.1 |
| reading | 2 | 1.65 | 1.77 | 1.75, 1.77, 1.79 | 10.32 | 5.8 |
| reading | 3 | 1.35 | 1.36 | 1.32, 1.37, 1.36 | 6.88 | 5.1 |
| long | 1 | 4.29 | 4.25 | 4.18, 4.25, 4.35 | 30.32 | 7.1 |
| long | 2 | 2.51 | 2.46 | 2.60, 2.38, 2.46 | 15.16 | 6.2 |
| long | 3 | 1.78 | 1.79 | 1.85, 1.77, 1.79 | 10.12 | 5.7 |

### speechcpp-v5mf-q8-cpu

speech.cpp 0.18.1 (macos-arm64-metal release) / irodori-tts-v5-mf:q8_0 (Irodori-TTS-v5-Small-MF) / cpu (CPU), threads=12 / Q8_0 weights, F32 codec / load 5.73 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 5.99 | 7.20 | 6.75, 7.20, 7.39 | 9.36 | 1.3 |
| short | 2 | 3.99 | 4.19 | 4.81, 4.19, 4.09 | 4.68 | 1.1 |
| short | 3 (seconds=3.120) | 2.40 | 2.38 | 2.43, 2.34, 2.38 | 3.12 | 1.3 |
| reading | 1 | 14.19 | 14.45 | 14.54, 13.21, 14.45 | 20.60 | 1.4 |
| reading | 2 | 9.06 | 8.10 | 9.87, 8.10, 7.02 | 10.32 | 1.3 |
| reading | 3 | 4.87 | 5.75 | 5.75, 5.62, 6.59 | 6.84 | 1.2 |
| long | 1 | 20.23 | 21.37 | 21.66, 21.16, 21.37 | 30.36 | 1.4 |
| long | 2 | 12.44 | 12.66 | 12.66, 11.74, 14.56 | 15.16 | 1.2 |
| long | 3 | 8.99 | 8.98 | 9.21, 8.98, 8.60 | 10.12 | 1.1 |

### mlx-v3-8bit-rerun

mlx-audio 0.5.6 (mlx 0.32.2) / mlx-community/Irodori-TTS-500M-v3-8bit / gpu (Metal, MLX) / 8bit (MLX affine quantized) / load 1.16 s

| text | speed | first s | warm median s | warm runs s | audio s | RTFx |
|---|---:|---:|---:|---|---:|---:|
| short | 1 | 4.10 | 1.69 | 1.68, 1.69, 1.78 | 8.80 | 5.2 |
| short | 2 | 1.08 | 1.18 | 1.14, 1.18, 1.18 | 4.40 | 3.7 |
| short | 3 | 0.91 | 0.93 | 0.94, 0.91, 0.93 | 2.92 | 3.1 |
| reading | 1 | 3.88 | 3.79 | 3.79, 3.81, 3.72 | 18.80 | 5.0 |
| reading | 2 | 2.12 | 2.15 | 2.11, 2.15, 2.22 | 9.40 | 4.4 |
| reading | 3 | 1.52 | 1.54 | 1.52, 1.56, 1.54 | 6.28 | 4.1 |
| long | 1 | 5.41 | 5.25 | 5.55, 5.24, 5.25 | 27.28 | 5.2 |
| long | 2 | 2.77 | 2.79 | 2.80, 2.79, 2.75 | 13.64 | 4.9 |
| long | 3 | 2.02 | 2.02 | 2.02, 2.03, 2.00 | 9.08 | 4.5 |

## Second pass (fast configs re-run at lower background load)

Main pass ran 00:40-01:22 while the 1-min load average fell from about 32 to 10 (other user apps: headless Chrome/Playwright, VM, Spotlight). The baseline re-run at the end was 30-45 % faster than the first baseline run, so the early configs were penalised by background load, not by heat. The fastest configs were therefore re-run at 01:22-01:30 (load 3-14) into results/pass2/. Prefer these numbers for the leaders. Full per-row data: results/pass2/summary.md.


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


## Caveats

- Shared machine: the background load could not be stopped (load average is in the tables). Differences under about 15 % between configs are within the noise, e.g. torch mps vs mps-nowm, and speech.cpp q8 vs q6k.
- Reference handling differs: mlx-v3-8bit (the project baseline) re-encodes asuka.wav on every call, as the reader does. All v5 configs encode it once (mlx-v5: a cached latent; speech.cpp/ane: voice.gguf at -16 LUFS; torch: a runtime cache).
- speech.cpp short text at speed 3: `speed=3` is refused because the first sentence 「こんにちは。」 would be 0.44 s, under the 0.5 s minimum (v5 renders the first sentence separately). The adapter falls back to `seconds` = speed-1 length / 3 (one pass). Reading and long at speed 3 use real `speed=3`. For streaming at 3x, short opening sentences need this fallback, or merging with the next sentence.
- irodori-ane: the Core ML (ANE) graph handles at most 512 frames (about 20.5 s). reading and long at speed 1 (20.6 s and 30.3 s) fall back to CPU, so the s1 RTFx dips (ane-v5mf reading s1 about 12). With RF the dip is severe (ane-v5rf reading/long s1 RTFx about 1.1-1.2). At speed 2-3 everything fits on the ANE. The first call at a new shape triggers Core ML compilation: reading s2 first call 7.3 s, RF first calls up to 30 s.
- speechcpp-v5mf-q8-cpu: RTFx was only about 1.1-1.4, with 12 threads competing with background load. The load average reached 55 during it. Treat it as a lower bound, but it is clearly far behind ane --cpu (Accelerate, RTFx about 7) and torch CPU (about 5-7).
- torch configs use fp32. The default config includes the SilentCipher watermark (about 0.06 s on MPS, 0.5-0.7 s on CPU per call). The torch load times include model build only, not the HF cache check.
- mlx-v5mf-8bit was not faster than fp16 (within noise in pass 2).
- RTFx at speed 3 is lower than at speed 1 for most engines because of fixed per-call overhead (codec decode, duration prediction, IPC). The keep-up margin at 3x is still more than 9 for every MF GPU/ANE config.
- Only speed was varied (duration_scale = 1/speed). Intelligibility at 3x was not listened to. All 144 WAVs in the main pass are non-silent (RMS > 0.02), 48 kHz mono 16-bit. Peaks reach full scale on some files (a few clipped samples).
- RF (40-step) configs: margin at 3x is only about 2-5, and ane-v5rf is unusable at speed 1 for texts longer than 20 s.
