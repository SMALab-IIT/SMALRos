// lib/models/telemetry.dart

class RobotTelemetry {
  final List<double> joints;
  final List<String> jointNames;
  final String safetyState;
  final String mode;
  final String? robotDescription;
  final Map<String, dynamic>? tf;

  RobotTelemetry({
    required this.joints,
    required this.jointNames,
    required this.safetyState,
    required this.mode,
    this.robotDescription,
    this.tf,
  });

  factory RobotTelemetry.fromJson(Map<String, dynamic> json) {
    return RobotTelemetry(
      joints: List<double>.from(
        (json['joints'] as List? ?? []).map((e) => (e as num).toDouble()),
      ),
      jointNames: List<String>.from(
        (json['jointNames'] as List? ?? json['joint_names'] as List? ?? []).map((e) => e.toString()),
      ),
      safetyState: json['safety_state'] ?? 'normal',
      mode: json['mode'] ?? 'simulation',
      robotDescription: json['robotDescription'] as String? ?? json['robot_description'] as String?,
      tf: json['tf'] as Map<String, dynamic>?,
    );
  }
}
