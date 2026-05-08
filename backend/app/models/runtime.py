from __future__ import annotations

from enum import Enum
from typing import Optional

from pydantic import BaseModel


class RuntimeMode(str, Enum):
    SIMULATION = "simulation"
    REAL = "real"


class RuntimeState(str, Enum):
    IDLE = "idle"
    STARTING = "starting"
    RUNNING = "running"
    STOPPING = "stopping"
    ERROR = "error"


class SafetyState(str, Enum):
    NORMAL = "normal"
    EMERGENCY_HALTED = "emergency_halted"


class RuntimeCommand(str, Enum):
    SHUTDOWN_RUNTIME = "shutdown_runtime"
    RESTART_RUNTIME = "restart_runtime"
    KILL_SIMULATION = "kill_simulation"
    EMERGENCY_HALT = "emergency_halt"


class ProcessInfo(BaseModel):
    role: str
    pid: Optional[int] = None
    state: str = "pending"
    restart_count: int = 0


class RuntimeStatus(BaseModel):
    project_id: str
    mode: RuntimeMode
    state: RuntimeState
    safety_state: SafetyState = SafetyState.NORMAL
    processes: list[ProcessInfo] = []
    error_message: Optional[str] = None
    started_at: Optional[str] = None
    bridge_status: Optional[str] = None


class RunRequest(BaseModel):
    project_id: str
    mode: RuntimeMode = RuntimeMode.SIMULATION
    confirmed_real_mode: bool = False


class StopRequest(BaseModel):
    project_id: str


class RuntimeCommandRequest(BaseModel):
    command: RuntimeCommand
    project_id: Optional[str] = None
