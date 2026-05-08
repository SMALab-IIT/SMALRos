"""WebSocket endpoint for real-time log streaming to the frontend."""

from __future__ import annotations

import asyncio
import logging
from collections import deque

from fastapi import APIRouter, WebSocket, WebSocketDisconnect

logger = logging.getLogger(__name__)

router = APIRouter()


class LogBroadcaster:
    """Broadcasts log lines to all connected WebSocket clients."""

    def __init__(self, max_buffer: int = 500):
        self._clients: set[WebSocket] = set()
        self._buffer: deque[dict] = deque(maxlen=max_buffer)

    async def connect(self, ws: WebSocket):
        await ws.accept()
        self._clients.add(ws)
        # Send buffered history on connect
        for entry in self._buffer:
            await ws.send_json(entry)

    def disconnect(self, ws: WebSocket):
        self._clients.discard(ws)

    async def broadcast(self, entry: dict):
        """Send a log entry to all connected clients."""
        self._buffer.append(entry)
        dead = set()
        for ws in self._clients:
            try:
                await ws.send_json(entry)
            except Exception:
                dead.add(ws)
        self._clients -= dead

    @property
    def client_count(self) -> int:
        return len(self._clients)


# Singleton broadcaster
log_broadcaster = LogBroadcaster()


@router.websocket("/ws/logs")
async def websocket_logs(ws: WebSocket):
    """Stream runtime logs to the frontend in real time."""
    await log_broadcaster.connect(ws)
    try:
        while True:
            # Keep connection alive; client can send pings
            await ws.receive_text()
    except WebSocketDisconnect:
        log_broadcaster.disconnect(ws)


@router.websocket("/ws/status")
async def websocket_status(ws: WebSocket):
    """Stream runtime status updates every second."""
    from app.services.runtime_service import runtime_service

    await ws.accept()
    try:
        while True:
            status = runtime_service.get_status()
            if status:
                await ws.send_json(status.model_dump())
            else:
                await ws.send_json({"state": "idle"})
            await asyncio.sleep(1)
    except WebSocketDisconnect:
        pass
