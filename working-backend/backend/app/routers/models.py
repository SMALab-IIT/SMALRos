"""Router for managing 3D robot and gripper model meshes."""

from __future__ import annotations

import logging
from pathlib import Path
from fastapi import APIRouter, UploadFile, File, Form, HTTPException
from pydantic import BaseModel

logger = logging.getLogger(__name__)
router = APIRouter()

# Data directory for dynamic models (will be created automatically if missing)
DATA_DIR = Path(__file__).parent.parent.parent / "data" / "models"


class ModelInfo(BaseModel):
    category: str  # "robot" or "gripper"
    name: str      # clean model identifier, e.g. "jaka_zu5"
    filename: str
    url: str


@router.post("/upload")
async def upload_model(
    category: str = Form(..., description="Category: 'robot' or 'gripper'"),
    name: str = Form(..., description="Model name, e.g., 'JAKA Zu5'"),
    file: UploadFile = File(...)
):
    """Upload a 3D model (GLB, GLTF, or STL) for a robot or gripper."""
    if category not in ("robot", "gripper"):
        raise HTTPException(
            status_code=400,
            detail="Category must be 'robot' or 'gripper'"
        )

    # Clean the name to prevent directory traversal
    clean_name = "".join(c for c in name if c.isalnum() or c in ("-", "_")).lower()
    if not clean_name:
        raise HTTPException(
            status_code=400,
            detail="Invalid model name"
        )

    filename = file.filename
    if not filename:
        raise HTTPException(
            status_code=400,
            detail="Filename is missing"
        )

    # Validate file extension
    ext = Path(filename).suffix.lower()
    if ext not in (".glb", ".gltf", ".stl"):
        raise HTTPException(
            status_code=400,
            detail="Only .glb, .gltf, and .stl files are supported"
        )

    # Create target directory
    target_dir = DATA_DIR / category / clean_name
    target_dir.mkdir(parents=True, exist_ok=True)
    target_path = target_dir / filename

    try:
        with open(target_path, "wb") as buffer:
            while chunk := await file.read(1024 * 1024):  # Read in chunks of 1MB
                buffer.write(chunk)
    except Exception as e:
        logger.error(f"Failed to save uploaded mesh: {e}")
        raise HTTPException(
            status_code=500,
            detail=f"Failed to write file to disk: {e}"
        )

    url = f"/static/models/{category}/{clean_name}/{filename}"
    logger.info(f"Successfully uploaded {category} model '{clean_name}': {filename}")

    return {
        "status": "success",
        "category": category,
        "name": clean_name,
        "filename": filename,
        "url": url
    }


@router.get("", response_model=list[ModelInfo])
async def list_models():
    """List all registered 3D models of robots and grippers."""
    models = []
    if not DATA_DIR.exists():
        return models

    try:
        for cat_dir in DATA_DIR.iterdir():
            if not cat_dir.is_dir() or cat_dir.name not in ("robot", "gripper"):
                continue
            for model_dir in cat_dir.iterdir():
                if not model_dir.is_dir():
                    continue
                for file_path in model_dir.iterdir():
                    if file_path.is_file() and file_path.suffix.lower() in (".glb", ".gltf", ".stl"):
                        models.append(
                            ModelInfo(
                                category=cat_dir.name,
                                name=model_dir.name,
                                filename=file_path.name,
                                url=f"/static/models/{cat_dir.name}/{model_dir.name}/{file_path.name}"
                            )
                        )
    except Exception as e:
        logger.error(f"Error listing 3D models: {e}")
        raise HTTPException(
            status_code=500,
            detail=f"Failed to scan models directory: {e}"
        )

    return models
