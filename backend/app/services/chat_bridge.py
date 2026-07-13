"""Bridges the ErgoBot (Julie) voice/RULA ROS 2 topics to the frontend.

Mirrors the isolated-context background-subscriber pattern used by
`_ros2_telemetry_subscriber` in `app/routers/ws.py`: its own rclpy Context,
Node and SingleThreadedExecutor running in a daemon thread, with a shared
state dict guarded by a lock that the `/ws/chat` endpoint polls.

Expects the process to already have `~/Videos/Julie-inspectionfinal/install/
setup.bash` sourced (so `body_data_msgs` is importable) and ROS_DOMAIN_ID set
to match whatever `run_ergobot.sh` is using (default 0). If body_data_msgs
isn't available, RULA data is simply omitted rather than crashing.
"""

from __future__ import annotations

import logging
import threading
import time
from collections import deque
from datetime import datetime, timezone
from typing import Optional

logger = logging.getLogger(__name__)

_state = {
    "messages": deque(maxlen=200),
    "speaking": False,
    "person_count": 0,
    "rula": None,
}
_lock = threading.Lock()
_next_id = 1

_publisher = None
_ready = threading.Event()

_thread: Optional[threading.Thread] = None
_running = False


def _append_message(role: str, text: str) -> None:
    global _next_id
    if not text or not text.strip():
        return
    with _lock:
        msg = {
            "id": _next_id,
            "role": role,
            "text": text,
            "ts": datetime.now(timezone.utc).isoformat(),
        }
        _next_id += 1
        _state["messages"].append(msg)


def _chat_bridge_thread():
    global _publisher, _running

    try:
        import rclpy
        from rclpy.node import Node
        from std_msgs.msg import String, Bool, Int16
    except ImportError as e:
        logger.warning(f"rclpy not available ({e}). Chat bridge disabled.")
        while _running:
            time.sleep(1.0)
        return

    try:
        from rclpy.context import Context
        from rclpy.executors import SingleThreadedExecutor

        chat_context = Context()
        chat_context.init()

        node = Node("roboplatform_chat_bridge", context=chat_context)

        def _user_speech_cb(msg):
            _append_message("user", msg.data)

        def _julie_speech_cb(msg):
            _append_message("julie", msg.data)

        def _speaking_cb(msg):
            with _lock:
                _state["speaking"] = bool(msg.data)

        def _person_count_cb(msg):
            with _lock:
                _state["person_count"] = int(msg.data)

        node.create_subscription(String, "/humans/voices/user/speech", _user_speech_cb, 10)
        node.create_subscription(String, "/speak_text", _julie_speech_cb, 10)
        node.create_subscription(Bool, "/ergo/tts_speaking", _speaking_cb, 10)
        node.create_subscription(Int16, "/ergo/person_count", _person_count_cb, 10)

        try:
            from body_data_msgs.msg import ErgoStatus

            def _ergo_status_cb(msg):
                with _lock:
                    _state["rula"] = {
                        "max": msg.rula_score_max,
                        "left": msg.rula_score_left,
                        "right": msg.rula_score_right,
                        "risk_level": msg.risk_level,
                        "recommendation": msg.recommendation,
                    }

            node.create_subscription(ErgoStatus, "/ergo/ergo_status", _ergo_status_cb, 10)
            logger.info("Chat bridge subscribed to /ergo/ergo_status (RULA)")
        except ImportError as e:
            logger.warning(
                f"body_data_msgs not importable ({e}) — RULA data will be omitted. "
                "Source Julie-inspectionfinal's install/setup.bash before starting the backend."
            )

        _publisher = node.create_publisher(String, "/humans/voices/user/speech", 10)

        logger.info(
            "Chat bridge subscribed to /humans/voices/user/speech, /speak_text, "
            "/ergo/tts_speaking, /ergo/person_count"
        )
        _ready.set()

        executor = SingleThreadedExecutor(context=chat_context)
        executor.add_node(node)

        while _running and chat_context.ok():
            executor.spin_once(timeout_sec=0.05)

        node.destroy_node()
        if chat_context.ok():
            chat_context.shutdown()
    except Exception:
        logger.exception("Chat bridge encountered an error")
    finally:
        _ready.clear()
        _publisher = None
        logger.info("Chat bridge stopped")


def ensure_chat_bridge() -> None:
    """Starts the background chat-bridge thread if it is not already running."""
    global _thread, _running
    if _thread and _thread.is_alive():
        return
    _running = True
    _thread = threading.Thread(target=_chat_bridge_thread, daemon=True)
    _thread.start()


def publish_user_text(text: str, timeout_sec: float = 2.0) -> bool:
    """Publishes typed/spoken text from the UI to /humans/voices/user/speech.

    rclpy publishers are safe to call from any thread, so this can be invoked
    directly from the FastAPI event loop.
    """
    if not text or not text.strip():
        return False
    if not _ready.wait(timeout=timeout_sec) or _publisher is None:
        logger.warning("Chat bridge not ready — dropping outgoing message")
        return False

    from std_msgs.msg import String

    _publisher.publish(String(data=text.strip()))
    return True


def get_snapshot(since_id: int = 0) -> dict:
    """Returns messages newer than since_id plus the latest status fields.

    When ``since_id`` is 0 (first poll from a freshly connected client), cap
    the returned messages to the most recent 20 to keep the initial WebSocket
    frame small and prevent corrupt-frame errors on mobile connections.
    """
    with _lock:
        new_messages = [m for m in _state["messages"] if m["id"] > since_id]
        # Cap initial dump so the first frame stays small (~2KB instead of 5KB+)
        if since_id == 0 and len(new_messages) > 20:
            new_messages = new_messages[-20:]
        last_id = _state["messages"][-1]["id"] if _state["messages"] else since_id
        return {
            "messages": new_messages,
            "last_id": last_id,
            "speaking": _state["speaking"],
            "person_count": _state["person_count"],
            "rula": _state["rula"],
        }
