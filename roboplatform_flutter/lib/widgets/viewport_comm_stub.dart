// lib/widgets/viewport_comm_stub.dart

void sendJointAnglesWeb(List<double> joints, double gripperStroke) {
  // No-op on native platforms (Android, iOS, desktop)
}

void sendJsonMessageWeb(Map<String, dynamic> msg) {
  // No-op on native platforms
}

void registerIframeMessageListener(Function(String) onMessage) {
  // No-op on native platforms
}
