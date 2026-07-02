// lib/widgets/joint_state_visualizer.dart

import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../models/telemetry.dart';
import '../services/telemetry_service.dart';
import '../services/providers.dart';
import 'viewport_comm_stub.dart'
    if (dart.library.js) 'viewport_comm_web.dart';
import 'iframe_registry_stub.dart'
    if (dart.library.js) 'iframe_registry_web.dart';
import 'dart:convert';


const String mockUrdf = r"""<?xml version="1.0" encoding="utf-8"?>
<robot name="jaka_zu5">
  <link name="base_link">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_0.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint1" type="revolute">
    <parent link="base_link"/>
    <child link="link_1"/>
    <origin xyz="0 0 0.12015" rpy="0 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_1">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_1.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint2" type="revolute">
    <parent link="link_1"/>
    <child link="link_2"/>
    <origin xyz="0 0 0" rpy="1.5708 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_2">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_2.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint3" type="revolute">
    <parent link="link_2"/>
    <child link="link_3"/>
    <origin xyz="0.43 0 0" rpy="0 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_3">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_3.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint4" type="revolute">
    <parent link="link_3"/>
    <child link="link_4"/>
    <origin xyz="0.3685 0 -0.114" rpy="0 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_4">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_4.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint5" type="revolute">
    <parent link="link_4"/>
    <child link="link_5"/>
    <origin xyz="0 -0.1135 0" rpy="1.5708 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_5">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_5.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="joint6" type="revolute">
    <parent link="link_5"/>
    <child link="link_6"/>
    <origin xyz="0 0.107 0" rpy="-1.5708 0 0"/>
    <axis xyz="0 0 1"/>
    <limit lower="-6.28" upper="6.28" effort="150" velocity="3.14"/>
  </joint>

  <link name="link_6">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://jaka_zu5_description/Link_6.glb"/>
      </geometry>
    </visual>
  </link>

  <joint name="gripper_base_joint" type="fixed">
    <parent link="link_6"/>
    <child link="gripper_base"/>
    <origin xyz="0 0 0" rpy="0 0 -2.26893"/>
  </joint>

  <link name="gripper_base">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://onrobot_description/base_link.glb" scale="0.001 0.001 0.001"/>
      </geometry>
    </visual>
  </link>

  <joint name="camera_mount_joint" type="fixed">
    <parent link="gripper_base"/>
    <child link="camera_mount"/>
    <origin xyz="0 0 0" rpy="0 0 0"/>
  </joint>

  <link name="camera_mount">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://onrobot_description/camera_mount.glb" scale="0.001 0.001 0.001"/>
      </geometry>
    </visual>
  </link>

  <joint name="left_finger_joint" type="prismatic">
    <parent link="gripper_base"/>
    <child link="left_finger"/>
    <origin xyz="0.032239 -0.029494 0.12005" rpy="0 0 0"/>
    <axis xyz="-1 0 0"/>
    <limit lower="0" upper="0.019" effort="50" velocity="0.1"/>
  </joint>

  <link name="left_finger">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://onrobot_description/left_finger_link.glb" scale="0.001 0.001 0.001"/>
      </geometry>
    </visual>
  </link>

  <joint name="right_finger_joint" type="prismatic">
    <parent link="gripper_base"/>
    <child link="right_finger"/>
    <origin xyz="-0.054361 -0.029494 0.12005" rpy="0 0 0"/>
    <axis xyz="1 0 0"/>
    <limit lower="0" upper="0.019" effort="50" velocity="0.1"/>
  </joint>

  <link name="right_finger">
    <visual>
      <origin xyz="0 0 0" rpy="0 0 0"/>
      <geometry>
        <mesh filename="package://onrobot_description/right_finger_link.glb" scale="0.001 0.001 0.001"/>
      </geometry>
    </visual>
  </link>
</robot>""";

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
        jointNames: const ['joint1', 'joint2', 'joint3', 'joint4', 'joint5', 'joint6'],
        safetyState: 'normal',
        mode: 'simulation',
        robotDescription: mockUrdf,
        tf: null,
      );
    }
  }
});

class JointStateVisualizer extends ConsumerStatefulWidget {
  final String robotModel;
  final String endEffector;
  final String telemetryWsUrl;
  final bool showHeader;

  const JointStateVisualizer({
    super.key,
    required this.robotModel,
    required this.endEffector,
    required this.telemetryWsUrl,
    this.showHeader = true,
  });

  @override
  ConsumerState<JointStateVisualizer> createState() => _JointStateVisualizerState();
}

class _JointStateVisualizerState extends ConsumerState<JointStateVisualizer> {
  WebViewController? _controller;
  bool _isWebViewReady = false;
  final String _viewType = 'iframe-3d-viewport';
  Widget? _iframeWidget;

  // Floating Toolbar State
  bool _gridEnabled = true;
  bool _axesEnabled = false;
  String _selectedPreset = 'perspective';
  String _selectedTrackingLock = 'None';
  String _selectedTrackingMode = 'look_at';



  String? _intersectedLink;
  DateTime? _lastIntersectTime;
  DateTime? _lastPostTime;
  String? _lastSentUrdf;

  @override
  void initState() {
    super.initState();
    
    final uri = Uri.parse(widget.telemetryWsUrl);
    final host = uri.host.isNotEmpty ? uri.host : 'localhost';
    final port = uri.hasPort ? uri.port : 8000;
    final isDark = ref.read(isDarkModeProvider);
    final viewerUrl = 'http://$host:$port/static/models/robot_viewer.html?t=${DateTime.now().millisecondsSinceEpoch}&theme=${isDark ? "dark" : "light"}';

    if (kIsWeb) {
      registerIframe(_viewType, viewerUrl);
      registerIframeMessageListener(_handleIframeMessage);
      _iframeWidget = HtmlElementView(viewType: _viewType);
      setState(() {
        _isWebViewReady = true;
      });
    } else {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0x00000000))
        ..addJavaScriptChannel(
          'RoboPlatformChannel',
          onMessageReceived: (JavaScriptMessage message) {
            _handleIframeMessage(message.message);
          },
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (String url) {
              setState(() {
                _isWebViewReady = true;
              });
              // Dispatch initial visual state sync
              _sendJsonEvent('TOGGLE_GRID', {'enabled': _gridEnabled});
              _sendJsonEvent('TOGGLE_AXES', {'enabled': _axesEnabled});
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

  void _sendJsonEvent(String eventName, Map<String, dynamic> payload) {
    if (!_isWebViewReady) return;
    
    final msg = {
      'event': eventName,
      'payload': payload,
    };
    
    if (kIsWeb) {
      sendJsonMessageWeb(msg);
    } else {
      final jsonStr = jsonEncode(msg);
      _controller?.runJavaScript('window.postMessage($jsonStr, "*");');
    }
  }

  void _handleIframeMessage(String jsonStr) {
    try {
      final data = jsonDecode(jsonStr);
      if (data == null || data['event'] == null) return;
      
      final event = data['event'] as String;
      final payload = data['payload'] as Map<String, dynamic>;
      
      switch (event) {
        case 'INTERSECT_LINK':
          final linkName = payload['linkName'] as String;
          setState(() {
            _intersectedLink = linkName;
            _lastIntersectTime = DateTime.now();
          });
          break;
      }
    } catch (e) {
      // Suppress decoding errors
    }
  }

  @override
  void didUpdateWidget(covariant JointStateVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.telemetryWsUrl != widget.telemetryWsUrl) {
      final uri = Uri.parse(widget.telemetryWsUrl);
      final host = uri.host.isNotEmpty ? uri.host : 'localhost';
      final port = uri.hasPort ? uri.port : 8000;
      final isDark = ref.read(isDarkModeProvider);
      final viewerUrl = 'http://$host:$port/static/models/robot_viewer.html?t=${DateTime.now().millisecondsSinceEpoch}&theme=${isDark ? "dark" : "light"}';

      if (kIsWeb) {
        registerIframe(_viewType, viewerUrl);
        _iframeWidget = HtmlElementView(viewType: _viewType);
      } else {
        _controller?.loadRequest(Uri.parse(viewerUrl));
        _iframeWidget = WebViewWidget(controller: _controller!);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Listen to WS telemetry and pipe to iframe
    ref.listen<AsyncValue<RobotTelemetry>>(
      telemetryStreamProvider(widget.telemetryWsUrl),
      (previous, next) {
        if (_isWebViewReady && next.hasValue) {
          final telemetry = next.value!;
          
          // Throttling: limit postMessage frequency to maximum ~20Hz (50ms interval) to prevent UI thread lag
          final now = DateTime.now();
          if (_lastPostTime != null && now.difference(_lastPostTime!).inMilliseconds < 50) {
            return;
          }
          _lastPostTime = now;

          final joints = telemetry.joints;
          
          // Send initial states if this is the first packet
          if (previous == null || !previous.hasValue) {
            _sendJsonEvent('TOGGLE_GRID', {'enabled': _gridEnabled});
            _sendJsonEvent('TOGGLE_AXES', {'enabled': _axesEnabled});
          }

          // Optimization: Only send URDF XML description if it has changed
          final String? urdfToSend = (_lastSentUrdf != telemetry.robotDescription) ? telemetry.robotDescription : null;
          if (urdfToSend != null) {
            _lastSentUrdf = telemetry.robotDescription;
          }

          _sendJsonEvent('SET_JOINT_STATES', {
            'joints': joints,
            'jointNames': telemetry.jointNames,
            if (urdfToSend != null) 'robotDescription': urdfToSend,
            'tf': telemetry.tf,
            'gripperStroke': 0.0,
          });
        }
      },
    );

    final telemetryAsync = ref.watch(telemetryStreamProvider(widget.telemetryWsUrl));
    final isDarkMode = ref.watch(isDarkModeProvider);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sendJsonEvent('SET_THEME', {'theme': isDarkMode ? 'dark' : 'light'});
    });

    return Container(
      decoration: widget.showHeader ? BoxDecoration(
        color: isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDarkMode ? const Color(0xFF313244) : const Color(0xFFD2D2D6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDarkMode ? 0.3 : 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ) : null,
      padding: widget.showHeader ? const EdgeInsets.all(16) : EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showHeader)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.box, color: isDarkMode ? const Color(0xFFF9E2AF) : const Color(0xFFD92B2B)),
                    const SizedBox(width: 8),
                    Text(
                      '3D Viewport: ${widget.robotModel}',
                      style: TextStyle(
                        color: isDarkMode ? Colors.white : const Color(0xFF121212),
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDarkMode ? const Color(0xFF313244) : const Color(0xFFECECEF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: isDarkMode ? const Color(0xFF313244) : const Color(0xFFD2D2D6)),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.pocketKnife, size: 14, color: isDarkMode ? const Color(0xFFA6E3A1) : const Color(0xFF2EA85C)),
                      const SizedBox(width: 4),
                      Text(
                        'EE: ${widget.endEffector}',
                        style: TextStyle(color: isDarkMode ? const Color(0xFFA6E3A1) : const Color(0xFF2EA85C), fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          if (widget.showHeader) const SizedBox(height: 16),
          Expanded(
            child: telemetryAsync.when(
              data: (telemetry) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    color: Colors.white,
                    child: Stack(
                      children: [
                        _iframeWidget ?? const SizedBox.shrink(),
                        
                        // Top-Left preset controls
                        if (widget.showHeader)
                          Positioned(
                            top: 12,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF181825).withOpacity(0.85),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFF313244).withOpacity(0.5)),
                              ),
                              child: DropdownButton<String>(
                                value: _selectedPreset,
                                dropdownColor: const Color(0xFF181825),
                                underline: const SizedBox(),
                                icon: const Icon(LucideIcons.chevronDown, color: Colors.grey, size: 14),
                                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                onChanged: (preset) {
                                  if (preset != null) {
                                    setState(() {
                                      _selectedPreset = preset;
                                      _sendJsonEvent('APPLY_VIEW_PRESET', {'preset': preset});
                                    });
                                  }
                                },
                                items: const [
                                  DropdownMenuItem(
                                    value: 'perspective',
                                    child: Row(
                                      children: [
                                        Icon(LucideIcons.eye, color: Color(0xFFF9E2AF), size: 12),
                                        SizedBox(width: 6),
                                        Text('Perspective'),
                                      ],
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'top',
                                    child: Row(
                                      children: [
                                        Icon(LucideIcons.arrowUp, color: Color(0xFFA6E3A1), size: 12),
                                        SizedBox(width: 6),
                                        Text('Top View'),
                                      ],
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'front',
                                    child: Row(
                                      children: [
                                        Icon(LucideIcons.arrowRight, color: Color(0xFF89B4FA), size: 12),
                                        SizedBox(width: 6),
                                        Text('Front View'),
                                      ],
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: 'side',
                                    child: Row(
                                      children: [
                                        Icon(LucideIcons.arrowDown, color: Color(0xFFFAB387), size: 12),
                                        SizedBox(width: 6),
                                        Text('Side View'),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Top-Right grid / axes helpers
                        if (widget.showHeader)
                          Positioned(
                            top: 12,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF181825).withOpacity(0.85),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFF313244).withOpacity(0.5)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      LucideIcons.grid,
                                      color: _gridEnabled ? const Color(0xFFA6E3A1) : Colors.grey,
                                      size: 16,
                                    ),
                                    tooltip: 'Toggle Grid Layout',
                                    onPressed: () {
                                      setState(() {
                                        _gridEnabled = !_gridEnabled;
                                        _sendJsonEvent('TOGGLE_GRID', {'enabled': _gridEnabled});
                                      });
                                    },
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      LucideIcons.compass,
                                      color: _axesEnabled ? const Color(0xFF89B4FA) : Colors.grey,
                                      size: 16,
                                    ),
                                    tooltip: 'Toggle Coordinate Axes',
                                    onPressed: () {
                                      setState(() {
                                        _axesEnabled = !_axesEnabled;
                                        _sendJsonEvent('TOGGLE_AXES', {'enabled': _axesEnabled});
                                      });
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Bottom-Left camera locks
                        if (widget.showHeader)
                          Positioned(
                            bottom: 12,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF181825).withOpacity(0.85),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFF313244).withOpacity(0.5)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DropdownButton<String>(
                                    value: _selectedTrackingLock,
                                    dropdownColor: const Color(0xFF181825),
                                    underline: const SizedBox(),
                                    icon: const Icon(LucideIcons.chevronDown, color: Colors.grey, size: 14),
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                    onChanged: (link) {
                                      if (link != null) {
                                        setState(() {
                                          _selectedTrackingLock = link;
                                          _sendJsonEvent('SET_TRACKING_LOCK', {
                                            'enabled': link != 'None',
                                            'targetLink': link,
                                            'mode': _selectedTrackingMode,
                                          });
                                        });
                                      }
                                    },
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'None',
                                        child: Row(
                                          children: [
                                            Icon(LucideIcons.videoOff, color: Colors.grey, size: 12),
                                            SizedBox(width: 6),
                                            Text('Lock: None'),
                                          ],
                                        ),
                                      ),
                                      DropdownMenuItem(
                                        value: 'base',
                                        child: Row(
                                          children: [
                                            Icon(LucideIcons.video, color: Color(0xFF89B4FA), size: 12),
                                            SizedBox(width: 6),
                                            Text('Lock: Base Link'),
                                          ],
                                        ),
                                      ),
                                      DropdownMenuItem(
                                        value: 'joint6',
                                        child: Row(
                                          children: [
                                            Icon(LucideIcons.video, color: Color(0xFFFAB387), size: 12),
                                            SizedBox(width: 6),
                                            Text('Lock: Joint 6'),
                                          ],
                                        ),
                                      ),
                                      DropdownMenuItem(
                                        value: 'gripper_base',
                                        child: Row(
                                          children: [
                                            Icon(LucideIcons.video, color: Color(0xFFA6E3A1), size: 12),
                                            SizedBox(width: 6),
                                            Text('Lock: Gripper'),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_selectedTrackingLock != 'None') ...[
                                    const SizedBox(width: 8),
                                    GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _selectedTrackingMode = _selectedTrackingMode == 'chase' ? 'look_at' : 'chase';
                                          _sendJsonEvent('SET_TRACKING_LOCK', {
                                            'enabled': _selectedTrackingLock != 'None',
                                            'targetLink': _selectedTrackingLock,
                                            'mode': _selectedTrackingMode,
                                          });
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: _selectedTrackingMode == 'chase'
                                              ? const Color(0xFFFAB387).withOpacity(0.2)
                                              : const Color(0xFF89B4FA).withOpacity(0.2),
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(
                                            color: _selectedTrackingMode == 'chase'
                                                ? const Color(0xFFFAB387)
                                                : const Color(0xFF89B4FA),
                                          ),
                                        ),
                                        child: Text(
                                          _selectedTrackingMode == 'chase' ? 'CHASE' : 'LOOK-AT',
                                          style: TextStyle(
                                            color: _selectedTrackingMode == 'chase'
                                                ? const Color(0xFFFAB387)
                                                : const Color(0xFF89B4FA),
                                            fontSize: 8,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),

                        // Glowing clicked mesh tooltip
                        if (_intersectedLink != null && _lastIntersectTime != null)
                          AnimatedOpacity(
                            opacity: DateTime.now().difference(_lastIntersectTime!).inSeconds < 3 ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 300),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF181825).withOpacity(0.9),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFB4BEFE), width: 1.5),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFB4BEFE).withOpacity(0.3),
                                        blurRadius: 10,
                                        spreadRadius: 1,
                                      )
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(LucideIcons.mousePointerClick, color: Color(0xFFB4BEFE), size: 12),
                                      const SizedBox(width: 6),
                                      Text(
                                        'HIGHLIGHTED: ${_intersectedLink!.replaceAll("_", " ").toUpperCase()}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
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
}

