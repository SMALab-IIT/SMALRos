"""Workflow execution endpoints — trigger manifest-defined workflow buttons."""

import asyncio
import logging
import os
from fastapi import APIRouter, HTTPException

from app.models.runtime import RuntimeState
from app.services.runtime_service import runtime_service
from app.routers.ws import log_broadcaster

logger = logging.getLogger(__name__)
router = APIRouter()

# Track running workflow tasks
_active_workflows: dict[str, asyncio.Task] = {}


@router.post("/{action_label}/execute")
async def execute_workflow_action(action_label: str):
    """Execute a workflow action defined in the project manifest."""
    # Check both session slots (project slot AND Julie's dedicated slot)
    # and find the one whose manifest contains the requested workflow button.
    candidates = [
        s for s in (runtime_service.active_session, runtime_service.julie_session)
        if s is not None
    ]
    if not candidates:
        raise HTTPException(status_code=400, detail="No active runtime session")

    # Find the matching workflow button across all active sessions
    session = None
    button = None
    for s in candidates:
        for btn in s.manifest.workflow_buttons:
            if btn.label.lower() == action_label.lower():
                session = s
                button = btn
                break
        if button:
            break

    if not session or not button:
        available = []
        for s in candidates:
            available.extend(b.label for b in s.manifest.workflow_buttons)
        raise HTTPException(
            status_code=404,
            detail=f"Workflow '{action_label}' not found. Available: {available}"
        )

    if button.requires_running and session.state != RuntimeState.RUNNING:
        raise HTTPException(status_code=400, detail="Workflow requires a running runtime")

    if session.mode and session.mode.value not in button.allowed_modes:
        raise HTTPException(
            status_code=400,
            detail=f"Workflow '{button.label}' is not allowed in {session.mode.value} mode",
        )

    # If already running this workflow, report it
    workflow_key = button.label.lower()
    if workflow_key in _active_workflows:
        task = _active_workflows[workflow_key]
        if not task.done():
            return {"action": button.label, "status": "already_running"}

    # Launch in background so the HTTP response returns immediately
    if session._process_manager:
        shell_cmd = session._process_manager._build_shell_command(button.action)

        async def _run_workflow():
            proc = None
            try:
                await log_broadcaster.broadcast({
                    "role": "workflow",
                    "stream": "stdout",
                    "line": f"Starting workflow: {button.label}",
                })

                stdin_mode = asyncio.subprocess.PIPE if button.stdin_input else asyncio.subprocess.DEVNULL
                proc = await asyncio.create_subprocess_exec(
                    "/bin/bash", "-c", shell_cmd,
                    stdin=stdin_mode,
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE,
                    env=session._process_manager._build_env(),
                    preexec_fn=os.setsid,
                )
                session._process_manager.register_ephemeral_process(proc)

                # Pipe the configured stdin response to answer any prompts
                async def _feed_stdin():
                    if proc.stdin is None or not button.stdin_input:
                        return
                    response = (button.stdin_input.strip() + "\n").encode()
                    await log_broadcaster.broadcast({
                        "role": "workflow",
                        "stream": "stdout",
                        "line": f"[stdin] → '{button.stdin_input.strip()}'",
                    })
                    try:
                        while proc.returncode is None:
                            proc.stdin.write(response)
                            await proc.stdin.drain()
                            await asyncio.sleep(0.5)
                    except Exception:
                        pass

                async def _stream(stream: asyncio.StreamReader, stream_name: str) -> None:
                    while True:
                        line_bytes = await stream.readline()
                        if not line_bytes:
                            break
                        line = line_bytes.decode("utf-8", errors="replace").rstrip()
                        if line:
                            await log_broadcaster.broadcast({
                                "role": "workflow",
                                "stream": stream_name,
                                "line": line,
                            })

                tasks = [
                    asyncio.create_task(_stream(proc.stdout, "stdout")),
                    asyncio.create_task(_stream(proc.stderr, "stderr")),
                ]
                if button.stdin_input:
                    tasks.append(asyncio.create_task(_feed_stdin()))

                await asyncio.gather(*tasks)
                exit_code = await proc.wait()

                if exit_code == 0:
                    await log_broadcaster.broadcast(
                        {"role": "workflow", "stream": "stdout", "line": f"{button.label} completed successfully"}
                    )
                else:
                    await log_broadcaster.broadcast(
                        {"role": "workflow", "stream": "stderr", "line": f"{button.label} failed (exit {exit_code})"}
                    )
            except Exception as e:
                await log_broadcaster.broadcast({"role": "workflow", "stream": "stderr", "line": f"{button.label} error: {e}"})
            finally:
                if proc and session._process_manager:
                    session._process_manager.unregister_ephemeral_process(proc)
                _active_workflows.pop(workflow_key, None)

        task = asyncio.create_task(_run_workflow())
        _active_workflows[workflow_key] = task

        return {
            "action": button.label,
            "command": button.action,
            "status": "started",
            "exit_code": 0,
        }

    raise HTTPException(status_code=500, detail="Process manager not available")


from pydantic import BaseModel
from typing import Optional

class LegacyWorkflowRequest(BaseModel):
    action: Optional[str] = None
    label: Optional[str] = None
    action_label: Optional[str] = None
    workflow: Optional[str] = None

@router.post("/execute")
async def execute_workflow_action_legacy(req: LegacyWorkflowRequest):
    """Legacy compatibility endpoint for workflow execution."""
    label = req.action_label or req.label or req.action or req.workflow
    if not label:
        raise HTTPException(status_code=400, detail="Workflow label not specified in request body")
    return await execute_workflow_action(label)

