import asyncio
import json
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.main import app


@pytest.mark.asyncio
async def test_voice_ws_returns_error_for_stop_without_start(monkeypatch):
    """Audio capture now happens entirely on the backend PC's own mic
    (see app/services/voice_capture.py) -- the client only ever sends
    'START'/'STOP' control signals over /ws/voice, never audio bytes. The
    first message must be exactly 'START'; anything else is a protocol
    error, which this test exercises deterministically without touching
    real microphone hardware.
    """
    client = TestClient(app)

    with client.websocket_connect('/ws/voice') as websocket:
        websocket.send_text('STOP')
        payload = websocket.receive_json()

    assert payload['error']
