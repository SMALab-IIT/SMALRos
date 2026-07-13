"""Process Manager — spawns, monitors, and kills ROS2 subprocesses."""

from __future__ import annotations

import asyncio
import logging
import os
import re
import signal
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Optional

from app.config import Settings

logger = logging.getLogger(__name__)
settings = Settings()
ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


@dataclass
class ManagedProcess:
    role: str
    command: str
    pid: Optional[int] = None
    process: Optional[asyncio.subprocess.Process] = None
    state: str = "pending"  # pending | starting | ready | crashed | stopped
    restart_count: int = 0
    stdout_lines: list[str] = field(default_factory=list)
    stderr_lines: list[str] = field(default_factory=list)


class ProcessManager:
    """Manages ROS2 subprocess lifecycle for a single project session."""

    def __init__(self, workspace_path: str, ros2_distro: str = "humble"):
        self._workspace_path = Path(workspace_path).expanduser()
        self._ros2_distro = ros2_distro
        self._processes: dict[str, ManagedProcess] = {}
        self._log_callbacks: list[Callable[[str, str, str], None]] = []
        self._ephemeral_processes: list[asyncio.subprocess.Process] = []

    def register_ephemeral_process(self, proc: asyncio.subprocess.Process) -> None:
        """Register an ephemeral subprocess so it can be terminated on stop/shutdown."""
        self._ephemeral_processes.append(proc)

    def unregister_ephemeral_process(self, proc: asyncio.subprocess.Process) -> None:
        """Unregister an ephemeral subprocess once it has finished."""
        if proc in self._ephemeral_processes:
            try:
                self._ephemeral_processes.remove(proc)
            except ValueError:
                pass

    @property
    def processes(self) -> dict[str, ManagedProcess]:
        return self._processes

    def on_log(self, callback: Callable[[str, str, str], None]):
        """Register a callback for log output: callback(role, stream, line)."""
        self._log_callbacks.append(callback)

    def _build_env(self) -> dict[str, str]:
        """Build environment with ROS2 workspace sourced."""
        env = os.environ.copy()
        setup_bash = self._workspace_path / "install" / "setup.bash"
        env["ROBO_WS_SETUP"] = str(setup_bash)
        # Force Python subprocesses (ros2 run *.py nodes) to flush stdout/stderr
        # immediately instead of block-buffering when writing to a pipe.
        env["PYTHONUNBUFFERED"] = "1"
        # Force Gazebo to run offline to prevent hangs while downloading models from fuel
        env["IGN_FUEL_FORCE_OFFLINE"] = "1"
        env["GZ_FUEL_FORCE_OFFLINE"] = "1"
        # Ensure GUI apps (Gazebo, RViz2) can connect to the display
        if "DISPLAY" not in env:
            env["DISPLAY"] = ":0"
        if "XAUTHORITY" not in env:
            xauth = os.path.expanduser("~/.Xauthority")
            if os.path.exists(xauth):
                env["XAUTHORITY"] = xauth
        # Wayland support
        if "WAYLAND_DISPLAY" not in env:
            wd = os.path.expanduser(f"/run/user/{os.getuid()}/wayland-0")
            if os.path.exists(wd):
                env["WAYLAND_DISPLAY"] = "wayland-0"
                env["XDG_RUNTIME_DIR"] = os.path.dirname(wd)
        # OpenCV ships its own Qt plugins which are incompatible with system Qt
        # used by Gazebo/RViz2. Explicitly override Qt plugin paths to system only.
        # cv2 C extension may call putenv() which modifies C-level env invisibly to
        # Python's os.environ dict, but would be inherited by subprocesses.
        system_qt_plugins = "/usr/lib/x86_64-linux-gnu/qt5/plugins"
        if "QT_PLUGIN_PATH" in env:
            paths = env["QT_PLUGIN_PATH"].split(":")
            paths = [p for p in paths if "cv2" not in p and "site-packages" not in p]
            if system_qt_plugins not in paths:
                paths.insert(0, system_qt_plugins)
            env["QT_PLUGIN_PATH"] = ":".join(paths)
        else:
            env["QT_PLUGIN_PATH"] = system_qt_plugins
        # Force platform plugin path to system-only (overrides any cv2 C-level putenv)
        env["QT_QPA_PLATFORM_PLUGIN_PATH"] = f"{system_qt_plugins}/platforms"
        # Prevent cv2's Qt libs from being loaded instead of system Qt libs
        if "LD_LIBRARY_PATH" in env:
            ld_paths = env["LD_LIBRARY_PATH"].split(":")
            ld_paths = [p for p in ld_paths if "cv2" not in p and "site-packages" not in p]
            env["LD_LIBRARY_PATH"] = ":".join(ld_paths)
        return env

    def _build_shell_command(self, command: str) -> str:
        """Wrap command with workspace sourcing."""
        setup_bash = self._workspace_path / "install" / "setup.bash"
        ros2_setup = f"/opt/ros/{self._ros2_distro}/setup.bash"

        if setup_bash.exists():
            return (
                f"source {ros2_setup} && "
                f"source {setup_bash} && "
                f"{command}"
            )
        else:
            logger.warning(
                f"Workspace setup not found at {setup_bash} — "
                "sourcing base ROS2 distro only."
            )
            return f"source {ros2_setup} && {command}"


    async def launch(
        self,
        role: str,
        command: str,
        readiness_signal: Optional[str],
        timeout: Optional[float] = None,
    ) -> ManagedProcess:
        """Launch a subprocess and wait for its readiness signal.

        If readiness_signal is None, the process is launched and the method
        returns after a short grace period (fire-and-continue mode).
        """
        if timeout is None:
            timeout = settings.readiness_timeout_sec

        managed = ManagedProcess(role=role, command=command, state="starting")
        self._processes[role] = managed

        shell_cmd = self._build_shell_command(command)
        env = self._build_env()
        logger.info(f"[{role}] Launching: {command}")
        logger.info(f"[{role}] DISPLAY={env.get('DISPLAY','<unset>')} WAYLAND_DISPLAY={env.get('WAYLAND_DISPLAY','<unset>')}")

        # Tee stderr to a log file for post-mortem debugging
        log_path = f"/tmp/roboplatform_{role}.log"
        shell_cmd_with_log = f"({shell_cmd}) 2>&1 | tee {log_path}"

        proc = await asyncio.create_subprocess_exec(
            "/bin/bash", "-c", shell_cmd_with_log,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
            env=env,
            preexec_fn=os.setsid,
        )

        managed.process = proc
        managed.pid = proc.pid
        managed.state = "starting"

        if readiness_signal is None:
            # Fire-and-continue: wait briefly to catch immediate crashes,
            # then move on regardless so the next step can start.
            _GRACE_SEC = 3.0
            logger.info(f"[{role}] No readiness signal — continuing after {_GRACE_SEC}s grace period")
            await asyncio.sleep(_GRACE_SEC)
            if proc.returncode is not None:
                if proc.returncode == 0:
                    # Process completed its job successfully (short-lived node)
                    managed.state = "ready"
                    logger.info(f"[{role}] Exited cleanly (exit 0) — treating as ready")
                else:
                    managed.state = "crashed"
                    logger.error(f"[{role}] Process exited immediately (exit {proc.returncode})")
            else:
                managed.state = "ready"
                logger.info(f"[{role}] Ready (fire-and-continue)")
        else:
            # Wait for readiness signal in combined stdout+stderr
            ready = await self._wait_for_readiness(managed, readiness_signal, timeout)
            if ready:
                managed.state = "ready"
                logger.info(f"[{role}] Ready (signal: '{readiness_signal}')")
            else:
                managed.state = "crashed"
                logger.error(f"[{role}] Failed to reach readiness within {timeout}s")

        # Start background log reader (stderr merged into stdout)
        asyncio.create_task(self._read_stream(managed, "stdout", proc.stdout))

        return managed

    async def _wait_for_readiness(
        self, managed: ManagedProcess, signal: str, timeout: float
    ) -> bool:
        """Read stdout until readiness signal or timeout."""
        async def _read_until_signal():
            while True:
                if managed.process.stdout is None:
                    return False
                line_bytes = await managed.process.stdout.readline()
                if not line_bytes:
                    # Process exited
                    return False
                line = line_bytes.decode("utf-8", errors="replace").rstrip()
                line = ANSI_RE.sub("", line)
                managed.stdout_lines.append(line)
                self._emit_log(managed.role, "stdout", line)
                if signal in line:
                    return True

        try:
            return await asyncio.wait_for(_read_until_signal(), timeout=timeout)
        except asyncio.TimeoutError:
            return False

    async def _read_stream(
        self, managed: ManagedProcess, stream_name: str, stream
    ):
        """Continuously read a process stream after readiness."""
        if stream is None:
            return
        try:
            async for line_bytes in stream:
                line = line_bytes.decode("utf-8", errors="replace").rstrip()
                line = ANSI_RE.sub("", line)
                if stream_name == "stdout":
                    managed.stdout_lines.append(line)
                else:
                    managed.stderr_lines.append(line)
                self._emit_log(managed.role, stream_name, line)
        except Exception:
            pass

    def _emit_log(self, role: str, stream: str, line: str):
        for cb in self._log_callbacks:
            try:
                cb(role, stream, line)
            except Exception:
                pass

    async def stop(self, role: str) -> None:
        """Stop a single managed process by role."""
        managed = self._processes.get(role)
        if not managed or not managed.process:
            return

        managed.state = "stopped"
        proc = managed.process

        if proc.returncode is not None:
            return  # Already exited

        pgid = None
        try:
            pgid = os.getpgid(proc.pid)
        except ProcessLookupError:
            return

        # Send SIGINT to process group
        try:
            os.killpg(pgid, signal.SIGINT)
        except ProcessLookupError:
            return

        # Wait for graceful shutdown
        try:
            await asyncio.wait_for(proc.wait(), timeout=settings.shutdown_timeout_sec)
        except asyncio.TimeoutError:
            # Force kill the process group
            logger.warning(f"[{role}] SIGKILL after {settings.shutdown_timeout_sec}s timeout")
            try:
                os.killpg(pgid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            await proc.wait()

        # Also kill any orphaned child processes (e.g. Gazebo server)
        await self._kill_orphaned_children(proc.pid)

        logger.info(f"[{role}] Stopped (exit code: {proc.returncode})")

    async def _kill_orphaned_children(self, parent_pid: int) -> None:
        """Kill any remaining child processes that escaped the process group."""
        try:
            result = await asyncio.create_subprocess_exec(
                "pkill", "-9", "-P", str(parent_pid),
                stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL,
            )
            await result.wait()
        except Exception:
            pass

    async def collect_all_pids(self) -> set[int]:
        """Return the set of all PIDs managed by this ProcessManager.

        Includes the top-level managed process PIDs and all their descendant
        processes (found via ``pgrep -P``). Used to build the *protected_pids*
        set so that another session's cleanup doesn't kill these processes.
        """
        pids: set[int] = set()
        for mp in self._processes.values():
            if mp.pid and mp.process and mp.process.returncode is None:
                pids.add(mp.pid)
        for ep in self._ephemeral_processes:
            if ep.returncode is None:
                pids.add(ep.pid)

        # Expand to include all descendants of every collected PID
        expanded: set[int] = set(pids)
        frontier = list(pids)
        while frontier:
            parent = frontier.pop()
            try:
                proc = await asyncio.create_subprocess_exec(
                    "pgrep", "-P", str(parent),
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.DEVNULL,
                )
                stdout, _ = await asyncio.wait_for(proc.communicate(), timeout=2.0)
                for line in stdout.decode().strip().splitlines():
                    line = line.strip()
                    if line.isdigit():
                        child = int(line)
                        if child not in expanded:
                            expanded.add(child)
                            frontier.append(child)
            except Exception:
                pass
        return expanded

    async def stop_all(self, protected_pids: Optional[set[int]] = None) -> None:
        """Stop all managed processes in reverse launch order.

        Args:
            protected_pids: PIDs (and their descendants) that must NOT be killed.
                            Used when Julie's dedicated session is running alongside
                            the project being stopped.
        """
        roles = list(reversed(self._processes.keys()))
        for role in roles:
            await self.stop(role)
        self._processes.clear()
        # Kill any active ephemeral/workflow processes
        await self._stop_ephemeral_processes()
        # Kill any surviving ROS2 nodes that may outlive the launch process
        await self._kill_stale_ros2_nodes(protected_pids=protected_pids)

    async def _stop_ephemeral_processes(self) -> None:
        """Stop all tracked ephemeral/workflow processes."""
        for proc in list(self._ephemeral_processes):
            if proc.returncode is None:
                try:
                    pgid = os.getpgid(proc.pid)
                    logger.info(f"Killing ephemeral process group pgid {pgid} (parent pid {proc.pid})")
                    os.killpg(pgid, signal.SIGKILL)
                except Exception as e:
                    logger.debug(f"Failed to killpg for ephemeral process {proc.pid}: {e}")
                    try:
                        proc.kill()
                    except Exception:
                        pass
                try:
                    await asyncio.wait_for(proc.wait(), timeout=1.0)
                except Exception:
                    pass
        self._ephemeral_processes.clear()

    async def _kill_stale_ros2_nodes(
        self, protected_pids: Optional[set[int]] = None
    ) -> None:
        """Kill common ROS2 nodes that may survive a ros2 launch stop.

        When another session (e.g. Julie's voice assistant) is running alongside,
        its PIDs are passed as *protected_pids* so they are not collateral-killed
        by the broad pattern matches (e.g. "jaka" would otherwise hit Julie's
        jaka_base_static_tf publisher).
        """
        stale_patterns = [
            "move_group",
            "robot_state_publisher",
            "ign gazebo",
            "gz_sim",
            "gzserver",
            "rviz2",
            "ros2_control_node",
            "controller_manager",
            "color_detector",
            "foxglove_bridge",
            "jaka",
            "onrobot",
            "iit_logo",
            "safety_camera",
            "spawner",
            "ros2 launch",
            "ros2 service",
            "moveit_server",
        ]
        safe = protected_pids or set()
        for pattern in stale_patterns:
            try:
                if not safe:
                    # Fast path — no protected PIDs, use pkill directly
                    proc = await asyncio.create_subprocess_exec(
                        "pkill", "-9", "-f", pattern,
                        stdout=asyncio.subprocess.DEVNULL,
                        stderr=asyncio.subprocess.DEVNULL,
                    )
                    await asyncio.wait_for(proc.wait(), timeout=2.0)
                else:
                    # Find matching PIDs first, then kill only the unprotected ones
                    proc = await asyncio.create_subprocess_exec(
                        "pgrep", "-f", pattern,
                        stdout=asyncio.subprocess.PIPE,
                        stderr=asyncio.subprocess.DEVNULL,
                    )
                    stdout, _ = await asyncio.wait_for(proc.communicate(), timeout=2.0)
                    pids = set()
                    for line in stdout.decode().strip().splitlines():
                        line = line.strip()
                        if line.isdigit():
                            pids.add(int(line))
                    to_kill = pids - safe
                    for pid in to_kill:
                        try:
                            os.kill(pid, signal.SIGKILL)
                        except ProcessLookupError:
                            pass
                        except PermissionError:
                            pass
            except Exception:
                pass
        logger.info(
            f"Stale ROS2 nodes cleaned up"
            f"{f' (protected {len(safe)} PIDs)' if safe else ''}"
        )

    def is_any_running(self) -> bool:
        return any(
            p.state in ("starting", "ready")
            for p in self._processes.values()
        )
