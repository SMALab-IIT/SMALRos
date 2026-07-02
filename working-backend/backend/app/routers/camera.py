"""Camera streaming endpoint — subscribes dynamically to ROS2 image topics and serves frames over WebSocket."""

import asyncio
import base64
import threading
import logging
import math
import time
from typing import Optional

import cv2
import numpy as np
from fastapi import APIRouter, WebSocket, WebSocketDisconnect

logger = logging.getLogger(__name__)
router = APIRouter()

# Global states for dynamic subscriptions
_latest_frames: dict[str, bytes] = {}
_frames_lock = threading.Lock()
_node: Optional[any] = None
_subscriptions: dict[str, any] = {}
_ref_counts: dict[str, int] = {}
_lock = threading.Lock()
_running = True


def _get_target_camera_topic() -> str:
    """Get the default camera topic based on the active session and mode."""
    try:
        from app.services.runtime_service import runtime_service
        from app.models.runtime import RuntimeMode

        session = runtime_service.active_session
        if not session or not session.manifest:
            return "/camera/image_raw"

        # 1. Check if the manifest explicitly defines a camera_feed topic
        if session.manifest.topics:
            for t in session.manifest.topics:
                if getattr(t, "display_type", None) == "camera_feed":
                    return t.topic

        # 2. Fall back based on active runtime mode
        if session.mode == RuntimeMode.REAL:
            return "/zed/zed_node/left/image_rect_color"
        else:
            return "/camera/image_raw"
    except Exception as e:
        logger.warning(f"Error determining camera topic: {e}")
        return "/camera/image_raw"


def _get_or_create_node():
    """Return the shared ROS2 node, starting it and its spinner thread if not already alive."""
    global _node, _running
    if _node is not None:
        return _node

    try:
        import rclpy
        from rclpy.node import Node
        from rclpy.context import Context
        from rclpy.executors import SingleThreadedExecutor

        # Use an isolated context to prevent concurrent spinning conflicts in separate threads
        camera_context = Context()
        camera_context.init()

        _node = Node("roboplatform_camera_subscriber", context=camera_context)
        _running = True

        def _spin_worker(ctx, node):
            try:
                executor = SingleThreadedExecutor(context=ctx)
                executor.add_node(node)
                while _running and ctx.ok():
                    executor.spin_once(timeout_sec=0.05)
            except Exception as e:
                logger.debug(f"ROS2 camera node spin loop exited: {e}")
            finally:
                try:
                    node.destroy_node()
                except Exception:
                    pass
                if ctx.ok():
                    ctx.shutdown()

        spin_thread = threading.Thread(target=_spin_worker, args=(camera_context, _node), daemon=True)
        spin_thread.start()
        logger.info("ROS2 Node for dynamic camera subscriptions initialized and spinning (isolated context).")
        return _node
    except ImportError as e:
        logger.warning(f"Camera subscriber ROS2 dependencies not available: {e}")
        return None
    except Exception as e:
        logger.error(f"Error starting dynamic camera subscriber node: {e}")
        return None


def subscribe_to_topic(topic: str):
    """Increments topic reference count and creates subscription if new."""
    node = _get_or_create_node()
    if not node:
        return

    with _lock:
        if topic in _subscriptions:
            _ref_counts[topic] += 1
            logger.debug(f"Re-used subscription to {topic}. Active listeners: {_ref_counts[topic]}")
            return

        # Start a new subscription
        try:
            # Query topic type from the node to support CompressedImage vs Image dynamically
            msg_type_str = "sensor_msgs/msg/Image"
            for t_name, t_types in node.get_topic_names_and_types():
                if t_name == topic and t_types:
                    msg_type_str = t_types[0]
                    break

            _ref_counts[topic] = 1

            if "CompressedImage" in msg_type_str:
                from sensor_msgs.msg import CompressedImage
                def make_callback_compressed(t):
                    def _callback(msg):
                        try:
                            # msg.data contains the compressed JPEG/PNG bytes
                            np_arr = np.frombuffer(msg.data, np.uint8)
                            cv_image = cv2.imdecode(np_arr, cv2.IMREAD_COLOR)
                            if cv_image is not None:
                                _, jpeg = cv2.imencode(".jpg", cv_image, [cv2.IMWRITE_JPEG_QUALITY, 75])
                                with _frames_lock:
                                    _latest_frames[t] = jpeg.tobytes()
                        except Exception as ex:
                            logger.debug(f"Compressed frame encoding error for topic {t}: {ex}")
                    return _callback

                sub = node.create_subscription(CompressedImage, topic, make_callback_compressed(topic), 10)
            else:
                from sensor_msgs.msg import Image
                from cv_bridge import CvBridge
                bridge = CvBridge()

                def make_callback(t):
                    def _callback(msg):
                        try:
                            cv_image = bridge.imgmsg_to_cv2(msg, desired_encoding="bgr8")
                            _, jpeg = cv2.imencode(".jpg", cv_image, [cv2.IMWRITE_JPEG_QUALITY, 75])
                            with _frames_lock:
                                _latest_frames[t] = jpeg.tobytes()
                        except Exception as ex:
                            logger.debug(f"Raw frame encoding error for topic {t}: {ex}")
                    return _callback

                sub = node.create_subscription(Image, topic, make_callback(topic), 10)

            _subscriptions[topic] = sub
            logger.info(f"Subscribed dynamically to ROS2 topic: {topic} (Type: {msg_type_str})")
        except Exception as e:
            logger.error(f"Failed to create ROS2 subscription to {topic}: {e}")


def unsubscribe_from_topic(topic: str):
    """Decrements topic reference count and destroys subscription if 0."""
    node = _get_or_create_node()
    if not node:
        return

    with _lock:
        if topic not in _subscriptions:
            return

        _ref_counts[topic] -= 1
        if _ref_counts[topic] <= 0:
            sub = _subscriptions.pop(topic)
            try:
                node.destroy_subscription(sub)
                logger.info(f"Destroyed ROS2 subscription for unused topic: {topic}")
            except Exception as e:
                logger.debug(f"Error cleaning up subscription: {e}")

            with _frames_lock:
                _latest_frames.pop(topic, None)
            _ref_counts.pop(topic, None)


def _get_frame_b64(topic: str) -> str:
    """Return current frame as base64 JPEG, or an animated premium loading state if none."""
    with _frames_lock:
        frame = _latest_frames.get(topic)
    if frame:
        return base64.b64encode(frame).decode("utf-8")

    # Generate an elegant, animated placeholder in the Catppuccin Dark Mode theme!
    blank = np.zeros((360, 640, 3), dtype=np.uint8)
    # Catppuccin Base Background (RGB: 30, 30, 46 -> BGR: 46, 30, 30)
    blank[:] = (46, 30, 30)

    t = time.time()
    angle = int((t * 60) % 360)
    center = (320, 150)
    # Pulsing circle radius
    radius = int(35 + math.sin(t * 3.5) * 8)

    # Catppuccin Blue circle (RGB: 137, 180, 250 -> BGR: 250, 180, 137)
    cv2.circle(blank, center, radius, (250, 180, 137), 2)
    # Scanning line (Catppuccin Peach - RGB: 250, 179, 139 -> BGR: 139, 179, 250)
    x_end = int(center[0] + radius * math.cos(math.radians(angle)))
    y_end = int(center[1] + radius * math.sin(math.radians(angle)))
    cv2.line(blank, center, (x_end, y_end), (139, 179, 250), 2)

    # Render texts
    cv2.putText(blank, "SUBSCRIBED TO CAM TOPIC", (185, 235),
                cv2.FONT_HERSHEY_SIMPLEX, 0.6, (244, 214, 205), 2) # Catppuccin Text
    
    # Center the topic name
    text_size = cv2.getTextSize(topic, cv2.FONT_HERSHEY_SIMPLEX, 0.45, 1)[0]
    tx = max(10, 320 - int(text_size[0] / 2))
    cv2.putText(blank, topic, (tx, 265),
                cv2.FONT_HERSHEY_SIMPLEX, 0.45, (200, 173, 166), 1) # Catppuccin Subtext

    cv2.putText(blank, "Waiting for stream frames...", (200, 305),
                cv2.FONT_HERSHEY_SIMPLEX, 0.45, (150, 140, 140), 1, cv2.LINE_AA)

    _, jpeg = cv2.imencode(".jpg", blank)
    return base64.b64encode(jpeg.tobytes()).decode("utf-8")


@router.websocket("/ws")
async def camera_ws(websocket: WebSocket):
    """WebSocket endpoint that accepts a custom 'topic' query parameter,
    subscribes dynamically, and pushes JPEG frames as base64 JSON.
    """
    await websocket.accept()
    topic = websocket.query_params.get("topic") or _get_target_camera_topic()
    subscribe_to_topic(topic)

    try:
        while True:
            frame_b64 = await asyncio.get_event_loop().run_in_executor(
                None, _get_frame_b64, topic
            )
            await websocket.send_json({"frame": frame_b64})
            await asyncio.sleep(0.1)  # ~10 fps
    except WebSocketDisconnect:
        pass
    except Exception as e:
        logger.debug(f"Camera WS disconnected: {e}")
    finally:
        unsubscribe_from_topic(topic)


@router.get("/snapshot")
async def camera_snapshot(topic: Optional[str] = None):
    """Single JPEG snapshot of the selected camera topic."""
    from fastapi.responses import Response

    t = topic or _get_target_camera_topic()
    with _frames_lock:
        frame = _latest_frames.get(t)

    if not frame:
        blank = np.zeros((360, 640, 3), dtype=np.uint8)
        blank[:] = (46, 30, 30)
        cv2.putText(blank, f"No feed on {t}", (180, 180),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.7, (205, 214, 244), 2)
        _, jpeg = cv2.imencode(".jpg", blank)
        frame = jpeg.tobytes()

    return Response(content=frame, media_type="image/jpeg")
