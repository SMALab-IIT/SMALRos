"""WebSocket endpoints for real-time log and telemetry streaming to the frontend."""

from __future__ import annotations

import asyncio
import logging
import math
import threading
import time
from collections import deque
from pathlib import Path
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
        # Snapshot the buffer before iterating — broadcast() appends concurrently
        for entry in list(self._buffer):
            await ws.send_json(entry)

    def disconnect(self, ws: WebSocket):
        self._clients.discard(ws)

    async def broadcast(self, entry: dict):
        """Send a log entry to all connected clients."""
        self._buffer.append(entry)
        dead = set()
        # Snapshot clients — disconnect() can mutate the set between awaits
        for ws in list(self._clients):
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


# Global telemetry state and URDF cache
_last_robot_description = ""
_telemetry_state = {
    "joints": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
    "joint_names": ["joint1", "joint2", "joint3", "joint4", "joint5", "joint6"],
    "robotDescription": "",
    "tf": {},
    "gripperStroke": 0.0,
    "safety_state": "normal",
    "mode": "simulation",
}
_telemetry_lock = threading.Lock()
_telemetry_thread: Optional[threading.Thread] = None
_telemetry_running = False

# Quaternion mathematical solvers for relative kinematics calculation in simulated/mock fallback mode
def quaternion_from_axis_angle(axis, angle):
    half_angle = angle / 2.0
    sin_half = math.sin(half_angle)
    cos_half = math.cos(half_angle)
    length = math.sqrt(sum(a*a for a in axis))
    if length == 0:
        return [0.0, 0.0, 0.0, 1.0]
    return [
        axis[0] / length * sin_half,
        axis[1] / length * sin_half,
        axis[2] / length * sin_half,
        cos_half
    ]

def quaternion_multiply(q1, q2):
    x1, y1, z1, w1 = q1
    x2, y2, z2, w2 = q2
    return [
        w1*x2 + x1*w2 + y1*z2 - z1*y2,
        w1*y2 - x1*z2 + y1*w2 + z1*x2,
        w1*z2 + x1*y2 - y1*x2 + z1*w2,
        w1*w2 - x1*x2 - y1*y2 - z1*z2
    ]

def quaternion_from_euler(ai, aj, ak):
    qx = quaternion_from_axis_angle([1.0, 0.0, 0.0], ai)
    qy = quaternion_from_axis_angle([0.0, 1.0, 0.0], aj)
    qz = quaternion_from_axis_angle([0.0, 0.0, 1.0], ak)
    return quaternion_multiply(qz, quaternion_multiply(qy, qx))



def get_project_urdf(session) -> Optional[str]:
    """Retrieves or compiles the URDF XML for the active session's workspace."""
    if not session or not session.manifest or not session.manifest.workspace:
        return None
    
    try:
        ws_path = Path(session.manifest.workspace.ros2_path).expanduser().resolve()
        if not ws_path.exists():
            return None
            
        # 1. Search for pre-compiled .urdf files first
        urdf_files = list(ws_path.glob("src/**/*_description/urdf/*.urdf"))
        if not urdf_files:
            urdf_files = list(ws_path.glob("**/*.urdf"))
        # Exclude build and install directories for precompiled URDFs
        urdf_files = [f for f in urdf_files if "build/" not in str(f) and "install/" not in str(f)]
        
        if urdf_files:
            try:
                urdf_path = urdf_files[0]
                logger.info(f"Loading pre-compiled URDF for active project from {urdf_path}")
                return urdf_path.read_text()
            except Exception as e:
                logger.warning(f"Failed to read pre-compiled URDF: {e}")

        # 2. Search for .urdf.xacro files and compile them
        xacro_files = list(ws_path.glob("src/**/*_description/urdf/*.urdf.xacro"))
        if not xacro_files:
            xacro_files = list(ws_path.glob("**/*.urdf.xacro"))
        xacro_files = [f for f in xacro_files if "build/" not in str(f) and "install/" not in str(f)]
            
        if xacro_files:
            xacro_path = xacro_files[0]
            setup_bash = ws_path / "install" / "setup.bash"
            
            import subprocess
            if setup_bash.exists():
                cmd = f"source {setup_bash} && xacro {xacro_path}"
                res = subprocess.run(cmd, shell=True, executable="/bin/bash", capture_output=True, text=True)
                if res.returncode == 0 and res.stdout.strip():
                    logger.info(f"Successfully compiled Xacro for active project from {xacro_path}")
                    return res.stdout
                else:
                    logger.warning(f"Xacro compile with source failed: {res.stderr}")
            
            # Try running without sourcing as fallback
            res = subprocess.run(f"xacro {xacro_path}", shell=True, capture_output=True, text=True)
            if res.returncode == 0 and res.stdout.strip():
                logger.info(f"Successfully compiled Xacro (no source fallback) from {xacro_path}")
                return res.stdout
            else:
                logger.warning(f"Xacro compile without source failed: {res.stderr}")
    except Exception as e:
        logger.warning(f"Error resolving project URDF: {e}")
    return None

def _ros2_telemetry_subscriber():
    """Subscribes to ROS 2 topics (/joint_states, /robot_description, /tf, /tf_static).
    Falls back to a dynamic kinematics math solver publishing full TF transform trees if ROS 2 is not available.
    """
    global _telemetry_running, _telemetry_state

    try:
        import rclpy
        from rclpy.node import Node
        from rclpy.qos import QoSProfile, DurabilityPolicy
        from sensor_msgs.msg import JointState
        from std_msgs.msg import String
        from tf2_msgs.msg import TFMessage
    except ImportError as e:
        logger.warning(
            f"ROS 2 subscriber deps not available ({e}). Telemetry subscriber disabled."
        )
        while _telemetry_running:
            time.sleep(1.0)
        return

    try:
        from rclpy.context import Context
        from rclpy.executors import SingleThreadedExecutor

        # Use an isolated context to prevent concurrent spinning conflicts in separate threads
        telemetry_context = Context()
        telemetry_context.init()

        reset_telemetry_state(restart=False)

        # Initialize robotDescription from the global cache if it exists, otherwise fallback to compiled workspace URDF
        global _last_robot_description
        if not _last_robot_description:
            from app.services.runtime_service import runtime_service
            _last_robot_description = get_project_urdf(runtime_service.active_session) or ""
        with _telemetry_lock:
            _telemetry_state["robotDescription"] = _last_robot_description

        node = Node("roboplatform_telemetry_subscriber", context=telemetry_context)

        # Set up standard transient local durability for robot description & static TF
        transient_local_qos = QoSProfile(
            depth=1,
            durability=DurabilityPolicy.TRANSIENT_LOCAL
        )

        def _joint_callback(msg: JointState):
            global _telemetry_state
            logger.debug(f"_joint_callback invoked with {len(msg.position)} joints")
            if msg.position:
                with _telemetry_lock:
                    _telemetry_state["joints"] = list(msg.position)
                    if msg.name:
                        _telemetry_state["joint_names"] = list(msg.name)

        def _description_callback(msg: String):
            global _telemetry_state, _last_robot_description
            if msg.data:
                _last_robot_description = msg.data
            with _telemetry_lock:
                _telemetry_state["robotDescription"] = _last_robot_description
                _telemetry_state["tf"] = {}
                _telemetry_state["joints"] = []
                _telemetry_state["joint_names"] = []
                logger.info("Received dynamic /robot_description URDF topic update and cleared telemetry cache.")

        def _tf_callback(msg: TFMessage):
            global _telemetry_state
            with _telemetry_lock:
                if "tf" not in _telemetry_state:
                    _telemetry_state["tf"] = {}
                for transform in msg.transforms:
                    child_id = transform.child_frame_id
                    if child_id.startswith("/"):
                        child_id = child_id[1:]
                    parent_id = transform.header.frame_id
                    if parent_id.startswith("/"):
                        parent_id = parent_id[1:]

                    t_val = transform.transform.translation
                    r_val = transform.transform.rotation
                    _telemetry_state["tf"][child_id] = {
                        "parent": parent_id,
                        "translation": {"x": t_val.x, "y": t_val.y, "z": t_val.z},
                        "rotation": {"x": r_val.x, "y": r_val.y, "z": r_val.z, "w": r_val.w}
                    }

        node.create_subscription(JointState, "/joint_states", _joint_callback, 10)
        node.create_subscription(String, "/robot_description", _description_callback, transient_local_qos)
        node.create_subscription(TFMessage, "/tf", _tf_callback, 10)
        node.create_subscription(TFMessage, "/tf_static", _tf_callback, transient_local_qos)

        logger.info("ROS 2 subscriber subscribed to /joint_states, /robot_description, /tf, /tf_static")

        executor = SingleThreadedExecutor(context=telemetry_context)
        executor.add_node(node)

        while _telemetry_running and telemetry_context.ok():
            executor.spin_once(timeout_sec=0.05)

        node.destroy_node()
        if telemetry_context.ok():
            telemetry_context.shutdown()
    except Exception as e:
        logger.exception("ROS 2 telemetry subscriber encountered an error")
    finally:
        logger.info("ROS 2 telemetry subscriber stopped")


def stop_telemetry_subscriber():
    """Stops the background telemetry thread if it is running."""
    global _telemetry_thread, _telemetry_running
    if _telemetry_thread and _telemetry_thread.is_alive():
        _telemetry_running = False
        if threading.current_thread() != _telemetry_thread:
            _telemetry_thread.join(timeout=0.5)
    _telemetry_thread = None


def restart_telemetry_subscriber():
    """Stops and restarts the telemetry subscriber thread to re-initialize ROS 2 subscriptions."""
    stop_telemetry_subscriber()
    _ensure_telemetry_subscriber()


def reset_telemetry_state(restart: bool = True):
    """Clear cached telemetry states (tf, joints) to avoid stale mock keys bleeding into active runs."""
    global _last_robot_description
    _last_robot_description = ""
    with _telemetry_lock:
        _telemetry_state["joints"] = []
        _telemetry_state["joint_names"] = []
        _telemetry_state["robotDescription"] = ""
        _telemetry_state["tf"] = {}
        _telemetry_state["gripperStroke"] = 0.0
    logger.info("Telemetry state cache reset successfully.")
    if restart:
        restart_telemetry_subscriber()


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
