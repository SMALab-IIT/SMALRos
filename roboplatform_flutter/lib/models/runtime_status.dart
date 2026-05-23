// lib/models/runtime_status.dart

enum RuntimeState {
  idle,
  starting,
  running,
  stopping,
  error;

  static RuntimeState fromString(String stateStr) {
    switch (stateStr.toLowerCase()) {
      case 'starting':
        return RuntimeState.starting;
      case 'running':
        return RuntimeState.running;
      case 'stopping':
        return RuntimeState.stopping;
      case 'error':
        return RuntimeState.error;
      case 'idle':
      default:
        return RuntimeState.idle;
    }
  }
}

enum SafetyState {
  normal,
  emergencyHalted;

  static SafetyState fromString(String safetyStr) {
    return safetyStr.toLowerCase() == 'emergency_halted'
        ? SafetyState.emergencyHalted
        : SafetyState.normal;
  }
}

class ProcessInfo {
  final String role;
  final int? pid;
  final String state;
  final int restartCount;

  ProcessInfo({
    required this.role,
    this.pid,
    required this.state,
    required this.restartCount,
  });

  factory ProcessInfo.fromJson(Map<String, dynamic> json) {
    return ProcessInfo(
      role: json['role'] ?? '',
      pid: json['pid'],
      state: json['state'] ?? 'pending',
      restartCount: json['restart_count'] ?? 0,
    );
  }
}

class RuntimeStatus {
  final String projectId;
  final String mode; // simulation, real
  final RuntimeState state;
  final SafetyState safetyState;
  final List<ProcessInfo> processes;
  final String? errorMessage;
  final String? startedAt;
  final String? bridgeStatus;

  RuntimeStatus({
    required this.projectId,
    required this.mode,
    required this.state,
    required this.safetyState,
    required this.processes,
    this.errorMessage,
    this.startedAt,
    this.bridgeStatus,
  });

  factory RuntimeStatus.fromJson(Map<String, dynamic> json) {
    return RuntimeStatus(
      projectId: json['project_id'] ?? '',
      mode: json['mode'] ?? 'simulation',
      state: RuntimeState.fromString(json['state'] ?? 'idle'),
      safetyState: SafetyState.fromString(json['safety_state'] ?? 'normal'),
      processes: (json['processes'] as List? ?? [])
          .map((p) => ProcessInfo.fromJson(p as Map<String, dynamic>))
          .toList(),
      errorMessage: json['error_message'],
      startedAt: json['started_at'],
      bridgeStatus: json['bridge_status'],
    );
  }
}
