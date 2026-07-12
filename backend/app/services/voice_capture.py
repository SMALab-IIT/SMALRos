"""Local microphone capture for voice commands (backend-PC hardware, not the tablet)."""

from __future__ import annotations

import logging
import threading
from math import gcd
from typing import Optional

import numpy as np
import sounddevice as sd
from scipy.signal import resample_poly

logger = logging.getLogger(__name__)

_TARGET_SAMPLE_RATE = 16000
_CHANNELS = 1
_DTYPE = "int16"


def _resample_pcm16(audio: np.ndarray, orig_sr: int, target_sr: int) -> np.ndarray:
    """Resample an int16 PCM array from orig_sr to target_sr."""
    if orig_sr == target_sr:
        return audio
    divisor = gcd(orig_sr, target_sr)
    up, down = target_sr // divisor, orig_sr // divisor
    resampled = resample_poly(audio.astype(np.float32), up, down)
    return np.clip(resampled, -32768, 32767).astype(np.int16)


def _resolve_device(name_substring: Optional[str], kind: str) -> Optional[int]:
    """Find a sounddevice device index whose name contains `name_substring`
    (case-insensitive) with at least one channel of the given `kind`
    ("input" or "output"). Returns None (sounddevice's "use system default")
    with a logged warning if no match is found or no substring is given.
    """
    if not name_substring:
        return None

    channel_key = "max_input_channels" if kind == "input" else "max_output_channels"
    needle = name_substring.lower()
    for index, device in enumerate(sd.query_devices()):
        if device[channel_key] > 0 and needle in device["name"].lower():
            return index

    logger.warning(
        f"No {kind} device matching '{name_substring}' found; falling back to system default."
    )
    return None


def resolve_input_device(name_substring: Optional[str]) -> Optional[int]:
    return _resolve_device(name_substring, "input")


def resolve_output_device(name_substring: Optional[str]) -> Optional[int]:
    return _resolve_device(name_substring, "output")


class VoiceCapture:
    """One-shot start/stop PCM16 mono capture session, resampled to 16kHz.

    Instantiate fresh per /ws/voice connection -- not a shared singleton.
    The sounddevice callback runs on PortAudio's own thread, so frames are
    only ever appended under `_lock`; stop() takes the same lock to snapshot
    and clear the buffer, so there's no torn read.
    """

    def __init__(self, device: Optional[int], max_duration_sec: float):
        self._device = device
        self._max_duration_sec = max_duration_sec
        self._lock = threading.Lock()
        self._frames: list[np.ndarray] = []
        self._stream: Optional[sd.InputStream] = None
        self._safety_timer: Optional[threading.Timer] = None
        # Most USB audio hardware (including the EMEET speakerphone) only
        # supports its own native rate (typically 48000Hz) and rejects
        # 16000Hz outright ("Invalid sample rate") -- record at the device's
        # own default rate and resample down to 16000 in stop().
        device_info = sd.query_devices(device, "input")
        self._capture_sample_rate = int(device_info["default_samplerate"])

    def _callback(self, indata, frames, time_info, status) -> None:
        if status:
            logger.debug(f"Voice capture stream status: {status}")
        with self._lock:
            self._frames.append(indata.copy())

    def start(self) -> None:
        if self._stream is not None:
            return
        self._stream = sd.InputStream(
            samplerate=self._capture_sample_rate,
            channels=_CHANNELS,
            dtype=_DTYPE,
            device=self._device,
            callback=self._callback,
        )
        self._stream.start()
        self._safety_timer = threading.Timer(self._max_duration_sec, self._force_stop)
        self._safety_timer.daemon = True
        self._safety_timer.start()
        logger.info(f"Voice capture started (device={self._device})")

    def _force_stop(self) -> None:
        logger.warning(
            f"Voice capture exceeded {self._max_duration_sec}s without STOP; force-stopping."
        )
        self._close_stream()

    def _close_stream(self) -> None:
        if self._stream is not None:
            self._stream.stop()
            self._stream.close()
            self._stream = None

    def stop(self) -> bytes:
        if self._safety_timer is not None:
            self._safety_timer.cancel()
            self._safety_timer = None
        self._close_stream()
        with self._lock:
            frames = self._frames
            self._frames = []
        if not frames:
            return b""
        audio = np.concatenate(frames).flatten()
        audio = _resample_pcm16(audio, self._capture_sample_rate, _TARGET_SAMPLE_RATE)
        return audio.tobytes()
