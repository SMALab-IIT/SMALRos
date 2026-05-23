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

# High-fidelity mock URDF XML string matching JAKA Zu5 + OnRobot 2FG7 gripper
MOCK_URDF = """<?xml version="1.0" encoding="utf-8"?>
<robot name="jaka_zu5">
  <link name="base_link">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_0.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint1" type="revolute">
    <parent link="base_link"/>
    <child link="link_1"/>
    <origin xyz="0 0 0.12015" rpy="0 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_1">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_1.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint2" type="revolute">
    <parent link="link_1"/>
    <child link="link_2"/>
    <origin xyz="0 0 0" rpy="1.5708 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_2">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_2.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint3" type="revolute">
    <parent link="link_2"/>
    <child link="link_3"/>
    <origin xyz="0.43 0 0" rpy="0 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_3">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_3.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint4" type="revolute">
    <parent link="link_3"/>
    <child link="link_4"/>
    <origin xyz="0.3685 0 -0.114" rpy="0 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_4">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_4.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint5" type="revolute">
    <parent link="link_4"/>
    <child link="link_5"/>
    <origin xyz="0 -0.1135 0" rpy="1.5708 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_5">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_5.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint6" type="revolute">
    <parent link="link_5"/>
    <child link="link_6"/>
    <origin xyz="0 0.107 0" rpy="-1.5708 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_6">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_6.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="gripper_base_joint" type="fixed">
    <parent link="link_6"/>
    <child link="gripper_base"/>
    <origin xyz="0 0 0" rpy="0 0 -2.26893"/>
  </joint>

  <link name="gripper_base">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://onrobot_description/base_link.glb" scale="0.001 0.001 0.001"/>
      </geometry>
    </visual>
  </link>

  <joint name="camera_mount_joint" type="fixed">
    <parent link="gripper_base"/>
    <child link="camera_mount"/>
    <origin xyz="0 0 0" rpy="0 0 0"/>
  </joint>

  <link name="camera_mount">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://onrobot_description/camera_mount.glb" scale="0.001 0.001 0.001"/>
      </geometry>
    </visual>
  </link>

  <joint name="left_finger_joint" type="prismatic">
    <parent link="gripper_base"/>
    <child link="left_finger"/>
    <origin xyz="0.032239 -0.029494 0.12005" rpy="0 0 0"/>
    <axis xyz="-1 0 0"/>
    <limit lower="0" upper="0.019" effort="50" velocity="0.1"/>
  </joint>

  <link name="left_finger">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://onrobot_description/left_finger_link.glb" scale="0.001 0.001 0.001"/>
      </geometry>
    </visual>
  </link>

  <joint name="right_finger_joint" type="prismatic">
    <parent link="gripper_base"/>
    <child link="right_finger"/>
    <origin xyz="-0.054361 -0.029494 0.12005" rpy="0 0 0"/>
    <axis xyz="1 0 0"/>
    <limit lower="0" upper="0.019" effort="50" velocity="0.1"/>
  </joint>

  <link name="right_finger">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://onrobot_description/right_finger_link.glb" scale="0.001 0.001 0.001"/>
      </geometry>
    </visual>
  </link>
</robot>
"""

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
            f"ROS 2 subscriber deps not available ({e}). Starting interactive MOCK kinematic TF engine..."
        )
        t = 0.0
        while _telemetry_running:
            # Generate moving joints
            joints = [
                math.sin(t) * 0.5,
                math.cos(t) * 0.4,
                math.sin(t * 1.5) * 0.6,
                math.cos(t * 0.8) * 0.3,
                math.sin(t * 2.0) * 0.5,
                math.cos(t * 1.2) * 0.4,
            ]
            stroke = (math.sin(t * 0.5) + 1.0) * 0.0095 # dynamic gripper stroke oscillation (0.0 to 0.019m)

            # Build relative TF map
            tf_data = {}
            def add_tf(child, parent, trans, rot_q):
                tf_data[child] = {
                    "parent": parent,
                    "translation": {"x": trans[0], "y": trans[1], "z": trans[2]},
                    "rotation": {"x": rot_q[0], "y": rot_q[1], "z": rot_q[2], "w": rot_q[3]}
                }

            # Link 1
            q1 = quaternion_from_axis_angle([0, 0, 1], joints[0])
            add_tf("link_1", "base_link", [0.0, 0.0, 0.12015], q1)

            # Link 2
            q_orig2 = quaternion_from_euler(1.5708, 0.0, 0.0)
            q_joint2 = quaternion_from_axis_angle([0, 0, 1], joints[1])
            q2 = quaternion_multiply(q_orig2, q_joint2)
            add_tf("link_2", "link_1", [0.0, 0.0, 0.0], q2)

            # Link 3
            q3 = quaternion_from_axis_angle([0, 0, 1], joints[2])
            add_tf("link_3", "link_2", [0.43, 0.0, 0.0], q3)

            # Link 4
            q4 = quaternion_from_axis_angle([0, 0, 1], joints[3])
            add_tf("link_4", "link_3", [0.3685, 0.0, -0.114], q4)

            # Link 5
            q_orig5 = quaternion_from_euler(1.5708, 0.0, 0.0)
            q_joint5 = quaternion_from_axis_angle([0, 0, 1], joints[4])
            q5 = quaternion_multiply(q_orig5, q_joint5)
            add_tf("link_5", "link_4", [0.0, -0.1135, 0.0], q5)

            # Link 6
            q_orig6 = quaternion_from_euler(-1.5708, 0.0, 0.0)
            q_joint6 = quaternion_from_axis_angle([0, 0, 1], joints[5])
            q6 = quaternion_multiply(q_orig6, q_joint6)
            add_tf("link_6", "link_5", [0.0, 0.107, 0.0], q6)

            # Gripper base
            q_grip = quaternion_from_euler(0.0, 0.0, -2.26893)
            add_tf("gripper_base", "link_6", [0.0, 0.0, 0.0], q_grip)

            # Camera mount
            add_tf("camera_mount", "gripper_base", [0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 1.0])

            # Left finger
            add_tf("left_finger", "gripper_base", [0.032239 - stroke, -0.029494, 0.12005], [0.0, 0.0, 0.0, 1.0])

            # Right finger
            add_tf("right_finger", "gripper_base", [-0.054361 + stroke, -0.029494, 0.12005], [0.0, 0.0, 0.0, 1.0])

            with _telemetry_lock:
                _telemetry_state["joints"] = joints
                _telemetry_state["joint_names"] = ["joint1", "joint2", "joint3", "joint4", "joint5", "joint6"]
                _telemetry_state["robotDescription"] = MOCK_URDF
                _telemetry_state["tf"] = tf_data
                _telemetry_state["gripperStroke"] = stroke
                _telemetry_state["safety_state"] = "normal"

            t += 0.05
            time.sleep(0.033)
        return

    try:
        from rclpy.context import Context
        from rclpy.executors import SingleThreadedExecutor

        # Use an isolated context to prevent concurrent spinning conflicts in separate threads
        telemetry_context = Context()
        telemetry_context.init()

        reset_telemetry_state()

        # Initialize robotDescription from the global cache if it exists, otherwise fallback to MOCK_URDF
        global _last_robot_description
        if not _last_robot_description:
            _last_robot_description = MOCK_URDF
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
        logger.warning(f"ROS 2 telemetry subscriber encountered an error: {e}")
    finally:
        logger.info("ROS 2 telemetry subscriber stopped")


def reset_telemetry_state():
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
