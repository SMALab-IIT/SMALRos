// lib/widgets/iframe_registry_web.dart

// ignore: avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:js' as js;

bool _isIframeRegistered = false;
String _currentIframeUrl = '';
html.IFrameElement? _createdIframe;

void registerIframe(String viewType, String url) {
  _currentIframeUrl = url;

  if (_createdIframe != null) {
    if (_createdIframe!.src != url) {
      _createdIframe!.src = url;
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
      
      _createdIframe = iframe;
      js.context.callMethod('registerActiveIframe', [iframe]);
      return iframe;
    },
  );
  _isIframeRegistered = true;
}

