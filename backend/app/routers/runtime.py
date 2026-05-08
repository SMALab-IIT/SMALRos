"""Runtime control endpoints — start, stop, status, logs."""

from fastapi import APIRouter, HTTPException

from app.models.runtime import RuntimeCommandRequest, RunRequest, RuntimeStatus, StopRequest
from app.services.runtime_service import runtime_service

router = APIRouter()


@router.post("/start", response_model=RuntimeStatus)
async def start_project(req: RunRequest):
    """Start a project in simulation or real mode."""
    try:
        status = await runtime_service.start_project(
            req.project_id,
            req.mode,
            confirmed_real_mode=req.confirmed_real_mode,
        )
    except ValueError as e:
        raise HTTPException(status_code=404, detail=str(e))
    except RuntimeError as e:
        raise HTTPException(status_code=409, detail=str(e))
    return status


@router.post("/command", response_model=RuntimeStatus)
async def execute_runtime_command(req: RuntimeCommandRequest):
    """Execute a platform-level runtime command."""
    try:
        status = await runtime_service.execute_command(req.command, req.project_id)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    except RuntimeError as e:
        raise HTTPException(status_code=409, detail=str(e))
    return status


@router.post("/stop", response_model=RuntimeStatus)
async def stop_project(req: StopRequest):
    """Stop the currently running project."""
    try:
        status = await runtime_service.stop_project(req.project_id)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))
    return status


@router.get("/status")
async def get_runtime_status():
    """Get status of the active runtime session."""
    status = runtime_service.get_status()
    if not status:
        return {"state": "idle", "message": "No active session"}
    return status


@router.get("/logs")
async def get_runtime_logs(count: int = 100):
    """Get recent log output from managed processes."""
    return runtime_service.get_logs(count)
