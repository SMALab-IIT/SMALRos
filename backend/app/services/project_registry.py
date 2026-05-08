"""Project registry — manages registered projects and their manifests."""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Optional

from app.config import Settings
from app.engine.manifest_parser import load_manifest, validate_manifest, ManifestError
from app.models.project import Manifest, ProjectSummary, ProjectStatus

logger = logging.getLogger(__name__)
settings = Settings()


class ProjectRegistry:
    """In-memory registry of registered projects."""

    def __init__(self):
        self._projects: dict[str, Manifest] = {}
        self._statuses: dict[str, ProjectStatus] = {}
        self._last_run: dict[str, Optional[str]] = {}

    def register(self, project_id: str, manifest_path: Path) -> tuple[Manifest, list[str]]:
        """Register a project from its manifest file.

        Returns (manifest, warnings).
        Raises ManifestError if invalid.
        """
        manifest = load_manifest(manifest_path)
        warnings = validate_manifest(manifest)

        self._projects[project_id] = manifest
        self._statuses[project_id] = ProjectStatus.IDLE
        self._last_run[project_id] = None

        logger.info(f"Registered project: {project_id} ({manifest.project.name})")
        return manifest, warnings

    def unregister(self, project_id: str) -> bool:
        """Remove a project. Returns False if not found or running."""
        if project_id not in self._projects:
            return False
        if self._statuses.get(project_id) == ProjectStatus.RUNNING:
            return False

        del self._projects[project_id]
        self._statuses.pop(project_id, None)
        self._last_run.pop(project_id, None)
        return True

    def get_manifest(self, project_id: str) -> Optional[Manifest]:
        return self._projects.get(project_id)

    def set_status(self, project_id: str, status: ProjectStatus):
        self._statuses[project_id] = status

    def set_last_run(self, project_id: str, timestamp: str):
        self._last_run[project_id] = timestamp

    def list_projects(self) -> list[ProjectSummary]:
        """Return summary of all registered projects."""
        summaries = []
        for pid, manifest in self._projects.items():
            summaries.append(ProjectSummary(
                id=pid,
                name=manifest.project.name,
                robot_model=manifest.project.robot_model,
                end_effector=manifest.project.end_effector,
                status=self._statuses.get(pid, ProjectStatus.IDLE),
                last_run=self._last_run.get(pid),
            ))
        return summaries

    def get_project(self, project_id: str) -> Optional[ProjectSummary]:
        manifest = self._projects.get(project_id)
        if not manifest:
            return None
        return ProjectSummary(
            id=project_id,
            name=manifest.project.name,
            robot_model=manifest.project.robot_model,
            end_effector=manifest.project.end_effector,
            status=self._statuses.get(project_id, ProjectStatus.IDLE),
            last_run=self._last_run.get(project_id),
        )


# Singleton instance
registry = ProjectRegistry()
