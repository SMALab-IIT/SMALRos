"""Local text-to-speech playback for voice command results (backend-PC speaker)."""

from __future__ import annotations

import logging
import threading
from typing import Optional

import sounddevice as sd

from app.config import Settings
from app.services.voice_capture import resolve_output_device

logger = logging.getLogger(__name__)
settings = Settings()

_tts = None
_tts_lock = threading.Lock()


def _get_tts():
    """Lazily load and cache the Coqui TTS model (module-level singleton)."""
    global _tts
    if _tts is None:
        with _tts_lock:
            if _tts is None:
                from TTS.api import TTS

                logger.info("Loading Coqui TTS model 'tts_models/en/ljspeech/tacotron2-DDC'...")
                _tts = TTS(
                    model_name="tts_models/en/ljspeech/tacotron2-DDC",
                    progress_bar=False,
                    gpu=False,
                )
    return _tts


def speak(text: str) -> None:
    """Synthesize `text` and play it through the resolved output device.

    Blocking (model inference + playback) -- callers should run this via
    asyncio.to_thread. Never raises: a TTS failure must not affect the
    websocket response, which has already been sent by the time this runs.
    """
    try:
        tts = _get_tts()
        audio = tts.tts(text)
        device = resolve_output_device(settings.voice_output_device_name)
        sd.play(audio, samplerate=tts.synthesizer.output_sample_rate, device=device)
        sd.wait()
    except Exception:
        logger.exception("TTS playback failed")


def result_to_speech_text(error: Optional[str], matched_command: Optional[str]) -> str:
    if error:
        return error
    if matched_command:
        return f"Command executed: {matched_command.replace('_', ' ')}"
    return "Done."
