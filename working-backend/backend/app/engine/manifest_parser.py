"""Manifest parser — loads and validates roboplatform.yaml files."""

from pathlib import Path

import yaml
from pydantic import ValidationError

from app.models.project import Manifest


class ManifestError(Exception):
    pass


def load_manifest(manifest_path: Path) -> Manifest:
    """Load and validate a roboplatform.yaml manifest file."""
    if not manifest_path.exists():
        raise ManifestError(f"Manifest not found: {manifest_path}")

    try:
        with open(manifest_path, "r") as f:
            raw = yaml.safe_load(f)
    except yaml.YAMLError as e:
        raise ManifestError(f"Invalid YAML in manifest: {e}")

    if raw is None:
        raise ManifestError("Manifest file is empty")

    try:
        manifest = Manifest.model_validate(raw)
    except ValidationError as e:
        raise ManifestError(f"Manifest schema validation failed:\n{e}")

    return manifest


def validate_manifest(manifest: Manifest) -> list[str]:
    """Run additional semantic validation beyond schema checks.

    Returns a list of warnings (empty = valid).
    """
    warnings = []

    # Check launch sequences have at least one step
    if not manifest.launch_sequence.simulation:
        warnings.append("No simulation launch steps defined")
    if not manifest.launch_sequence.real:
        warnings.append("No real-mode launch steps defined")

    for mode_name, steps in (
        ("simulation", manifest.launch_sequence.simulation),
        ("real", manifest.launch_sequence.real),
    ):
        roles = [s.role for s in steps]
        if len(roles) != len(set(roles)):
            warnings.append(f"Duplicate launch roles detected in {mode_name} sequence")
        for step in steps:
            if step.readiness_signal is not None and not step.readiness_signal.strip():
                warnings.append(f"Launch step '{step.role}' has an empty readiness signal")

    # Check workspace path uses expandable format
    ws_path = manifest.workspace.ros2_path
    if not ws_path.startswith("~") and not ws_path.startswith("/"):
        warnings.append(f"Workspace path '{ws_path}' is not absolute or ~-prefixed")

    # Check hardware entries have unique IDs
    hw_ids = [h.id for h in manifest.hardware]
    if len(hw_ids) != len(set(hw_ids)):
        warnings.append("Duplicate hardware IDs detected")

    if manifest.launch_sequence.real and manifest.safety.requires_real_mode_confirmation is False:
        warnings.append("Real mode can start without explicit operator confirmation")

    if manifest.workflow_buttons:
        labels = [b.label.lower() for b in manifest.workflow_buttons]
        if len(labels) != len(set(labels)):
            warnings.append("Duplicate workflow button labels detected")
        valid_modes = {"simulation", "real"}
        for button in manifest.workflow_buttons:
            invalid_modes = set(button.allowed_modes) - valid_modes
            if invalid_modes:
                warnings.append(
                    f"Workflow '{button.label}' has invalid allowed_modes: {sorted(invalid_modes)}"
                )

    # Check topics have valid display_type
    valid_display_types = {
        "joint_telemetry", "camera_feed", "point_cloud",
        "status_flags", "tool_position", "node_graph", "custom"
    }
    for t in manifest.topics:
        if t.display_type not in valid_display_types:
            warnings.append(f"Unknown display_type '{t.display_type}' for topic {t.topic}")

    return warnings
