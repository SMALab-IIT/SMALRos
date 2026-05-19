from __future__ import annotations

from enum import Enum
from typing import Optional

from pydantic import BaseModel


class HardwareDevice(BaseModel):
    id: str
    ip: str
    label: str


class LaunchStep(BaseModel):
    role: str
    # Either a package-relative file path (+ optional args) OR a full command string
    file: Optional[str] = None
    args: Optional[str] = None
    command: Optional[str] = None
    readiness_signal: Optional[str] = None


class LaunchSequence(BaseModel):
    simulation: list[LaunchStep]
    real: list[LaunchStep]


class TopicDisplay(BaseModel):
    topic: str
    display_type: str
    timeout_sec: int = 5


class WorkflowButton(BaseModel):
    label: str
    action: str
    requires_running: bool = True
    allowed_modes: list[str] = ["simulation", "real"]
    # Optional string to pipe into stdin (e.g. "y" or "n" for confirmation prompts)
    stdin_input: Optional[str] = None



class SafetyConfig(BaseModel):
    requires_real_mode_confirmation: bool = True
    emergency_halt_command: Optional[str] = None


class FoxgloveConfig(BaseModel):
    enabled: bool = True
    port: int = 8765
    auto_open: bool = True


class RuntimeConfig(BaseModel):
    foxglove: FoxgloveConfig = FoxgloveConfig()


class WorkspaceConfig(BaseModel):
    ros2_path: str
    ros2_distro: str = "humble"


class ProjectInfo(BaseModel):
    name: str
    description: str = ""
    robot_model: str = ""
    end_effector: str = ""
    icon: str = ""


class Manifest(BaseModel):
    project: ProjectInfo
    workspace: WorkspaceConfig
    hardware: list[HardwareDevice] = []
    launch_sequence: LaunchSequence
    runtime: RuntimeConfig = RuntimeConfig()
    safety: SafetyConfig = SafetyConfig()
    topics: list[TopicDisplay] = []
    workflow_buttons: list[WorkflowButton] = []


class ProjectStatus(str, Enum):
    IDLE = "idle"
    STARTING = "starting"
    RUNNING = "running"
    STOPPING = "stopping"
    ERROR = "error"


class ProjectSummary(BaseModel):
    id: str
    name: str
    robot_model: str
    end_effector: str
    status: ProjectStatus = ProjectStatus.IDLE
    last_run: Optional[str] = None
    mode: Optional[str] = None
