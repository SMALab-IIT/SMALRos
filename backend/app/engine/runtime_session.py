"""Runtime Session — state machine managing a single project's execution lifecycle."""

from __future__ import annotations

import asyncio
import logging
import os
import signal
from datetime import datetime, timezone
from typing import Optional

from app.config import Settings
from app.engine.hardware_checker import check_all_hardware, format_hardware_error
from app.engine.manifest_parser import load_manifest, ManifestError
from app.engine.process_manager import ProcessManager
from app.models.project import Manifest, ProjectStatus
from app.models.runtime import RuntimeMode, RuntimeState, SafetyState, ProcessInfo, RuntimeStatus

logger = logging.getLogger(__name__)
settings = Settings()


class RuntimeSession:
    """Manages the full lifecycle of a single project run."""

    def __init__(self, project_id: str, manifest: Manifest):
        self.project_id = project_id
        self.manifest = manifest
        self.mode: Optional[RuntimeMode] = None
        self.state: RuntimeState = RuntimeState.IDLE
        self.safety_state: SafetyState = SafetyState.NORMAL
        self.error_message: Optional[str] = None
        self.started_at: Optional[str] = None
        self._process_manager: Optional[ProcessManager] = None
        self._log_buffer: list[dict] = []

    def _on_log(self, role: str, stream: str, line: str):
        """Capture log lines from subprocesses and broadcast to WebSocket clients."""
        entry = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "role": role,
            "stream": stream,
            "line": line,
        }
        self._log_buffer.append(entry)
        # Keep buffer bounded
        if len(self._log_buffer) > 5000:
            self._log_buffer = self._log_buffer[-3000:]

        # Broadcast to WebSocket clients (fire and forget)
        try:
            from app.routers.ws import log_broadcaster
            import asyncio
            loop = asyncio.get_event_loop()
            if loop.is_running():
                loop.create_task(log_broadcaster.broadcast(entry))
        except Exception:
            pass

    async def start(
        self, mode: RuntimeMode, protected_pids: Optional[set[int]] = None
    ) -> RuntimeStatus:
        """Start the project in the given mode."""
        if self.state not in (RuntimeState.IDLE, RuntimeState.ERROR):
            return self.get_status()

        self.mode = mode
        self.state = RuntimeState.STARTING
        self.safety_state = SafetyState.NORMAL
        self.error_message = None
        self.started_at = datetime.now(timezone.utc).isoformat()

        # Hardware validation for real mode
        if mode == RuntimeMode.REAL and self.manifest.hardware:
            results = await check_all_hardware(self.manifest.hardware)
            error = format_hardware_error(results)
            if error:
                self.state = RuntimeState.ERROR
                self.error_message = error
                return self.get_status()

        # Initialize process manager
        self._process_manager = ProcessManager(
            workspace_path=self.manifest.workspace.ros2_path,
            ros2_distro=self.manifest.workspace.ros2_distro,
        )
        self._process_manager.on_log(self._on_log)

        # Kill any stale ROS2 nodes from a previous session before launching
        logger.info(f"Project '{self.project_id}' cleaning stale ROS2 nodes before launch...")
        await self._process_manager._kill_stale_ros2_nodes(protected_pids=protected_pids)

        # Get launch sequence for the selected mode
        raw_steps = (
            self.manifest.launch_sequence.simulation
            if mode == RuntimeMode.SIMULATION
            else self.manifest.launch_sequence.real
        )
        steps = []
        for step in raw_steps:
            is_foxglove = (
                step.role in ("foxglove", "foxglove_bridge")
                or (step.file and "foxglove_bridge" in step.file)
            )
            if not is_foxglove:
                steps.append(step)

        # Automatically inject Foxglove Bridge for SIMULATION mode only.
        # In real mode the global SimulationService already owns port 8765 and
        # is restarted around the project lifecycle — a second bridge would collide.
        if settings.bridge_enabled and mode == RuntimeMode.SIMULATION:
            from app.models.project import LaunchStep
            steps.append(
                LaunchStep(
                    role="foxglove_bridge",
                    file="foxglove_bridge/foxglove_bridge_launch.xml",
                    args=f"port:={settings.gazebo_port} address:=0.0.0.0 min_qos_depth:=1 max_qos_depth:=25 include_hidden:=true send_buffer_limit:=50000000 use_sim_time:=true",
                    readiness_signal="Server listening on port"
                )
            )

        # Execute launch sequence
        try:
            for step in steps:
                # Use raw command if provided, otherwise derive from file + args
                if step.command:
                    command = step.command
                else:
                    command = self._build_command(step.file, step.args)

                managed = await self._process_manager.launch(
                    role=step.role,
                    command=command,
                    readiness_signal=step.readiness_signal,
                )

                if managed.state == "crashed":
                    if mode == RuntimeMode.SIMULATION and managed.process and managed.process.returncode is None:
                        logger.warning(
                            f"Launch step '{step.role}' failed to detect readiness signal "
                            f"'{step.readiness_signal}' within timeout, but continuing since "
                            f"it is in simulation mode and the process is still running."
                        )
                        managed.state = "ready"
                    else:
                        await self.stop()
                        self.state = RuntimeState.ERROR
                        self.error_message = f"Launch failed at step '{step.role}': readiness signal not detected"
                        return self.get_status()

                # Verify process is still alive — but only for steps with a real readiness
                # signal. Fire-and-continue steps (readiness_signal=None) are allowed to exit
                # with code 0; that is their expected lifecycle (e.g. short-lived setup nodes).
                if step.readiness_signal and managed.process and managed.process.returncode is not None:
                    await self.stop()
                    self.state = RuntimeState.ERROR
                    self.error_message = f"Process '{step.role}' exited immediately after readiness signal (exit {managed.process.returncode}). Stale ROS2 nodes may be interfering."
                    logger.error(self.error_message)
                    return self.get_status()
        except Exception as e:
            logger.exception("Exception during runtime launch sequence")
            await self.stop()
            self.state = RuntimeState.ERROR
            self.error_message = f"Launch failed due to exception: {str(e)}"
            return self.get_status()

        self.state = RuntimeState.RUNNING
        logger.info(f"Project '{self.project_id}' running in {mode.value} mode")
        return self.get_status()

    def _build_command(self, file: Optional[str], args: Optional[str]) -> str:
        """Build a ros2 launch/run command from manifest step.

        Manifest file format: 'package_name/filename' e.g. 'my_robot_bringup/pick_and_place.launch.py'
        """
        if not file:
            raise ValueError("LaunchStep has neither 'command' nor 'file' defined")

        parts = file.rsplit("/", 1)
        if len(parts) == 2:
            package, filename = parts
        else:
            package, filename = file, file

        if filename.endswith(".launch.py") or filename.endswith(".launch.xml") or filename.endswith("_launch.xml"):
            cmd = f"ros2 launch {package} {filename}"
        else:
            # ros2 run — strip .py extension for executable name
            executable = filename.replace(".py", "")
            cmd = f"ros2 run {package} {executable}"

        if args:
            cmd += f" {args}"

        return cmd

    async def stop(
        self, protected_pids: Optional[set[int]] = None
    ) -> RuntimeStatus:
        """Stop all processes and reset to idle."""
        if self.state == RuntimeState.IDLE:
            return self.get_status()

        self.state = RuntimeState.STOPPING

        if self._process_manager:
            await self._process_manager.stop_all(protected_pids=protected_pids)
            self._process_manager = None

        self.state = RuntimeState.IDLE
        self.mode = None
        self.safety_state = SafetyState.NORMAL
        logger.info(f"Project '{self.project_id}' stopped")
        return self.get_status()

    async def emergency_halt(self) -> RuntimeStatus:
        """Trigger the manifest-defined emergency halt command without shutting down ROS."""
        if self.safety_state == SafetyState.EMERGENCY_HALTED:
            self.safety_state = SafetyState.NORMAL
            self.error_message = None
            logger.info("Emergency halt reset to normal")
            self._on_log("safety", "stdout", "Emergency halt reset: system restored to NORMAL safety state.")
            return self.get_status()

        self.safety_state = SafetyState.EMERGENCY_HALTED
        command = self.manifest.safety.emergency_halt_command

        if not command:
            self.error_message = (
                "Emergency halt marked in RoboPlatform, but no manifest "
                "safety.emergency_halt_command is configured."
            )
            logger.warning(self.error_message)
            self._on_log("safety", "stderr", self.error_message)
            return self.get_status()

        if not self._process_manager:
            self.error_message = "Emergency halt command unavailable: runtime is not active"
            self._on_log("safety", "stderr", self.error_message)
            return self.get_status()

        shell_cmd = self._process_manager._build_shell_command(command)
        self._on_log("safety", "stdout", f"Emergency halt requested: {command}")

        proc = await asyncio.create_subprocess_exec(
            "/bin/bash",
            "-c",
            shell_cmd,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
            env=self._process_manager._build_env(),
            preexec_fn=os.setsid,
        )
        self._process_manager.register_ephemeral_process(proc)
        try:
            try:
                stdout, stderr = await asyncio.wait_for(proc.communicate(), timeout=5.0)
            except asyncio.TimeoutError:
                try:
                    pgid = os.getpgid(proc.pid)
                    logger.warning(f"Emergency halt command timed out; killing process group pgid {pgid}")
                    os.killpg(pgid, signal.SIGKILL)
                except Exception as e:
                    logger.debug(f"Failed to killpg for emergency halt process {proc.pid}: {e}")
                    try:
                        proc.kill()
                    except Exception:
                        pass
                stdout, stderr = await proc.communicate()
                timeout_msg = "Emergency halt command timed out after 5.0 seconds"
                logger.warning(timeout_msg)
                self._on_log("safety", "stderr", timeout_msg)
        finally:
            self._process_manager.unregister_ephemeral_process(proc)

        for line in stdout.decode("utf-8", errors="replace").splitlines():
            self._on_log("safety", "stdout", line)
        for line in stderr.decode("utf-8", errors="replace").splitlines():
            self._on_log("safety", "stderr", line)

        if proc.returncode is None or proc.returncode != 0:
            self.error_message = f"Emergency halt command failed or timed out with exit {proc.returncode}"
            self._on_log("safety", "stderr", self.error_message)


        return self.get_status()

    def get_status(self) -> RuntimeStatus:
        """Get current runtime status."""
        processes = []
        if self._process_manager:
            for role, mp in self._process_manager.processes.items():
                processes.append(ProcessInfo(
                    role=role,
                    pid=mp.pid,
                    state=mp.state,
                    restart_count=mp.restart_count,
                ))

        return RuntimeStatus(
            project_id=self.project_id,
            mode=self.mode or RuntimeMode.SIMULATION,
            state=self.state,
            safety_state=self.safety_state,
            processes=processes,
            error_message=self.error_message,
            started_at=self.started_at,
        )

    def get_recent_logs(self, count: int = 100) -> list[dict]:
        """Return recent log entries."""
        return self._log_buffer[-count:]
