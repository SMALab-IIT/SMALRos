// lib/widgets/iframe_registry_web.dart

// ignore: avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

bool _isIframeRegistered = false;
String _currentIframeUrl = '';

void registerIframe(String viewType, String url) {
  _currentIframeUrl = url;

  // If the iframe is already in the DOM, update its src dynamically
  final existing = html.document.getElementById('web-3d-iframe') as html.IFrameElement?;
  if (existing != null) {
    if (existing.src != url) {
      existing.src = url;
    }
  }

  if (_isIframeRegistered) return;

  ui_web.platformViewRegistry.registerViewFactory(
    viewType,
    (int viewId) {
      final iframe = html.IFrameElement()
        ..src = _currentIframeUrl
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.pointerEvents = 'auto'
        ..id = 'web-3d-iframe';
      return iframe;
    },
  );
  _isIframeRegistered = true;
}
