"""Local speech-to-text for voice commands, backed by faster-whisper."""

from __future__ import annotations

import logging
import threading
from typing import Optional

import numpy as np

from app.config import Settings

logger = logging.getLogger(__name__)
settings = Settings()

_model = None
_model_lock = threading.Lock()


def get_model():
    """Lazily load and cache the faster-whisper model (module-level singleton)."""
    global _model
    if _model is None:
        with _model_lock:
            if _model is None:
                from faster_whisper import WhisperModel

                logger.info(
                    f"Loading faster-whisper model '{settings.voice_model_size}' "
                    f"on device '{settings.voice_model_device}'..."
                )
                _model = WhisperModel(
                    settings.voice_model_size,
                    device=settings.voice_model_device,
                )
    return _model


def transcribe_pcm16(audio_bytes: bytes, sample_rate: int = 16000) -> str:
    """Transcribe raw PCM16 mono audio bytes into text."""
    if not audio_bytes:
        raise ValueError("No audio data to transcribe")

    audio_array = np.frombuffer(audio_bytes, dtype=np.int16).astype(np.float32) / 32768.0

    model = get_model()
    segments, _info = model.transcribe(audio_array, language="en", beam_size=1)
    return "".join(segment.text for segment in segments).strip()
