"""Verify local reference selection, speed semantics, and usable WAV output."""
import io
import importlib.util
import shutil
import subprocess
import tempfile
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch
import wave

import numpy as np
if importlib.util.find_spec("mlx_audio") is None:
    raise unittest.SkipTest("Irodori requires the Apple Silicon MLX dependencies")
import mlx.core as mx
from fastapi.testclient import TestClient
import irodori_backend as backend
import kokoro_server


def fake_model(*results):
    model = Mock()
    model.config.ref_max_seconds = 120.0
    model._v5_options.return_value = {"ref_normalize_db": -16.0, "ref_ensure_max": True}
    model._v5_encode_reference.return_value = (mx.zeros((1, 4, 8)), mx.ones((1, 4), dtype=mx.bool_))
    model.generate.side_effect = lambda **_: list(results or [
        SimpleNamespace(audio=np.zeros(240), sample_rate=48000),
        SimpleNamespace(audio=np.ones(120) * 0.1, sample_rate=48000),
    ])
    return model


def frames(wav):
    with wave.open(io.BytesIO(wav)) as audio:
        return audio.getnframes(), audio.getframerate()


class IrodoriMLXTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.reference = Path(directory.name) / "asuka.wav"
        self.reference.write_bytes(b"reference")
        self.default_reference = Path(directory.name) / "irodori-default.wav"
        voices = {"default": self.default_reference, "asuka": self.reference}
        for name, value in (("VOICES", voices), ("_references", {})):
            patcher = patch.object(backend, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def synthesize(self, model, speed, text='「日本語です。」次の文です。」', stretched=None,
                   voice='asuka'):
        def run(command, **kwargs):
            audio = np.frombuffer(kwargs["input"], dtype="<f4")
            out = audio[:stretched] if stretched is not None else audio
            return subprocess.CompletedProcess(command, 0, out.astype("<f4").tobytes(), b"")
        with patch.object(backend, 'ensure_model', return_value=model), \
             patch.object(backend, '_ffmpeg', return_value='ffmpeg'), \
             patch.object(backend.subprocess, 'run', side_effect=run) as ffmpeg:
            return backend.synthesize(text, voice, speed), ffmpeg

    def test_1x_uses_cached_reference_latent_and_all_chunks_without_ffmpeg(self):
        model = fake_model()
        wav, ffmpeg = self.synthesize(model, 1.0)
        kwargs = model.generate.call_args.kwargs
        self.assertEqual(kwargs['text'], '「日本語です。」次の文です。」')
        self.assertEqual(kwargs['duration_scale'], 1.0)
        self.assertEqual(kwargs['seed'], backend.SEED)
        self.assertIs(kwargs['ref_latent'], model._v5_encode_reference.return_value[0])
        self.assertNotIn('ref_audio', kwargs)
        self.assertNotIn('num_steps', kwargs)
        self.assertEqual(model._v5_encode_reference.call_args.args[0], [str(self.reference)])
        self.assertEqual(frames(wav), (360, 48000))
        ffmpeg.assert_not_called()

    def test_speed_is_post_stretch_with_chained_atempo(self):
        for speed, chain in [(3.0, 'atempo=2,atempo=1.5'), (0.5, 'atempo=0.5'),
                             (1.5, 'atempo=1.5'), (2.5, 'atempo=2,atempo=1.25')]:
            with self.subTest(speed=speed):
                model = fake_model()
                wav, ffmpeg = self.synthesize(model, speed, stretched=120)
                self.assertEqual(model.generate.call_args.kwargs['duration_scale'], 1.0)
                command = ffmpeg.call_args.args[0]
                self.assertEqual(command[command.index('-filter:a') + 1], chain)
                self.assertEqual(frames(wav), (120, 48000))

    def test_reference_is_encoded_once_until_the_file_changes(self):
        model = fake_model()
        self.synthesize(model, 1.0)
        self.synthesize(model, 2.0)
        self.assertEqual(model._v5_encode_reference.call_count, 1)
        self.reference.write_bytes(b"another reference")
        self.synthesize(model, 1.0)
        self.assertEqual(model._v5_encode_reference.call_count, 2)

    def test_long_text_is_split_into_bounded_chunks_without_loss(self):
        text = "".join(f"これは{i}番目のとても長い文章のテストです。" for i in range(20)) + "あ" * 300
        chunks = backend._text_chunks(text)
        self.assertGreater(len(chunks), 3)
        self.assertTrue(all(len(chunk) <= backend.CHUNK_CHARS for chunk in chunks))
        self.assertEqual("".join(chunks), text)
        model = fake_model(SimpleNamespace(audio=np.ones(100), sample_rate=48000))
        wav, _ = self.synthesize(model, 1.0, text=text)
        pause = int(backend.CHUNK_PAUSE_SECONDS * 48000)
        self.assertEqual(frames(wav)[0], 100 * len(chunks) + pause * (len(chunks) - 1))

    def test_long_sentence_is_split_at_a_comma_or_space_not_mid_word(self):
        sentence = "い" * 100 + "、" + "ろ" * 50 + "。"
        self.assertEqual(backend._text_chunks(sentence), ["い" * 100 + "、", "ろ" * 50 + "。"])
        english = "word " * 30
        self.assertTrue(all(chunk.endswith("word") for chunk in backend._text_chunks(english)))
        self.assertEqual(backend._text_chunks("あ" * 130), ["あ" * 120, "あ" * 10])

    def test_text_that_normalizes_to_nothing_is_skipped(self):
        model = fake_model()
        model.sample_rate = 48000
        wav, _ = self.synthesize(model, 1.0, text="「」本文です。")
        self.assertEqual(model.generate.call_args.kwargs['text'], "「」本文です。")
        model.generate.reset_mock()
        wav, _ = self.synthesize(model, 1.0, text="「」")
        model.generate.assert_not_called()
        self.assertEqual(frames(wav), (4800, 48000))

    def test_missing_private_reference_helpers_fall_back_to_ref_audio(self):
        model = fake_model()
        del model._v5_encode_reference
        self.synthesize(model, 1.0)
        kwargs = model.generate.call_args.kwargs
        self.assertEqual(kwargs['ref_audio'], str(self.reference))
        self.assertNotIn('ref_latent', kwargs)

    def test_installed_mlx_audio_still_has_the_private_reference_helpers(self):
        from mlx_audio.tts.models.irodori_tts import Model
        self.assertTrue(callable(Model._v5_options))
        self.assertTrue(callable(Model._v5_encode_reference))

    def test_speed_bounds_fail_before_loading_model(self):
        model = fake_model()
        self.synthesize(model, 3.0)
        for speed in (3.01, 0.49, float('nan')):
            with self.subTest(speed=speed), patch.object(backend, 'ensure_model') as load:
                with self.assertRaisesRegex(ValueError, 'between 0.5 and 3.0'):
                    backend.synthesize('日本語です。', 'asuka', speed)
                load.assert_not_called()

    def test_missing_ffmpeg_fails_before_loading_model(self):
        with patch.object(backend.os, 'access', return_value=False), \
             patch.object(backend.shutil, 'which', return_value=None), \
             patch.object(backend, 'ensure_model') as load:
            with self.assertRaisesRegex(RuntimeError, 'ffmpeg'):
                backend.synthesize('日本語です。', 'asuka', 2.0)
            load.assert_not_called()

    def test_missing_reference_fails_before_loading_model(self):
        self.reference.unlink()
        with patch.object(backend, 'ensure_model') as load:
            with self.assertRaises(FileNotFoundError):
                backend.synthesize('日本語です。', 'asuka', 1)
            load.assert_not_called()

    def test_empty_generation_cannot_be_played(self):
        model = fake_model()
        model.generate.side_effect = lambda **_: []
        with self.assertRaisesRegex(RuntimeError, 'no audio'):
            self.synthesize(model, 1)

    def test_unknown_voice_does_not_load_model(self):
        with patch.object(backend, 'ensure_model') as load:
            with self.assertRaisesRegex(ValueError, 'default, asuka'):
                backend.synthesize('日本語です。', 'unknown', 1)
            load.assert_not_called()

    def test_default_voice_is_generated_once_without_reference_then_cloned(self):
        model = fake_model()
        model.sample_rate = 48000
        seed_audio = np.sin(np.arange(48000 * 2) / 10).astype(np.float32) * 0.3
        sentence = model.generate.side_effect

        def generate(**kwargs):
            if kwargs['text'] == backend.DEFAULT_VOICE_TEXT:
                return [SimpleNamespace(audio=seed_audio, sample_rate=48000)]
            return sentence(**kwargs)
        model.generate.side_effect = generate
        self.synthesize(model, 1.0, text='Hello there.', voice='default')
        first, second = model.generate.call_args_list
        self.assertEqual(first.kwargs['text'], backend.DEFAULT_VOICE_TEXT)
        self.assertFalse({'ref_audio', 'ref_latent', 'ref_mask'} & set(first.kwargs))
        self.assertEqual(first.kwargs['seed'], backend.SEED)
        self.assertEqual(second.kwargs['text'], 'Hello there.')
        self.assertIn('ref_latent', second.kwargs)
        self.assertEqual(model._v5_encode_reference.call_args.args[0],
                         [str(self.default_reference)])
        with wave.open(str(self.default_reference)) as clip:
            self.assertEqual((clip.getnframes(), clip.getframerate()), (seed_audio.size, 48000))
        self.assertEqual(list(self.default_reference.parent.glob('.*partial')), [])
        model.generate.reset_mock()
        self.synthesize(model, 1.0, text='Again.', voice='default')
        self.assertEqual([c.kwargs['text'] for c in model.generate.call_args_list], ['Again.'])

    def test_default_voice_creation_failure_keeps_no_reference_file(self):
        model = fake_model()
        model.sample_rate = 48000
        with self.assertRaisesRegex(RuntimeError, 'default voice'):
            self.synthesize(model, 1.0, voice='default')
        self.assertFalse(self.default_reference.exists())

    @unittest.skipUnless(shutil.which('ffmpeg'), 'ffmpeg is not installed')
    def test_real_ffmpeg_keeps_pitch_and_shortens_by_speed(self):
        rate = 48000
        tone = np.sin(2 * np.pi * 440 * np.arange(rate * 3) / rate).astype(np.float32) * 0.5
        out = backend._change_tempo(tone, rate, 3.0, backend._ffmpeg())
        self.assertAlmostEqual(out.size / rate, 1.0, delta=0.05)
        spectrum = np.abs(np.fft.rfft(out))
        self.assertAlmostEqual(np.argmax(spectrum) * rate / out.size, 440, delta=5)
        # The tail is not clipped at slow speeds.
        self.assertEqual(backend._change_tempo(tone, rate, 0.5, backend._ffmpeg()).size, rate * 6)


class ServerSpeedLimitTests(unittest.TestCase):
    def post(self, model, speed):
        with patch.object(kokoro_server.irodori_backend, 'synthesize', return_value=b'RIFF') as irodori, \
             patch.object(kokoro_server, '_synthesize_wav', return_value=b'RIFF') as kokoro:
            response = TestClient(kokoro_server.app).post(
                '/v1/audio/speech', json=dict(model=model, input='日本語です。', speed=speed))
        return response, irodori, kokoro

    def test_irodori_accepts_up_to_3_and_kokoro_up_to_2(self):
        response, irodori, _ = self.post('irodori-tts', 3.0)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(irodori.call_args.args[2], 3.0)
        response, _, kokoro = self.post(kokoro_server.MODEL_ID, 2.0)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(kokoro.call_args.args[2], 2.0)

    def test_out_of_range_speed_is_rejected_per_model(self):
        for model, speed in [('irodori-tts', 3.01), (kokoro_server.MODEL_ID, 2.01),
                             (kokoro_server.MODEL_ID, 0.49), (kokoro_server.MODEL_ID, 3.5)]:
            with self.subTest(model=model, speed=speed):
                response, irodori, kokoro = self.post(model, speed)
                self.assertEqual(response.status_code, 422)
                if speed > 2:
                    self.assertIn('between 0.5 and', response.json()['detail'])
                irodori.assert_not_called()
                kokoro.assert_not_called()


if __name__ == '__main__':
    unittest.main()
