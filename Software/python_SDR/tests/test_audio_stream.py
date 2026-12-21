"""Audio callback and restart tests without accessing physical audio devices."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

import numpy as np
from PyQt6.QtCore import Qt

source = Path(__file__).resolve().parents[1] / 'audio_stream_worker.py'
spec = importlib.util.spec_from_file_location('audio_under_test', source)
audio = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audio)


class FakeOutputStream:
    def __init__(self, **kwargs):
        self.active = False
        self.closed = False

    def start(self):
        self.active = True

    def stop(self):
        self.active = False

    def close(self):
        self.closed = True


class AudioOutputTests(unittest.TestCase):
    def test_playback_restarts_after_readonly_network_chunk(self):
        worker = audio.AudioOutputWorker()
        errors = []
        worker.error_occurred.connect(errors.append, Qt.ConnectionType.DirectConnection)
        expected = np.linspace(-0.5, 0.5, audio.BLOCK_SIZE, dtype=audio.DTYPE)
        packet = expected.tobytes()
        self.assertFalse(np.frombuffer(packet, dtype=audio.DTYPE).flags.writeable)
        out = np.empty((audio.BLOCK_SIZE, audio.CHANNELS), dtype=audio.DTYPE)
        with patch.object(audio.sd, 'OutputStream', side_effect=FakeOutputStream) as factory:
            for _ in range(3):
                worker.start_playback()
                self.assertTrue(worker._running)
                worker.play_chunk(packet)
                worker._audio_callback(out, audio.BLOCK_SIZE, None, None)
                np.testing.assert_array_equal(out[:, 0], expected)
                worker.stop_playback()
            self.assertEqual(factory.call_count, 3)
        self.assertEqual(errors, [])

    def test_empty_queue_outputs_silence_and_stop_rejects_chunks(self):
        worker = audio.AudioOutputWorker()
        out = np.ones((audio.BLOCK_SIZE, audio.CHANNELS), dtype=audio.DTYPE)
        worker._audio_callback(out, audio.BLOCK_SIZE, None, None)
        np.testing.assert_array_equal(out, np.zeros_like(out))
        worker.play_chunk(out.tobytes())
        self.assertTrue(worker.audio_queue.empty())


if __name__ == '__main__':
    unittest.main()
