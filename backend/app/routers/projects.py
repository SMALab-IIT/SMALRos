"""Project CRUD endpoints."""

from pathlib import Path

from fastapi import APIRouter, HTTPException
from pydantic import BaseModel

from app.engine.manifest_parser import ManifestError
from app.models.project import ProjectSummary
from app.services.project_registry import registry

router = APIRouter()


class RegisterRequest(BaseModel):
    project_id: str
    manifest_path: str  # Absolute or ~-prefixed path to roboplatform.yaml


class RegisterResponse(BaseModel):
    project: ProjectSummary
    warnings: list[str] = []


@router.get("", response_model=list[ProjectSummary])
async def list_projects():
    """List all registered projects."""
    return registry.list_projects()


@router.get("/{project_id}", response_model=ProjectSummary)
async def get_project(project_id: str):
    """Get a single project's details."""
    project = registry.get_project(project_id)
    if not project:
        raise HTTPException(status_code=404, detail=f"Project '{project_id}' not found")
    return project


@router.post("/register", response_model=RegisterResponse)
async def register_project(req: RegisterRequest):
    """Register a new project from its manifest file."""
    manifest_path = Path(req.manifest_path).expanduser()

    try:
        manifest, warnings = registry.register(req.project_id, manifest_path)
    except ManifestError as e:
        raise HTTPException(status_code=400, detail=str(e))

    project = registry.get_project(req.project_id)
    return RegisterResponse(project=project, warnings=warnings)


@router.delete("/{project_id}")
async def delete_project(project_id: str):
    """Remove a registered project."""
    success = registry.unregister(project_id)
    if not success:
        raise HTTPException(
            status_code=400,
            detail=f"Cannot delete '{project_id}' — not found or currently running"
        )
    return {"status": "deleted", "project_id": project_id}


@router.get("/{project_id}/manifest")
async def get_project_manifest(project_id: str):
    """Return the parsed manifest for a project (workflow buttons, topics, etc.)."""
    manifest = registry.get_manifest(project_id)
    if not manifest:
        raise HTTPException(status_code=404, detail=f"Project '{project_id}' not found")
    return manifest.model_dump()
