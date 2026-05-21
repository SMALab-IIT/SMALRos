// lib/widgets/viewport_comm_web.dart

import 'dart:js' as js;

void sendJointAnglesWeb(List<double> joints, double gripperStroke) {
  try {
    js.context.callMethod('sendJointAnglesToIframe', [
      js.JsArray.from(joints),
      gripperStroke,
    ]);
  } catch (e) {
    // Ignore web JS exceptions (e.g. if the function is not registered yet)
  }
}
