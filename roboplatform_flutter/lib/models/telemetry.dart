// lib/models/telemetry.dart

class RobotTelemetry {
  final List<double> joints;
  final String safetyState;
  final String mode;

  RobotTelemetry({
    required this.joints,
    required this.safetyState,
    required this.mode,
  });

  factory RobotTelemetry.fromJson(Map<String, dynamic> json) {
    return RobotTelemetry(
      joints: List<double>.from(
        (json['joints'] as List? ?? []).map((e) => (e as num).toDouble()),
      ),
      safetyState: json['safety_state'] ?? 'normal',
      mode: json['mode'] ?? 'simulation',
    );
  }
}
