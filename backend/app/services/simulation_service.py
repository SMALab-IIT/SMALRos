"""
SimulationService — automatically manages platform-level simulation infrastructure.

Responsibilities:
  1. Source ROS 2 Humble on the Ubuntu machine
  2. Auto-launch ros-humble-foxglove-bridge on backend startup
  3. Monitor the process and restart it automatically if it crashes
  4. Expose real-time status via the /simulation/viewer endpoint

No manual commands are required. The service starts and manages itself.

Configuration (set once as environment variables on the Ubuntu machine):
    ROBO_GAZEBO_PORT=8765       (foxglove_bridge default)
    ROBO_ROS2_DISTRO=humble     (default)
    ROBO_BRIDGE_ENABLED=true    (set false to disable auto-start)
"""

from __future__ import annotations

import asyncio
import logging
import os
import signal
from typing import Optional

from app.config import Settings

logger = logging.getLogger(__name__)


class SimulationService:
    """
    Manages the Foxglove Bridge subprocess lifecycle.

    Lifecycle:
      start()  — called once on backend startup (from main.py lifespan)
      stop()   — called on backend shutdown
    """

    def __init__(self, settings: Settings):
        self._settings = settings
        self._proc: Optional[asyncio.subprocess.Process] = None
        self._monitor_task: Optional[asyncio.Task] = None
        self._active = False
        self._bridge_status = "stopped"   # stopped | starting | running | error
        self._error: Optional[str] = None

    # ── Public API ─────────────────────────────────────────────────────────

    @property
    def bridge_status(self) -> str:
        return self._bridge_status

    @property
    def error(self) -> Optional[str]:
        return self._error

    @property
    def pid(self) -> Optional[int]:
        return self._proc.pid if self._proc else None

    async def start(self) -> None:
        """Start the bridge. Called once from main.py lifespan on backend startup."""
        if not self._settings.bridge_enabled:
            logger.info("[SimulationService] Bridge auto-start disabled (ROBO_BRIDGE_ENABLED=false)")
            return
        if self._active:
            return
        self._active = True
        self._monitor_task = asyncio.create_task(self._monitor_loop(), name="foxglove_bridge_monitor")
        logger.info(
            f"[SimulationService] Foxglove Bridge monitor started "
            f"(ws://0.0.0.0:{self._settings.gazebo_port})"
        )

    async def stop(self) -> None:
        """Stop the bridge. Called from main.py lifespan on backend shutdown."""
        if not self._active and self._proc is None:
            logger.debug("[SimulationService] stop() called but bridge is already inactive — skipping")
            return
        self._active = False
        if self._monitor_task and not self._monitor_task.done():
            self._monitor_task.cancel()
            try:
                await self._monitor_task
            except asyncio.CancelledError:
                pass
        await self._kill_proc()
        logger.info("[SimulationService] Foxglove Bridge stopped")

    # ── Internal loop ──────────────────────────────────────────────────────

    async def _monitor_loop(self) -> None:
        """Launch the bridge process, restart it automatically if it dies."""
        while self._active:
            try:
                await self._run_bridge()
            except asyncio.CancelledError:
                break
            except Exception as exc:
                self._bridge_status = "error"
                self._error = str(exc)
                logger.error(f"[SimulationService] Unexpected error: {exc}")

            if not self._active:
                break

            logger.warning("[SimulationService] Bridge exited — restarting in 5 s...")
            self._bridge_status = "starting"
            await asyncio.sleep(5)

    async def _run_bridge(self) -> None:
        """Start foxglove_bridge and stream its output. Returns when process exits."""
        distro = self._settings.ros2_distro
        port = self._settings.gazebo_port

        # Kill any stale foxglove_bridge processes that might hold the port
        kill_cmd = (
            "pkill -9 -f '[f]oxglove_bridge' 2>/dev/null; "
            "pkill -9 -f '[f]oxglove_bridge_launch\\.xml' 2>/dev/null"
        )
        
        killer = await asyncio.create_subprocess_shell(kill_cmd)
        await killer.wait()
        await asyncio.sleep(0.5)

        # Source ROS 2 system setup, then launch the bridge with QoS settings
        # that ensure TRANSIENT_LOCAL topics (like /robot_description) are received.
        cmd = (
            f"source /opt/ros/{distro}/setup.bash && "
            f"ros2 launch foxglove_bridge foxglove_bridge_launch.xml "
            f"port:={port} address:=0.0.0.0 "
            f"min_qos_depth:=1 max_qos_depth:=25 "
            f"include_hidden:=true "
            f"send_buffer_limit:=10000000"
        )

        env = _build_env()
        logger.info(f"[SimulationService] Launching: ros2 launch foxglove_bridge (port {port})")

        self._bridge_status = "starting"
        self._error = None

        proc = await asyncio.create_subprocess_exec(
            "/bin/bash", "-c", cmd,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.STDOUT,  # merge stderr into stdout
            env=env,
            preexec_fn=os.setsid,              # process group — allows killing children
        )
        self._proc = proc

        # Stream output; flip to "running" once the bridge announces itself
        assert proc.stdout is not None
        while True:
            line_bytes = await proc.stdout.readline()
            if not line_bytes:
                break
            line = line_bytes.decode("utf-8", errors="replace").rstrip()
            logger.debug(f"[foxglove_bridge] {line}")
            if self._bridge_status == "starting" and (
                "foxglove_bridge" in line.lower()
                or "websocket" in line.lower()
                or f"port {port}" in line
                or f":{port}" in line
            ):
                self._bridge_status = "running"
                logger.info(
                    f"[SimulationService] Bridge is RUNNING on ws://0.0.0.0:{port}"
                )

        await proc.wait()
        self._proc = None
        if self._bridge_status == "running":
            self._bridge_status = "stopped"

    async def _kill_proc(self) -> None:
        """Send SIGTERM to the entire process group, then SIGKILL if needed."""
        if self._proc is None:
            return
        proc = self._proc
        self._proc = None
        try:
            pgid = os.getpgid(proc.pid)
            os.killpg(pgid, signal.SIGTERM)
        except (ProcessLookupError, PermissionError):
            pass
        try:
            await asyncio.wait_for(proc.wait(), timeout=5.0)
        except asyncio.TimeoutError:
            try:
                pgid = os.getpgid(proc.pid)
                os.killpg(pgid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):
                pass
        self._bridge_status = "stopped"


# ── Helpers ────────────────────────────────────────────────────────────────

def _build_env() -> dict[str, str]:
    """Build a subprocess environment suitable for running Gazebo / ROS 2 GUI nodes."""
    env = os.environ.copy()
    # Ensure GUI apps can reach a display
    if "DISPLAY" not in env:
        env["DISPLAY"] = ":0"
    if "XAUTHORITY" not in env:
        xauth = os.path.expanduser("~/.Xauthority")
        if os.path.exists(xauth):
            env["XAUTHORITY"] = xauth
    # Wayland fallback
    if "WAYLAND_DISPLAY" not in env:
        try:
            uid = os.getuid()
            wd = f"/run/user/{uid}/wayland-0"
            if os.path.exists(wd):
                env["WAYLAND_DISPLAY"] = "wayland-0"
                env["XDG_RUNTIME_DIR"] = os.path.dirname(wd)
        except AttributeError:
            pass  # non-Linux (dev environment)
    return env


# ── Singleton ──────────────────────────────────────────────────────────────
# Imported by main.py lifespan and simulation router.

_settings = Settings()
simulation_service = SimulationService(_settings)
