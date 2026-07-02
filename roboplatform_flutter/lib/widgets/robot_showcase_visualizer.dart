// lib/widgets/robot_showcase_visualizer.dart

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../services/providers.dart';
import 'viewport_comm_stub.dart'
    if (dart.library.js) 'viewport_comm_web.dart';
import 'iframe_registry_stub.dart'
    if (dart.library.js) 'iframe_registry_web.dart';

class RobotShowcaseVisualizer extends ConsumerStatefulWidget {
  final String urdfPath;

  const RobotShowcaseVisualizer({
    super.key,
    required this.urdfPath,
  });

  @override
  ConsumerState<RobotShowcaseVisualizer> createState() => _RobotShowcaseVisualizerState();
}

class _RobotShowcaseVisualizerState extends ConsumerState<RobotShowcaseVisualizer> {
  WebViewController? _controller;
  bool _isWebViewReady = false;
  final String _viewType = 'iframe-showcase-viewport';
  Widget? _iframeWidget;

  @override
  void initState() {
    super.initState();
    _initWebView();
  }

  void _initWebView() {
    final baseUrl = ref.read(controllerUrlProvider);
    final uri = Uri.parse(baseUrl);
    final host = uri.host.isNotEmpty ? uri.host : 'localhost';
    final port = uri.hasPort ? uri.port : 8000;
    
    final viewerUrl = 'http://$host:$port/static/models/robot_showcase.html?urdf=${Uri.encodeComponent(widget.urdfPath)}';

    if (kIsWeb) {
      registerIframe(_viewType, viewerUrl);
      _iframeWidget = HtmlElementView(viewType: _viewType);
      setState(() {
        _isWebViewReady = true;
      });
    } else {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0x00000000)) // Transparent background
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (String url) {
              setState(() {
                _isWebViewReady = true;
              });
            },
          ),
        )
        ..loadRequest(Uri.parse(viewerUrl));

      if (_controller!.platform is AndroidWebViewController) {
        AndroidWebViewController.enableDebugging(true);
      }

      _iframeWidget = WebViewWidget(controller: _controller!);
    }
  }

  void _sendLoadUrdf() {
    if (!_isWebViewReady) return;

    final msg = {
      'event': 'LOAD_URDF',
      'payload': {
        'urdfPath': widget.urdfPath,
      },
    };

    if (kIsWeb) {
      sendJsonMessageWeb(msg);
    } else {
      final jsonStr = jsonEncode(msg);
      _controller?.runJavaScript('window.postMessage($jsonStr, "*");');
    }
  }

  @override
  void didUpdateWidget(covariant RobotShowcaseVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.urdfPath != widget.urdfPath) {
      if (_isWebViewReady) {
        _sendLoadUrdf();
      } else {
        _initWebView();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Also listen to endpoint changes to reinitialize the webview if the server address shifts
    ref.listen<String>(controllerUrlProvider, (previous, next) {
      if (previous != next) {
        _isWebViewReady = false;
        _initWebView();
      }
    });

    return _iframeWidget ?? const SizedBox.shrink();
  }
}
