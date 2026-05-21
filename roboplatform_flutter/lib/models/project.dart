// lib/models/project.dart

enum ProjectStatus {
  idle,
  starting,
  running,
  stopping,
  error;

  static ProjectStatus fromString(String status) {
    switch (status.toLowerCase()) {
      case 'starting':
        return ProjectStatus.starting;
      case 'running':
        return ProjectStatus.running;
      case 'stopping':
        return ProjectStatus.stopping;
      case 'error':
        return ProjectStatus.error;
      case 'idle':
      default:
        return ProjectStatus.idle;
    }
  }
}

class ProjectSummary {
  final String id;
  final String name;
  final String robotModel;
  final String endEffector;
  final ProjectStatus status;
  final String? lastRun;
  final String? mode;

  ProjectSummary({
    required this.id,
    required this.name,
    required this.robotModel,
    required this.endEffector,
    required this.status,
    this.lastRun,
    this.mode,
  });

  factory ProjectSummary.fromJson(Map<String, dynamic> json) {
    return ProjectSummary(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      robotModel: json['robot_model'] ?? '',
      endEffector: json['end_effector'] ?? '',
      status: ProjectStatus.fromString(json['status'] ?? 'idle'),
      lastRun: json['last_run'],
      mode: json['mode'],
    );
  }
}

class ProjectInfo {
  final String name;
  final String description;
  final String robotModel;
  final String endEffector;
  final String icon;

  ProjectInfo({
    required this.name,
    required this.description,
    required this.robotModel,
    required this.endEffector,
    required this.icon,
  });

  factory ProjectInfo.fromJson(Map<String, dynamic> json) {
    return ProjectInfo(
      name: json['name'] ?? '',
      description: json['description'] ?? '',
      robotModel: json['robot_model'] ?? '',
      endEffector: json['end_effector'] ?? '',
      icon: json['icon'] ?? '',
    );
  }
}

class HardwareDevice {
  final String id;
  final String ip;
  final String label;

  HardwareDevice({
    required this.id,
    required this.ip,
    required this.label,
  });

  factory HardwareDevice.fromJson(Map<String, dynamic> json) {
    return HardwareDevice(
      id: json['id'] ?? '',
      ip: json['ip'] ?? '',
      label: json['label'] ?? '',
    );
  }
}

class TopicDisplay {
  final String topic;
  final String displayType;
  final int timeoutSec;

  TopicDisplay({
    required this.topic,
    required this.displayType,
    required this.timeoutSec,
  });

  factory TopicDisplay.fromJson(Map<String, dynamic> json) {
    return TopicDisplay(
      topic: json['topic'] ?? '',
      displayType: json['display_type'] ?? '',
      timeoutSec: json['timeout_sec'] ?? 5,
    );
  }
}

class WorkflowButton {
  final String label;
  final String action;
  final bool requiresRunning;
  final List<String> allowedModes;
  final String? stdinInput;

  WorkflowButton({
    required this.label,
    required this.action,
    required this.requiresRunning,
    required this.allowedModes,
    this.stdinInput,
  });

  factory WorkflowButton.fromJson(Map<String, dynamic> json) {
    return WorkflowButton(
      label: json['label'] ?? '',
      action: json['action'] ?? '',
      requiresRunning: json['requires_running'] ?? true,
      allowedModes: List<String>.from(json['allowed_modes'] ?? []),
      stdinInput: json['stdin_input'],
    );
  }
}

class SafetyConfig {
  final bool requiresRealModeConfirmation;
  final String? emergencyHaltCommand;

  SafetyConfig({
    required this.requiresRealModeConfirmation,
    this.emergencyHaltCommand,
  });

  factory SafetyConfig.fromJson(Map<String, dynamic> json) {
    return SafetyConfig(
      requiresRealModeConfirmation: json['requires_real_mode_confirmation'] ?? true,
      emergencyHaltCommand: json['emergency_halt_command'],
    );
  }
}

class Manifest {
  final ProjectInfo project;
  final List<HardwareDevice> hardware;
  final SafetyConfig safety;
  final List<TopicDisplay> topics;
  final List<WorkflowButton> workflowButtons;

  Manifest({
    required this.project,
    required this.hardware,
    required this.safety,
    required this.topics,
    required this.workflowButtons,
  });

  factory Manifest.fromJson(Map<String, dynamic> json) {
    return Manifest(
      project: ProjectInfo.fromJson(json['project'] ?? {}),
      hardware: (json['hardware'] as List? ?? [])
          .map((item) => HardwareDevice.fromJson(item))
          .toList(),
      safety: SafetyConfig.fromJson(json['safety'] ?? {}),
      topics: (json['topics'] as List? ?? [])
          .map((item) => TopicDisplay.fromJson(item))
          .toList(),
      workflowButtons: (json['workflow_buttons'] as List? ?? [])
          .map((item) => WorkflowButton.fromJson(item))
          .toList(),
    );
  }
}
