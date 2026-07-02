"""Router for serving static package files and dynamic robot descriptions from workspaces."""

from __future__ import annotations

import logging
import os
from pathlib import Path
from typing import Optional

from fastapi import APIRouter, HTTPException
from fastapi.responses import FileResponse

from app.services.project_registry import registry
from app.services.runtime_service import runtime_service

logger = logging.getLogger(__name__)
router = APIRouter()

# Data directory for models
DATA_DIR = Path(__file__).parent.parent.parent / "data" / "models"

# Static mapping for fallbacks
STATIC_FALLBACKS = {
    "jaka_zu5_description": DATA_DIR / "robot" / "jaka_zu5",
    "onrobot_description": DATA_DIR / "gripper" / "onrobot_2fg7",
    "jaka_description": DATA_DIR / "Julie",
    "my_robot_description": DATA_DIR / "Jarvis"
}

def resolve_package_dir(workspace_path_str: str, package_name: str) -> Optional[Path]:
    """Resolves a package directory inside a workspace path using fast paths and recursive glob fallback."""
    try:
        ws_path = Path(workspace_path_str).expanduser().resolve()
    except Exception as e:
        logger.debug(f"Failed to resolve workspace path '{workspace_path_str}': {e}")
        return None

    if not ws_path.exists() or not ws_path.is_dir():
        return None

    # Fast paths:
    # 1. ws_path / src / package_name
    # 2. ws_path / install / package_name / share / package_name
    # 3. ws_path / package_name
    fast_paths = [
        ws_path / "src" / package_name,
        ws_path / "install" / package_name / "share" / package_name,
        ws_path / package_name
    ]
    for path in fast_paths:
        if path.exists() and path.is_dir():
            return path

    # Recursive glob fallback.
    # Look inside src/ recursively if src exists
    try:
        src_path = ws_path / "src"
        if src_path.exists() and src_path.is_dir():
            for p in src_path.rglob(package_name):
                if p.is_dir() and "build/" not in str(p) and "log/" not in str(p):
                    return p

        # Search whole workspace recursively as fallback
        for p in ws_path.rglob(package_name):
            if p.is_dir() and "build/" not in str(p) and "log/" not in str(p):
                return p
    except Exception as e:
        logger.warning(f"Error globbing workspace {ws_path} for package {package_name}: {e}")

    return None


@router.get("/{package_name}/{file_path:path}")
async def get_package_file(package_name: str, file_path: str):
    """Serve files from ROS 2 workspaces or fallback models directories."""
    logger.info(f"[DEBUG] get_package_file: package_name={package_name}, file_path={file_path}")
    logger.info(f"[DEBUG] DATA_DIR={DATA_DIR}")
    logger.info(f"[DEBUG] STATIC_FALLBACKS={STATIC_FALLBACKS}")
    # 1. Search under active workspace
    active_session = runtime_service.active_session
    if active_session and active_session.manifest and active_session.manifest.workspace:
        ws_path_str = active_session.manifest.workspace.ros2_path
        package_dir = resolve_package_dir(ws_path_str, package_name)
        if package_dir:
            target_file = package_dir / file_path
            try:
                resolved_file = target_file.resolve()
                resolved_dir = package_dir.resolve()
                if resolved_file.exists() and resolved_file.is_file() and str(resolved_file).startswith(str(resolved_dir)):
                    return FileResponse(resolved_file)
            except Exception:
                pass

    # 2. Search under static fallback mapping or general models dir fallback
    if package_name in STATIC_FALLBACKS:
        package_dir = STATIC_FALLBACKS[package_name]
        target_file = package_dir / file_path
        try:
            resolved_file = target_file.resolve()
            resolved_dir = package_dir.resolve()
            if resolved_file.exists() and resolved_file.is_file() and str(resolved_file).startswith(str(resolved_dir)):
                return FileResponse(resolved_file)
        except Exception:
            pass

    # General models dir fallback: category/package_clean
    clean_package_name = package_name.replace("_description", "")
    for category in ["robot", "gripper"]:
        category_dir = DATA_DIR / category / clean_package_name
        if category_dir.exists() and category_dir.is_dir():
            target_file = category_dir / file_path
            try:
                resolved_file = target_file.resolve()
                resolved_dir = category_dir.resolve()
                if resolved_file.exists() and resolved_file.is_file() and str(resolved_file).startswith(str(resolved_dir)):
                    return FileResponse(resolved_file)
            except Exception:
                pass

    # 3. Search under other registered project workspaces
    for project in registry.list_projects():
        manifest = registry.get_manifest(project.id)
        if not manifest or not manifest.workspace:
            continue
        ws_path_str = manifest.workspace.ros2_path
        if active_session and active_session.manifest and active_session.manifest.workspace:
            if ws_path_str == active_session.manifest.workspace.ros2_path:
                continue
        package_dir = resolve_package_dir(ws_path_str, package_name)
        if package_dir:
            target_file = package_dir / file_path
            try:
                resolved_file = target_file.resolve()
                resolved_dir = package_dir.resolve()
                if resolved_file.exists() and resolved_file.is_file() and str(resolved_file).startswith(str(resolved_dir)):
                    return FileResponse(resolved_file)
            except Exception:
                pass

    # 4. Search under standard ROS 2 fallbacks (like /opt/ros/.../share)
    distro = "humble"
    if active_session and active_session.manifest and active_session.manifest.workspace:
        distro = active_session.manifest.workspace.ros2_distro or distro
    
    ros_share_dir = Path(f"/opt/ros/{distro}/share")
    if ros_share_dir.exists() and ros_share_dir.is_dir():
        package_dir = ros_share_dir / package_name
        if package_dir.exists() and package_dir.is_dir():
            target_file = package_dir / file_path
            try:
                resolved_file = target_file.resolve()
                resolved_dir = package_dir.resolve()
                if resolved_file.exists() and resolved_file.is_file() and str(resolved_file).startswith(str(resolved_dir)):
                    return FileResponse(resolved_file)
            except Exception:
                pass

    raise HTTPException(status_code=404, detail=f"File '{file_path}' in package '{package_name}' not found")
