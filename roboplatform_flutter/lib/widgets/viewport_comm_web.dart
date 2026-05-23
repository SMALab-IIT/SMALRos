// lib/widgets/viewport_comm_web.dart

import 'dart:js' as js;
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:convert';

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

void sendJsonMessageWeb(Map<String, dynamic> msg) {
  try {
    final jsObj = js.JsObject.jsify(msg);
    js.context.callMethod('sendJsonMessageToIframe', [jsObj]);
  } catch (e) {
    // Ignore
  }
}

void registerIframeMessageListener(Function(String) onMessage) {
  html.window.onMessage.listen((event) {
    if (event.data != null) {
      try {
        final data = event.data;
        if (data is Map) {
          // Convert Map to JSON string to unify with WebView's JavaScriptChannel payload
          onMessage(jsonEncode(data));
        } else if (data is String) {
          onMessage(data);
        }
      } catch (e) {
        // Ignore serialization errors
      }
    }
  });
}
