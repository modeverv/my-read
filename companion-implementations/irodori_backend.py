"""Local Irodori-TTS v5 synthesis, called on the shared MLX worker.

Each voice clones a reference clip.  Without one, v5 picks a new speaker for
every sentence, so the "default" voice uses a clip Irodori generated itself
with no reference (no recording of a person is needed); it is created on first
use.  "asuka" uses the local recording assets/asuka.wav.

Irodori shortens its output for duration_scale < 1 by dropping the end of the
text, not by speaking faster.  So it always generates at the natural pace and
the reader's speed is applied afterwards as a pitch-preserving ffmpeg atempo.
"""
from __future__ import annotations

import io
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

import mlx.core as mx
import numpy as np
from mlx_audio.audio_io import write as audio_write
from mlx_audio.tts.models.irodori_tts.text import normalize_text_v5
from mlx_audio.tts.utils import load_model

ROOT = Path(__file__).resolve().parent
VOICES = {
    "default": ROOT / "assets/irodori-default.wav",  # generated, see _create_default_voice
    "asuka": ROOT / "assets/asuka.wav",  # local recording, not in Git
}
DEFAULT_VOICE = "default"
# Spoken once with no reference to create the default voice's reference clip.
DEFAULT_VOICE_TEXT = (
    "窓の外には青い空が広がっていて、遠くで鳥が鳴いている。"
    "図書館の静かな午後、私はゆっくりとページをめくった。"
)
MODEL_ID = "mlx-community/Irodori-TTS-v5-Small-MF-fp16"
SEED = 1234  # fixed so the same sentence always sounds the same
MIN_SPEED, MAX_SPEED = 0.5, 3.0
CHUNK_CHARS = 120  # well under v5's 60 s limit for one call
CHUNK_PAUSE_SECONDS = 0.15
# MLX otherwise keeps gigabytes of freed buffers; this is no slower on an M1 Pro.
MLX_CACHE_BYTES = 256 * 1024 * 1024
FFMPEG_TIMEOUT_SECONDS = 120
_SOFT_BREAK = re.compile(r"[、，,\s]")
_model = None
_references = {}  # reference path -> ((mtime_ns, size), latent, mask)


def ensure_model():
    """Load once on the same worker as Kokoro to serialize Metal inference."""
    global _model
    if _model is None:
        print(f"[irodori-mlx] loading model: {MODEL_ID}", flush=True)
        mx.set_cache_limit(MLX_CACHE_BYTES)
        _model = load_model(MODEL_ID)
    return _model


def _voice_reference(voice: str) -> Path:
    """Return VOICE's reference clip path, failing before the model loads."""
    reference = VOICES.get(voice)
    if reference is None:
        raise ValueError(f"Unknown Irodori voice {voice!r}; use one of: {', '.join(VOICES)}")
    if voice != DEFAULT_VOICE and not reference.is_file():
        raise FileNotFoundError(f"Reference audio is missing: assets/{reference.name}")
    return reference


def _create_default_voice(model, path: Path) -> None:
    """Speak DEFAULT_VOICE_TEXT with no reference and keep it as PATH."""
    print(f"[irodori-mlx] creating the default voice: {path.name}", flush=True)
    parts = []
    sample_rate = int(model.sample_rate)
    for result in model.generate(text=DEFAULT_VOICE_TEXT, seed=SEED, duration_scale=1.0):
        parts.append(np.asarray(result.audio, dtype=np.float32).reshape(-1))
        sample_rate = int(result.sample_rate)
    audio = np.concatenate(parts) if parts else np.zeros(0, dtype=np.float32)
    if audio.size < sample_rate:
        raise RuntimeError("Irodori could not create the default voice")
    path.parent.mkdir(parents=True, exist_ok=True)
    partial = path.with_name(f".{path.name}.partial")
    audio_write(str(partial), audio, sample_rate, format="wav")
    os.replace(partial, path)  # a crash never leaves a half-written reference


def _reference_kwargs(model, reference: Path) -> dict:
    """Return generate() kwargs for REFERENCE, cached when possible."""
    if not all(hasattr(model, name) for name in ("_v5_options", "_v5_encode_reference")):
        # A newer mlx-audio may rename these private helpers; stay usable, slower.
        return {"ref_audio": str(reference)}
    latent, mask = _reference_latent(model, reference)
    return {"ref_latent": latent, "ref_mask": mask}


def _reference_latent(model, reference: Path):
    """DACVAE-encode REFERENCE once; re-encode only if the file changes."""
    stat = reference.stat()
    key = (stat.st_mtime_ns, stat.st_size)
    cached = _references.get(reference)
    if cached is None or cached[0] != key:
        # mlx-audio has no public API for this; it is what generate(ref_audio=...)
        # would otherwise redo on every call.
        options = model._v5_options({})
        latent, mask = model._v5_encode_reference(
            [str(reference)], max_ref_seconds=model.config.ref_max_seconds,
            normalize_db=options["ref_normalize_db"],
            ensure_max=bool(options["ref_ensure_max"]),
        )
        mx.eval(latent, mask)
        cached = _references[reference] = (key, latent, mask)
    return cached[1], cached[2]


def _sentence_parts(sentence: str, limit: int):
    """Split an over-long SENTENCE at 、, commas or spaces, hard-cutting only
    when no such break lies in the second half of the window."""
    while len(sentence) > limit:
        breaks = [m.end() for m in _SOFT_BREAK.finditer(sentence, 0, limit)]
        cut = breaks[-1] if breaks and breaks[-1] >= limit // 2 else limit
        yield sentence[:cut]
        sentence = sentence[cut:]
    if sentence:
        yield sentence


def _text_chunks(text: str, limit: int = CHUNK_CHARS) -> list[str]:
    """Group sentences into chunks of at most LIMIT characters."""
    chunks, current = [], ""
    for sentence in re.split(r"(?<=[。！？!?])(?![。！？!?」』）)])", text):
        for part in _sentence_parts(sentence, limit):
            if current and len(current) + len(part) > limit:
                chunks.append(current)
                current = ""
            current += part
    chunks.append(current)
    return [chunk.strip() for chunk in chunks if chunk.strip()]


def _ffmpeg() -> str:
    """Prefer the ffmpeg linked into the venv by `make setup`, then PATH."""
    local = Path(sys.executable).with_name("ffmpeg")
    path = str(local) if os.access(local, os.X_OK) else shutil.which("ffmpeg")
    if not path:
        raise RuntimeError("ffmpeg is required for Irodori speed changes; run `make setup`")
    return path


def atempo_filter(speed: float) -> str:
    """Chain atempo stages so each factor stays within 0.5..2.0."""
    factors = []
    while speed > 2.0:
        factors.append(2.0)
        speed /= 2.0
    factors.append(speed)
    return ",".join(f"atempo={factor:.6g}" for factor in factors)


def _change_tempo(audio: np.ndarray, sample_rate: int, speed: float, ffmpeg: str) -> np.ndarray:
    """Time-stretch mono float32 AUDIO by SPEED without changing pitch."""
    raw = ["-f", "f32le", "-ac", "1", "-ar", str(sample_rate)]
    # atempo drops its last few ms; pad with silence, then cut back to length.
    padded = np.concatenate([audio, np.zeros(sample_rate // 10, dtype=np.float32)])
    result = subprocess.run(
        [ffmpeg, "-hide_banner", "-loglevel", "error", *raw, "-i", "pipe:0",
         "-filter:a", atempo_filter(speed), *raw, "pipe:1"],
        input=padded.astype("<f4").tobytes(), capture_output=True, check=False,
        timeout=FFMPEG_TIMEOUT_SECONDS,
    )
    if result.returncode != 0:
        raise RuntimeError(f"ffmpeg atempo failed: {result.stderr.decode(errors='replace').strip()}")
    return np.frombuffer(result.stdout, dtype="<f4")[:round(audio.size / speed)]


def synthesize(text: str, voice: str, speed: float) -> bytes:
    """Generate VOICE locally at 1x, then stretch to SPEED."""
    reference = _voice_reference(voice)
    if not MIN_SPEED <= speed <= MAX_SPEED:
        raise ValueError(f"Irodori speed must be between {MIN_SPEED} and {MAX_SPEED}")
    ffmpeg = _ffmpeg() if speed != 1 else None
    model = ensure_model()
    if not reference.is_file():
        _create_default_voice(model, reference)
    reference = _reference_kwargs(model, reference)
    # mlx-audio rejects text that normalizes to nothing (e.g. 「」), so skip it.
    chunks = [c for c in _text_chunks(text) if normalize_text_v5(c, preserve_tags=True).strip()]
    if not chunks:
        sample_rate = int(model.sample_rate)
        wav = io.BytesIO()
        audio_write(wav, np.zeros(sample_rate // 10, dtype=np.float32), sample_rate, format="wav")
        return wav.getvalue()
    segments = []  # one array per text chunk
    sample_rate = None
    for chunk in chunks:
        parts = []
        for result in model.generate(
            text=chunk, **reference, seed=SEED, duration_scale=1.0,
        ):
            audio = np.asarray(result.audio, dtype=np.float32).reshape(-1)
            if audio.size:
                parts.append(audio)
            if sample_rate is not None and sample_rate != int(result.sample_rate):
                raise RuntimeError("Irodori changed sample rate within a response")
            sample_rate = int(result.sample_rate)
        if parts:
            segments.append(np.concatenate(parts))
    if not segments or not sample_rate:
        raise RuntimeError("Irodori generated no audio")
    pause = np.zeros(int(CHUNK_PAUSE_SECONDS * sample_rate), dtype=np.float32)
    audio = np.concatenate([x for segment in segments for x in (pause, segment)][1:])
    if ffmpeg:
        audio = _change_tempo(audio, sample_rate, speed, ffmpeg)
    wav = io.BytesIO()
    audio_write(wav, audio, sample_rate, format="wav")
    return wav.getvalue()
