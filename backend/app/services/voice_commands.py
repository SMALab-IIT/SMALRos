"""Maps recognized speech transcripts to platform runtime commands."""

from __future__ import annotations

from typing import Optional

from app.models.runtime import RuntimeCommand

# Longer/more specific phrases must be checked before short fallbacks
# (e.g. "emergency halt" before the bare "stop") so they aren't shadowed.
_PHRASE_MAP: dict[str, RuntimeCommand] = {
    "emergency halt": RuntimeCommand.EMERGENCY_HALT,
    "e halt": RuntimeCommand.EMERGENCY_HALT,
    "e-halt": RuntimeCommand.EMERGENCY_HALT,
    "stop robot": RuntimeCommand.EMERGENCY_HALT,
    "kill simulation": RuntimeCommand.KILL_SIMULATION,
    "shut down": RuntimeCommand.SHUTDOWN_RUNTIME,
    "shutdown": RuntimeCommand.SHUTDOWN_RUNTIME,
    "restart": RuntimeCommand.RESTART_RUNTIME,
    "stop": RuntimeCommand.SHUTDOWN_RUNTIME,
}

_PHRASES_BY_LENGTH = sorted(_PHRASE_MAP, key=len, reverse=True)


def match_command(transcript: str) -> Optional[RuntimeCommand]:
    """Return the RuntimeCommand implied by a transcript, or None if no phrase matches."""
    normalized = transcript.strip().lower()
    if not normalized:
        return None
    for phrase in _PHRASES_BY_LENGTH:
        if phrase in normalized:
            return _PHRASE_MAP[phrase]
    return None
