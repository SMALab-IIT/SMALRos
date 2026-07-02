"""Runtime service — manages the active runtime session."""

from __future__ import annotations

import logging
from typing import Optional

from app.engine.runtime_session import RuntimeSession
from app.models.project import ProjectStatus
from app.models.runtime import RuntimeCommand, RuntimeMode, RuntimeState, RuntimeStatus
from app.services.project_registry import registry

logger = logging.getLogger(__name__)


class RuntimeService:
    """Manages the single active runtime session (V1: one project at a time)."""

    def __init__(self):
        self._active_session: Optional[RuntimeSession] = None

    @property
    def active_session(self) -> Optional[RuntimeSession]:
        return self._active_session

    async def start_project(
        self,
        project_id: str,
        mode: RuntimeMode,
        confirmed_real_mode: bool = False,
    ) -> RuntimeStatus:
        """Start a project. Fails if another project is already running."""
        # Check if something is already running
        if self._active_session and self._active_session.state not in (
            RuntimeState.IDLE, RuntimeState.ERROR
        ):
            raise RuntimeError(
                f"Project '{self._active_session.project_id}' is already running. "
                "Stop it before starting another."
            )

        # Get manifest
        manifest = registry.get_manifest(project_id)
        if not manifest:
            raise ValueError(f"Project '{project_id}' not found in registry")

        if (
            mode == RuntimeMode.REAL
            and manifest.safety.requires_real_mode_confirmation
            and not confirmed_real_mode
        ):
            raise RuntimeError("REAL mode requires explicit operator confirmation")

        # Create session
        self._active_session = RuntimeSession(project_id, manifest)

        # Update registry status
        registry.set_status(project_id, ProjectStatus.STARTING)

        # Stop global bridge to avoid port conflict
        try:
            from app.services.simulation_service import simulation_service
            await simulation_service.stop()
        except Exception as e:
            logger.warning(f"Failed to stop global simulation bridge: {e}")

        # Reset telemetry state cache
        try:
            from app.routers.ws import reset_telemetry_state
            reset_telemetry_state()
        except Exception as e:
            logger.warning(f"Failed to reset telemetry state: {e}")

        # Start
        status = await self._active_session.start(mode)

        # Update registry based on result
        if status.state == RuntimeState.RUNNING:
            registry.set_status(project_id, ProjectStatus.RUNNING)
            if self._active_session.started_at:
                registry.set_last_run(project_id, self._active_session.started_at)
        elif status.state == RuntimeState.ERROR:
            registry.set_status(project_id, ProjectStatus.ERROR)
            # Process(es) crashed during launch — session already cleaned up its processes.
            # Restart the global Foxglove bridge so clients aren't left with a permanently
            # unavailable proxy (bridge was stopped above before the session started).
            try:
                from app.services.simulation_service import simulation_service
                await simulation_service.start()
            except Exception as e:
                logger.warning(f"Failed to restart global simulation bridge after launch error: {e}")
        elif status.state == RuntimeState.IDLE:
            # Session stopped itself during launch (e.g. immediate process exit).
            # Restart bridge in this case too.
            try:
                from app.services.simulation_service import simulation_service
                await simulation_service.start()
            except Exception as e:
                logger.warning(f"Failed to restart global simulation bridge after idle return: {e}")

        return status

    async def stop_project(self, project_id: str) -> RuntimeStatus:
        """Stop the active project."""
        if not self._active_session:
            logger.info(f"Stop requested for '{project_id}' but no session was active. Returning idle status.")
            return RuntimeStatus(
                project_id=project_id,
                mode=RuntimeMode.SIMULATION,
                state=RuntimeState.IDLE,
                safety_state=SafetyState.NORMAL,
                processes=[],
                error_message=None,
                started_at=None,
                bridge_status=None,
            )

        actual_project_id = self._active_session.project_id
        if actual_project_id != project_id:
            logger.warning(
                f"Stop requested for '{project_id}' but active project is '{actual_project_id}'. "
                f"Stopping '{actual_project_id}' gracefully."
            )

        registry.set_status(actual_project_id, ProjectStatus.STOPPING)
        status = await self._active_session.stop()

        # Reset telemetry state cache
        try:
            from app.routers.ws import reset_telemetry_state
            reset_telemetry_state()
        except Exception as e:
            logger.warning(f"Failed to reset telemetry state: {e}")

        # Restart global bridge
        try:
            from app.services.simulation_service import simulation_service
            await simulation_service.start()
        except Exception as e:
            logger.warning(f"Failed to start global simulation bridge: {e}")

        registry.set_status(actual_project_id, ProjectStatus.IDLE)

        return status

    async def execute_command(
        self, command: RuntimeCommand, project_id: Optional[str] = None
    ) -> RuntimeStatus:
        """Execute a platform-level runtime command."""
        if command == RuntimeCommand.EMERGENCY_HALT:
            if not self._active_session:
                raise ValueError("No active runtime session")
            return await self._active_session.emergency_halt()

        if command in (RuntimeCommand.SHUTDOWN_RUNTIME, RuntimeCommand.KILL_SIMULATION):
            if not project_id and self._active_session:
                project_id = self._active_session.project_id
            if not project_id:
                raise ValueError("No project_id supplied and no active runtime session")
            return await self.stop_project(project_id)

        if command == RuntimeCommand.RESTART_RUNTIME:
            if not self._active_session:
                raise ValueError("No active runtime session")
            session = self._active_session
            restart_project_id = session.project_id
            restart_mode = session.mode or RuntimeMode.SIMULATION
            await self.stop_project(restart_project_id)
            return await self.start_project(
                restart_project_id,
                restart_mode,
                confirmed_real_mode=restart_mode == RuntimeMode.REAL,
            )

        raise ValueError(f"Unsupported runtime command '{command}'")

    def get_status(self) -> Optional[RuntimeStatus]:
        """Get status of the active session."""
        if not self._active_session:
            return None
        status = self._active_session.get_status()
        try:
            from app.services.simulation_service import simulation_service
            status.bridge_status = simulation_service.bridge_status
        except Exception:
            pass
        return status

    def get_logs(self, count: int = 100) -> list[dict]:
        """Get recent logs from active session."""
        if not self._active_session:
            return []
        return self._active_session.get_recent_logs(count)


# Singleton
runtime_service = RuntimeService()
