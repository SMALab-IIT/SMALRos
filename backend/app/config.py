from pathlib import Path
from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    app_name: str = "RoboPlatform"
    debug: bool = True
    host: str = "0.0.0.0"
    port: int = 8000

    # Paths
    projects_dir: Path = Path.home() / "roboplatform" / "projects"
    manifests_dir: Path = Path(__file__).parent.parent.parent / "manifests"

    # Runtime
    shutdown_timeout_sec: int = 5
    max_restart_attempts: int = 3
    readiness_timeout_sec: int = 120

    # Hardware
    ping_timeout_sec: int = 2

    # Gazebo Fortress + ROS 2 Humble — Foxglove Bridge viewer
    #
    # ROBO_GAZEBO_HOST  : IP/hostname of this Ubuntu machine reachable from the browser
    # ROBO_GAZEBO_PORT  : Foxglove Bridge WebSocket port (default 8765)
    # ROBO_ROS2_DISTRO  : ROS 2 distribution name (default "humble")
    # ROBO_BRIDGE_ENABLED : set to false to disable auto-start (default true)
    #
    # The bridge is started automatically on backend startup.
    # No manual ros2 launch commands are needed.
    # Foxglove Bridge port (default 8765 for ros-humble-foxglove-bridge)
    # The ws:// URL sent to the browser is built automatically from the
    # browser's own request hostname, so no IP config is needed.
    gazebo_port: int = 8765
    ros2_distro: str = "humble"
    bridge_enabled: bool = True

    # Voice commands — local faster-whisper speech-to-text
    voice_model_size: str = "base"
    voice_model_device: str = "auto"

    # Voice commands — mic capture + TTS playback on the backend PC's own
    # hardware (mic/speaker mounted near the robot, not the tablet)
    voice_input_device_name: str = "EMEET"
    voice_output_device_name: str = "EMEET"
    voice_max_recording_sec: float = 30.0

    class Config:
        env_prefix = "ROBO_"
