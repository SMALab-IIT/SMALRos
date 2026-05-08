"""Camera streaming endpoint — subscribes to ROS2 image topic and serves frames over WebSocket."""

import asyncio
import base64
import threading
import logging
from typing import Optional

import cv2
import numpy as np
from fastapi import APIRouter, WebSocket, WebSocketDisconnect

logger = logging.getLogger(__name__)
router = APIRouter()

# Global frame buffer
_latest_frame: Optional[bytes] = None
_frame_lock = threading.Lock()
_subscriber_thread: Optional[threading.Thread] = None
_running = False


def _ros2_camera_subscriber():
    """Background thread that subscribes to /camera/image_raw and captures frames."""
    global _latest_frame, _running

    try:
        import rclpy
        from rclpy.node import Node
        from sensor_msgs.msg import Image
        from cv_bridge import CvBridge
    except ImportError as e:
        logger.warning(f"Camera subscriber deps not available: {e}")
        return

    try:
        if not rclpy.ok():
            rclpy.init(args=None)
        node = Node("roboplatform_camera_subscriber")
        bridge = CvBridge()

        def _image_callback(msg: Image):
            global _latest_frame
            try:
                cv_image = bridge.imgmsg_to_cv2(msg, desired_encoding="bgr8")
                _, jpeg = cv2.imencode(".jpg", cv_image, [cv2.IMWRITE_JPEG_QUALITY, 75])
                with _frame_lock:
                    _latest_frame = jpeg.tobytes()
            except Exception as e:
                logger.debug(f"Camera frame error: {e}")

        node.create_subscription(Image, "/camera/image_raw", _image_callback, 10)
        logger.info("Camera subscriber started on /camera/image_raw")

        while _running:
            rclpy.spin_once(node, timeout_sec=0.05)

        node.destroy_node()
    except Exception as e:
        logger.warning(f"Camera subscriber error: {e}")
    finally:
        logger.info("Camera subscriber stopped")


def _ensure_subscriber():
    """Start camera subscriber thread if not already running."""
    global _subscriber_thread, _running
    if _subscriber_thread and _subscriber_thread.is_alive():
        return
    _running = True
    _subscriber_thread = threading.Thread(target=_ros2_camera_subscriber, daemon=True)
    _subscriber_thread.start()


def _get_frame_b64() -> str:
    """Return current frame as base64 JPEG, or a placeholder if none."""
    with _frame_lock:
        frame = _latest_frame
    if frame:
        return base64.b64encode(frame).decode("utf-8")
    # Placeholder
    blank = np.zeros((360, 640, 3), dtype=np.uint8)
    cv2.putText(blank, "Waiting for camera...", (140, 180),
                cv2.FONT_HERSHEY_SIMPLEX, 1, (80, 80, 80), 2)
    _, jpeg = cv2.imencode(".jpg", blank)
    return base64.b64encode(jpeg.tobytes()).decode("utf-8")


@router.websocket("/ws")
async def camera_ws(websocket: WebSocket):
    """WebSocket endpoint that pushes JPEG frames as base64 JSON messages.
    Works through HTTPS tunnels and proxies (unlike MJPEG streaming).
    """
    await websocket.accept()
    _ensure_subscriber()
    try:
        while True:
            frame_b64 = await asyncio.get_event_loop().run_in_executor(
                None, _get_frame_b64
            )
            await websocket.send_json({"frame": frame_b64})
            await asyncio.sleep(0.1)  # ~10 fps — keeps tunnel happy
    except WebSocketDisconnect:
        pass
    except Exception as e:
        logger.debug(f"Camera WS disconnected: {e}")


@router.get("/snapshot")
async def camera_snapshot():
    """Single JPEG snapshot (for testing)."""
    from fastapi.responses import Response
    with _frame_lock:
        frame = _latest_frame
    if not frame:
        blank = np.zeros((360, 640, 3), dtype=np.uint8)
        cv2.putText(blank, "No camera feed", (180, 180),
                    cv2.FONT_HERSHEY_SIMPLEX, 1, (100, 100, 100), 2)
        _, jpeg = cv2.imencode(".jpg", blank)
        frame = jpeg.tobytes()
    return Response(content=frame, media_type="image/jpeg")
