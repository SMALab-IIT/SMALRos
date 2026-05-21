// lib/widgets/joint_state_visualizer.dart

import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/telemetry.dart';
import '../services/telemetry_service.dart';
import 'viewport_comm_stub.dart'
    if (dart.library.js) 'viewport_comm_web.dart';
import 'iframe_registry_stub.dart'
    if (dart.library.js) 'iframe_registry_web.dart';

// Provider that listens to the WebSocket telemetry stream, with dynamic URL parameter
final telemetryStreamProvider = StreamProvider.family.autoDispose<RobotTelemetry, String>((ref, wsUrl) async* {
  final service = TelemetryService(wsUrl: wsUrl);
  ref.onDispose(() => service.close());

  bool useMock = false;
  try {
    // Attempt to listen to the real WebSocket telemetry feed
    await for (final data in service.telemetryStream) {
      yield data;
    }
  } catch (e) {
    useMock = true;
  }

  // Fallback to simulated motion if WebSocket fails or disconnects
  if (useMock) {
    int count = 0;
    while (true) {
      await Future.delayed(const Duration(milliseconds: 33));
      final double t = count * 0.05;
      count++;
      yield RobotTelemetry(
        joints: [
          sin(t) * 0.5,
          cos(t) * 0.4,
          sin(t * 1.5) * 0.6,
          cos(t * 0.8) * 0.3,
          sin(t * 2.0) * 0.5,
          cos(t * 1.2) * 0.4,
        ],
        safetyState: 'normal',
        mode: 'simulation',
      );
    }
  }
});

class JointStateVisualizer extends ConsumerStatefulWidget {
  final String robotModel;
  final String endEffector;
  final String telemetryWsUrl;

  const JointStateVisualizer({
    super.key,
    required this.robotModel,
    required this.endEffector,
    required this.telemetryWsUrl,
  });

  @override
  ConsumerState<JointStateVisualizer> createState() => _JointStateVisualizerState();
}

class _JointStateVisualizerState extends ConsumerState<JointStateVisualizer> {
  WebViewController? _controller;
  bool _isWebViewReady = false;
  final String _viewType = 'iframe-3d-viewport';

  @override
  void initState() {
    super.initState();
    
    final uri = Uri.parse(widget.telemetryWsUrl);
    final host = uri.host.isNotEmpty ? uri.host : 'localhost';
    final port = uri.hasPort ? uri.port : 8000;
    final viewerUrl = 'http://$host:$port/static/models/robot_viewer.html';

    if (kIsWeb) {
      registerIframe(_viewType, viewerUrl);
      setState(() {
        _isWebViewReady = true;
      });
    } else {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFF11111B))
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
    }
  }

  @override
  void didUpdateWidget(covariant JointStateVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.telemetryWsUrl != widget.telemetryWsUrl) {
      final uri = Uri.parse(widget.telemetryWsUrl);
      final host = uri.host.isNotEmpty ? uri.host : 'localhost';
      final port = uri.hasPort ? uri.port : 8000;
      final viewerUrl = 'http://$host:$port/static/models/robot_viewer.html';

      if (kIsWeb) {
        registerIframe(_viewType, viewerUrl);
      } else {
        _controller?.loadRequest(Uri.parse(viewerUrl));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Listen to telemetry updates and inject JS call
    ref.listen<AsyncValue<RobotTelemetry>>(
      telemetryStreamProvider(widget.telemetryWsUrl),
      (previous, next) {
        if (_isWebViewReady && next.hasValue) {
          final telemetry = next.value!;
          final joints = telemetry.joints;
          if (kIsWeb) {
            sendJointAnglesWeb(joints, 0.0);
          } else {
            _controller?.runJavaScript('if (window.setJointAngles) { window.setJointAngles([${joints.join(",")}]); }');
          }
        }
      },
    );

    final telemetryAsync = ref.watch(telemetryStreamProvider(widget.telemetryWsUrl));

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2E), // Glassmorphism dark background
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF313244)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.box, color: const Color(0xFFF9E2AF)),
                  const SizedBox(width: 8),
                  Text(
                    '3D Viewport: ${widget.robotModel}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF313244),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.pocketKnife, size: 14, color: const Color(0xFFA6E3A1)),
                    const SizedBox(width: 4),
                    Text(
                      'EE: ${widget.endEffector}',
                      style: const TextStyle(color: Color(0xFFA6E3A1), fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: telemetryAsync.when(
              data: (telemetry) {
                return Row(
                  children: [
                    // Dynamic 3D Kinematics Renderer (using Webview)
                    Expanded(
                      flex: 3,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          color: const Color(0xFF11111B),
                          child: Column(
                            children: [
                              Expanded(
                                child: kIsWeb
                                    ? HtmlElementView(viewType: _viewType)
                                    : WebViewWidget(controller: _controller!),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: const BoxDecoration(
                                  color: Color(0xFF181825),
                                  border: Border(
                                    top: BorderSide(color: Color(0xFF313244)),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Estimated Tool Center Point:',
                                      style: TextStyle(color: Colors.grey, fontSize: 11),
                                    ),
                                    Text(
                                      _calculateTCP(telemetry.joints),
                                      style: const TextStyle(
                                        color: Color(0xFFA6E3A1),
                                        fontFamily: 'monospace',
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Joint Angle list panel
                    Expanded(
                      flex: 2,
                      child: ListView.separated(
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: telemetry.joints.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final double rad = telemetry.joints[index];
                          final double deg = rad * 180 / pi;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF181825),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF313244)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Joint ${index + 1}',
                                  style: const TextStyle(
                                    color: Color(0xFFCDD6F4),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${deg.toStringAsFixed(1)}°',
                                      style: const TextStyle(
                                        color: Color(0xFF89B4FA),
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      '${rad.toStringAsFixed(3)} rad',
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    )
                  ],
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(color: Color(0xFF89B4FA)),
              ),
              error: (err, stack) => Center(
                child: Text(
                  'Telemetry connection error: $err',
                  style: const TextStyle(color: Color(0xFFF38BA8)),
                ),
              ),
            ),
          )
        ],
      ),
    );
  }

  // Simple geometric estimate of TCP based on forward kinematics approximations
  String _calculateTCP(List<double> joints) {
    if (joints.length < 6) return 'X: 0.0 Y: 0.0 Z: 0.0';
    const double l1 = 0.3;
    const double l2 = 0.4;
    const double l3 = 0.4;
    
    double z = l1 + l2 * cos(joints[1]) + l3 * cos(joints[1] + joints[2]);
    double r = l2 * sin(joints[1]) + l3 * sin(joints[1] + joints[2]);
    double x = r * cos(joints[0]);
    double y = r * sin(joints[0]);

    return 'X: ${x.toStringAsFixed(3)} Y: ${y.toStringAsFixed(3)} Z: ${z.toStringAsFixed(3)} m';
  }
}

