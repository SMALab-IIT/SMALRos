"""WebSocket endpoints for real-time log and telemetry streaming to the frontend."""

from __future__ import annotations

import asyncio
import logging
import math
import threading
import time
from collections import deque
from typing import Optional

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


# Global telemetry state
_telemetry_state = {
    "joints": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    "safety_state": "normal",
    "mode": "simulation",
}
_telemetry_lock = threading.Lock()
_telemetry_thread: Optional[threading.Thread] = None
_telemetry_running = False


def _ros2_telemetry_subscriber():
    """Subscribes to ROS 2 /joint_states in the background.
    Falls back to a smooth mock telemetry sine wave if ROS 2 dependencies are missing.
    """
    global _telemetry_running, _telemetry_state

    try:
        import rclpy
        from rclpy.node import Node
        from sensor_msgs.msg import JointState
    except ImportError as e:
        logger.warning(
            f"ROS 2 subscriber deps not available ({e}). Starting MOCK telemetry loop..."
        )
        t = 0.0
        while _telemetry_running:
            # Generate a continuous smooth wave pattern for a 6-DoF robot arm
            with _telemetry_lock:
                _telemetry_state["joints"] = [
                    math.sin(t) * 0.5,
                    math.cos(t) * 0.4,
                    math.sin(t * 1.5) * 0.6,
                    math.cos(t * 0.8) * 0.3,
                    math.sin(t * 2.0) * 0.5,
                    math.cos(t * 1.2) * 0.4,
                ]
                _telemetry_state["safety_state"] = "normal"
            t += 0.05
            time.sleep(0.033)  # ~30Hz update rate
        return

    try:
        if not rclpy.ok():
            rclpy.init()
        node = Node("roboplatform_telemetry_subscriber")

        def _joint_callback(msg: JointState):
            global _telemetry_state
            if msg.position:
                with _telemetry_lock:
                    # Extract up to 6 joints for the robot arm
                    _telemetry_state["joints"] = list(msg.position[:6])

        node.create_subscription(JointState, "/joint_states", _joint_callback, 10)
        logger.info("ROS 2 telemetry subscriber started on /joint_states")

        while _telemetry_running:
            rclpy.spin_once(node, timeout_sec=0.05)

        node.destroy_node()
    except Exception as e:
        logger.warning(f"ROS 2 telemetry subscriber encountered an error: {e}")
    finally:
        logger.info("ROS 2 telemetry subscriber stopped")


def _ensure_telemetry_subscriber():
    """Starts the background telemetry thread if it is not already running."""
    global _telemetry_thread, _telemetry_running
    if _telemetry_thread and _telemetry_thread.is_alive():
        return
    _telemetry_running = True
    _telemetry_thread = threading.Thread(target=_ros2_telemetry_subscriber, daemon=True)
    _telemetry_thread.start()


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


@router.websocket("/ws/telemetry")
async def websocket_telemetry(ws: WebSocket):
    """Stream real-time joint states and safety telemetry to the tablet at 30Hz."""
    await ws.accept()
    _ensure_telemetry_subscriber()
    try:
        while True:
            with _telemetry_lock:
                data = dict(_telemetry_state)
            await ws.send_json(data)
            await asyncio.sleep(0.033)  # ~30Hz
    except WebSocketDisconnect:
        pass
    except Exception as e:
        logger.debug(f"Telemetry WebSocket closed: {e}")
