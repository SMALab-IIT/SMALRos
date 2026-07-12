// lib/screens/manual_operation_screen.dart

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../services/providers.dart';
import '../widgets/joint_state_visualizer.dart';

class ManualOperationScreen extends ConsumerStatefulWidget {
  const ManualOperationScreen({super.key});

  @override
  ConsumerState<ManualOperationScreen> createState() => _ManualOperationScreenState();
}

class _ManualOperationScreenState extends ConsumerState<ManualOperationScreen> {
  // Jog positions matching screenshot values
  final List<double> _joints = [0.005, 0.087, 146.811, 115.136, 100.258, 0.000];
  final Map<String, double> _tcp = {
    'X': 45.872,
    'Y': 171.077,
    'Z': 589.751,
    'RX': -8.094,
    'RY': -10.158,
    'RZ': -88.558,
  };

  double _jogSpeed = 64.0;
  String _coordSystem = 'World'; // 'World' | 'Joint' | 'Tool'
  String _selectedTab = 'Joint'; // 'Joint' | 'Parameter'
  String _stepping = 'Continuous'; // 'Continuous' | '0.01' | '0.1' | '1.0' | '10.0'
  bool _toolDragging = false;

  Timer? _tcpJogTimer;

  void _jogJoint(int index, double delta) {
    setState(() {
      _joints[index] = double.parse((_joints[index] + delta).clamp(-180.0, 180.0).toStringAsFixed(3));
    });
  }

  void _jogTcp(String axis, double delta) {
    setState(() {
      _tcp[axis] = double.parse((_tcp[axis]! + delta).toStringAsFixed(3));
    });
  }

  void _startTcpJogging(String axis, double delta) {
    _tcpJogTimer?.cancel();
    _tcpJogTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      _jogTcp(axis, delta);
    });
    _jogTcp(axis, delta);
  }

  void _stopTcpJogging() {
    _tcpJogTimer?.cancel();
  }

  @override
  void dispose() {
    _tcpJogTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final baseUrl = ref.watch(controllerUrlProvider);
    final activeProject = ref.watch(activeProjectProvider);

    if (activeProject == null) {
      return Scaffold(
        backgroundColor: isDarkMode ? const Color(0xFF121212) : const Color(0xFFF4F4F6),
        body: Stack(
          children: [
            // 1. Background Visualizer with default robot model
            Positioned.fill(
              child: JointStateVisualizer(
                robotModel: 'jaka_zu5',
                endEffector: 'smal',
                telemetryWsUrl: baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/telemetry',
                showHeader: false,
              ),
            ),
            
            // 2. Frosted glass blurring effect
            Positioned.fill(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 8.0, sigmaY: 8.0),
                child: Container(
                  color: (isDarkMode ? Colors.black : Colors.white).withOpacity(0.4),
                ),
              ),
            ),

            // 3. Centered Selection Popup
            Center(
              child: Container(
                width: 480,
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: isDarkMode ? const Color(0xFF1C1C1E) : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isDarkMode ? const Color(0xFF2C2C2E) : const Color(0xFFE2E2E6),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(isDarkMode ? 0.6 : 0.12),
                      blurRadius: 32,
                      offset: const Offset(0, 16),
                    )
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // A. Premium Glistening Icon Compartment
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD92B2B).withOpacity(0.1),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFD92B2B).withOpacity(0.3),
                          width: 1.5,
                        ),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.folder_open_outlined,
                          size: 38,
                          color: Color(0xFFD92B2B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    
                    // B. Outfit letter-spaced Title
                    const Text(
                      'ACTIVE TARGET REQUIRED',
                      style: TextStyle(
                        color: Color(0xFFD92B2B),
                        fontFamily: 'Outfit',
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        letterSpacing: 2.0,
                      ),
                    ),
                    const SizedBox(height: 12),
                    
                    // C. Elegant subtitle
                    Text(
                      'Manual jogging and kinematics control are disabled because no active project target is loaded.\n\n'
                      'Please open the projects list directory and select a target module to initiate controller communication.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDarkMode ? const Color(0xFFCDD6F4) : const Color(0xFF555555),
                        fontSize: 13,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 32),
                    
                    // D. Bold neomorphic red button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD92B2B),
                          foregroundColor: Colors.white,
                          elevation: 2,
                          shadowColor: const Color(0xFFD92B2B).withOpacity(0.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.apps, size: 18, color: Colors.white),
                        label: const Text(
                          'OPEN PROJECTS DIRECTORY',
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            letterSpacing: 1.0,
                          ),
                        ),
                        onPressed: () {
                          ref.read(pendantTabProvider.notifier).state = PendantTab.projects;
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white, // Pure white background to match high-fidelity
      body: Stack(
        children: [
          // 1. Full-screen 3D Viewport
          Positioned.fill(
            child: JointStateVisualizer(
              robotModel: activeProject.robotModel,
              endEffector: activeProject.endEffector,
              telemetryWsUrl: baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/telemetry',
              showHeader: false,
            ),
          ),

          // 2. Custom Manual HMI Top Status Bar Overlay
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildManualTopBar(),
          ),

          // 3. Left Column Overlays (Cartesian jogger widgets, Step selector)
          Positioned(
            left: 24,
            top: 84,
            bottom: 80, // Leave space for bottom dock
            width: 160,  // Compact width for capsules and pads
            child: _buildManualLeftOverlays(),
          ),

          // 3b. Horizontal Coordinates Readouts Bar at the Bottom Left
          Positioned(
            left: 200,
            bottom: 80, // Sit right above bottom dock
            child: _buildBottomLeftReadouts(),
          ),

          // 4. Right Column Overlays (Joint jogger widgets)
          Positioned(
            right: 24,
            top: 84,
            bottom: 80, // Leave space for bottom dock
            width: 180,  // Match width of jog capsules + labels
            child: _buildManualRightOverlays(),
          ),

          // 5. Center-Bottom overlays (Axis coordinate system gizmo, JAKA logo, etc.)
          Positioned(
            left: 380,
            right: 220,
            bottom: 74, // Sit right above bottom dock
            child: _buildManualCenterBottomOverlays(),
          ),

          // 6. Speed percentage badge
          Positioned(
            left: 0,
            right: 0,
            bottom: 46,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF2EA85C).withOpacity(0.18),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${_jogSpeed.toStringAsFixed(3)}%',
                  style: const TextStyle(
                    color: Color(0xFF2EA85C),
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ),
          ),

          // 7. Moving speed slider
          Positioned(
            left: 200,
            right: 200,
            bottom: 6,
            child: _buildMovingSpeedOverlay(),
          ),
        ],
      ),
    );
  }

  Widget _buildManualTopBar() {
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.95),
        border: const Border(
          bottom: BorderSide(color: Color(0xFFE2E2E6), width: 1.0),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Back button
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF555555), size: 22),
            onPressed: () {
              // Switch tab back to Home
              ref.read(pendantTabProvider.notifier).state = PendantTab.home;
            },
          ),
          // Right: Row of HMI icons
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTopStatusIcon(Icons.swap_horiz, 'Switch Co'),
              _buildTopStatusIcon(Icons.location_on, 'World', isActive: true),
              _buildTopStatusIcon(Icons.loop, 'int'),
              _buildTopStatusIcon(Icons.handyman, 'Tool Co'),
              _buildTopStatusIcon(Icons.precision_manufacturing, 'obot'),
              _buildTopStatusIcon(Icons.location_on, 'Real', isActive: true),
              _buildTopStatusIcon(Icons.settings, 'Settings'),
              _buildTopStatusIcon(Icons.calendar_month, 'Log'),
              _buildTopStatusIcon(Icons.help_outline, 'Help'),
              _buildTopStatusIcon(Icons.signal_cellular_alt, 'Signal'),
              _buildTopStatusIcon(Icons.tune, 'ced'),
              _buildTopStatusIcon(Icons.power_off, 'Discon'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopStatusIcon(IconData icon, String label, {bool isActive = false}) {
    final activeColor = const Color(0xFFD92B2B);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            color: isActive ? activeColor : const Color(0xFF707075),
            size: 22,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: isActive ? activeColor : const Color(0xFF707075),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManualLeftOverlays() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // 1. Top left Step selector
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Step: ',
                style: TextStyle(color: Color(0xFF555555), fontSize: 11, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 4),
              _buildStepDropdown(),
              const SizedBox(width: 4),
              const Text(
                'mm(°)',
                style: TextStyle(color: Color(0xFF707075), fontSize: 10),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 2. Vertical Z Capsule
        _buildVerticalZCapsuleNew(),
        const SizedBox(height: 20),

        // 3. Circular XY Pad
        _buildCircularJogPad(
          verticalAxis: 'Y',
          horizontalAxis: 'X',
          verticalDelta: 5.0,
          horizontalDelta: 5.0,
        ),
        const SizedBox(height: 20),

        // 4. Curved RZ Arc Capsule
        _buildCurvedRzArcNew(),
        const SizedBox(height: 20),

        // 5. Circular RX/RY Jog Pad
        _buildCircularJogPad(
          verticalAxis: 'RY',
          horizontalAxis: 'RX',
          verticalDelta: 2.0,
          horizontalDelta: 2.0,
        ),
      ],
    );
  }

  Widget _buildStepDropdown() {
    return Container(
      height: 26,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFFD2D2D6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _stepping,
          icon: Container(
            height: 26,
            width: 20,
            color: const Color(0xFFD92B2B),
            child: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 14),
          ),
          style: const TextStyle(color: Color(0xFF121212), fontSize: 11, fontWeight: FontWeight.bold),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _stepping = val;
              });
            }
          },
          items: ['Continuous', '0.01', '0.1', '1.0', '10.0'].map((opt) => DropdownMenuItem(
            value: opt,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Text(opt),
            ),
          )).toList(),
        ),
      ),
    );
  }

  Widget _buildRedRingCenter({double size = 24}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFD92B2B), width: 3.0), // Solid red ring
      ),
    );
  }

  Widget _buildVerticalZCapsuleNew() {
    return _buildNeomorphicCapsule(
      width: 48,
      height: 120,
      borderRadius: 24,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Z+ button
          GestureDetector(
            onTapDown: (_) => _startTcpJogging('Z', 5.0),
            onTapUp: (_) => _stopTcpJogging(),
            onTapCancel: () => _stopTcpJogging(),
            child: Container(
              color: Colors.transparent,
              padding: const EdgeInsets.all(4),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.keyboard_arrow_up, size: 14, color: Color(0xFF707075)),
                  Text('Z', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                ],
              ),
            ),
          ),
          // Red-ring center
          _buildRedRingCenter(size: 20),
          // Z- button
          GestureDetector(
            onTapDown: (_) => _startTcpJogging('Z', -5.0),
            onTapUp: (_) => _stopTcpJogging(),
            onTapCancel: () => _stopTcpJogging(),
            child: Container(
              color: Colors.transparent,
              padding: const EdgeInsets.all(4),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Z', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                  Icon(Icons.keyboard_arrow_down, size: 14, color: Color(0xFF707075)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCircularJogPad({
    required String verticalAxis,
    required String horizontalAxis,
    required double verticalDelta,
    required double horizontalDelta,
  }) {
    return Container(
      width: 106,
      height: 106,
      decoration: const BoxDecoration(
        color: Color(0xFFF0F0F4),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0xFFD0D0D6),
            offset: Offset(2, 2),
            blurRadius: 4,
          ),
          BoxShadow(
            color: Colors.white,
            offset: Offset(-2, -2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Center red-ring touch indicator
          _buildRedRingCenter(size: 22),

          // Top Button
          Positioned(
            top: 2,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging(verticalAxis, verticalDelta),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              child: Container(
                width: 36,
                height: 36,
                color: Colors.transparent,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.keyboard_arrow_up, size: 12, color: Color(0xFF707075)),
                    Text(
                      verticalAxis,
                      style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF121212), height: 1.0),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Button
          Positioned(
            bottom: 2,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging(verticalAxis, -verticalDelta),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              child: Container(
                width: 36,
                height: 36,
                color: Colors.transparent,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      verticalAxis,
                      style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF121212), height: 1.0),
                    ),
                    const Icon(Icons.keyboard_arrow_down, size: 12, color: Color(0xFF707075)),
                  ],
                ),
              ),
            ),
          ),

          // Left Button
          Positioned(
            left: 2,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging(horizontalAxis, -horizontalDelta),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              child: Container(
                width: 36,
                height: 36,
                color: Colors.transparent,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.keyboard_arrow_left, size: 12, color: Color(0xFF707075)),
                    const SizedBox(width: 2),
                    Text(
                      horizontalAxis,
                      style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF121212)),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Right Button
          Positioned(
            right: 2,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging(horizontalAxis, horizontalDelta),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              child: Container(
                width: 36,
                height: 36,
                color: Colors.transparent,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      horizontalAxis,
                      style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF121212)),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.keyboard_arrow_right, size: 12, color: Color(0xFF707075)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurvedRzArcNew() {
    return SizedBox(
      width: 140,
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Positioned.fill(
            child: CustomPaint(
              painter: CurvedArcPainter(),
            ),
          ),
          // Left button (RZ dec)
          Positioned(
            left: 8,
            top: 8,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging('RZ', -2.0),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              child: const SizedBox(
                width: 32,
                height: 32,
                child: Center(
                  child: Text('RZ', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                ),
              ),
            ),
          ),
          // Center: Red-ring
          _buildRedRingCenter(size: 20),
          // Right button (RZ inc)
          Positioned(
            right: 8,
            top: 8,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging('RZ', 2.0),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              child: const SizedBox(
                width: 32,
                height: 32,
                child: Center(
                  child: Text('RZ', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomLeftReadouts() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E2E6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Text(
            'Translation',
            style: TextStyle(color: Color(0xFF121212), fontSize: 11, fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 12),
          _buildReadoutField('X', _tcp['X']!.toStringAsFixed(3), 'mm'),
          const SizedBox(width: 8),
          _buildReadoutField('Y', _tcp['Y']!.toStringAsFixed(3), 'mm'),
          const SizedBox(width: 8),
          _buildReadoutField('Z', _tcp['Z']!.toStringAsFixed(3), 'mm'),
          const SizedBox(width: 16),
          const Text(
            'Rotation',
            style: TextStyle(color: Color(0xFF121212), fontSize: 11, fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 12),
          _buildReadoutField('RX', _tcp['RX']!.toStringAsFixed(3), '°'),
          const SizedBox(width: 8),
          _buildReadoutField('RY', _tcp['RY']!.toStringAsFixed(3), '°'),
          const SizedBox(width: 8),
          _buildReadoutField('RZ', _tcp['RZ']!.toStringAsFixed(3), '°'),
        ],
      ),
    );
  }

  Widget _buildReadoutField(String label, String value, String unit) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: const TextStyle(color: Color(0xFF555555), fontSize: 9, fontWeight: FontWeight.bold),
        ),
        Container(
          width: 50,
          height: 20,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0xFFD2D2D6)),
          ),
          child: Center(
            child: Text(
              value,
              style: const TextStyle(
                color: Color(0xFF121212),
                fontSize: 9,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        Text(
          unit,
          style: const TextStyle(color: Color(0xFF707075), fontSize: 8),
        ),
      ],
    );
  }

  Widget _buildMovingSpeedOverlay() {
    return Row(
      children: [
        const Text(
          'Moving speed',
          style: TextStyle(
            color: Color(0xFF555555),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4.0,
              activeTrackColor: const Color(0xFFD92B2B),
              inactiveTrackColor: const Color(0xFF9E9EA6),
              thumbColor: const Color(0xFFD92B2B),
              overlayColor: const Color(0xFFD92B2B).withOpacity(0.12),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            ),
            child: Slider(
              value: _jogSpeed,
              min: 1.0,
              max: 100.0,
              onChanged: (val) {
                setState(() {
                  _jogSpeed = val;
                });
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildManualRightOverlays() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // 1. Top right Step selector
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            const Text(
              'Step: ',
              style: TextStyle(color: Color(0xFF555555), fontSize: 11, fontWeight: FontWeight.bold),
            ),
            const SizedBox(width: 4),
            _buildStepDropdown(),
            const SizedBox(width: 4),
            const Text(
              '°',
              style: TextStyle(color: Color(0xFF707075), fontSize: 10),
            ),
          ],
        ),
        const Spacer(),

        // 2. Joints 6 down to 1
        ...List.generate(6, (i) {
          final index = 5 - i; // Row Joint 6 is at the top, Joint 1 at the bottom
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6.0),
            child: _buildJointJogRow(index),
          );
        }),
        const Spacer(),
      ],
    );
  }

  Widget _buildJointJogRow(int index) {
    final label = 'Joint ${index + 1}';
    final val = _joints[index];

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        // Left: Label on top of text box
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: Color(0xFF555555), fontSize: 10, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Container(
                  width: 54,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFD2D2D6)),
                  ),
                  child: Center(
                    child: Text(
                      val.toStringAsFixed(3),
                      style: const TextStyle(
                        color: Color(0xFF121212),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                const Text(
                  '°',
                  style: TextStyle(color: Color(0xFF707075), fontSize: 9),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(width: 8),

        // Right: Jog Capsule
        _buildNeomorphicCapsule(
          width: 90,
          height: 34,
          borderRadius: 17,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Dec button
              GestureDetector(
                onTapDown: (_) => _jogJoint(index, _stepping == 'Continuous' ? -1.0 : -double.parse(_stepping)),
                child: Container(
                  width: 28,
                  height: 28,
                  color: Colors.transparent,
                  child: const Center(
                    child: Icon(Icons.keyboard_arrow_left, size: 14, color: Color(0xFF707075)),
                  ),
                ),
              ),
              // Center red ring
              _buildRedRingCenter(size: 16),
              // Inc button
              GestureDetector(
                onTapDown: (_) => _jogJoint(index, _stepping == 'Continuous' ? 1.0 : double.parse(_stepping)),
                child: Container(
                  width: 28,
                  height: 28,
                  color: Colors.transparent,
                  child: const Center(
                    child: Icon(Icons.keyboard_arrow_right, size: 14, color: Color(0xFF707075)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildManualCenterBottomOverlays() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Gizmo + Reverse direction button
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 50,
              height: 50,
              child: CustomPaint(painter: AxisCubePainter()),
            ),
            const SizedBox(width: 12),
            _buildReverseDirectionButton(),
          ],
        ),
        const SizedBox(height: 6),
        // Collapse arrow and JAKA logo
        Column(
          children: [
            const Icon(Icons.keyboard_arrow_down, color: Color(0xFF707075), size: 24),
            const SizedBox(height: 2),
            const Text(
              'JAKA',
              style: TextStyle(
                color: Color(0xFFD92B2B), // Bold JAKA red
                fontFamily: 'Outfit',
                fontWeight: FontWeight.w900,
                fontSize: 16,
                letterSpacing: 2.0,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReverseDirectionButton() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFD92B2B), width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              'Z',
              style: TextStyle(color: Color(0xFFD92B2B), fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
          Container(
            width: 1.0,
            height: 20,
            color: const Color(0xFFD92B2B),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              'Reverse Direction',
              style: TextStyle(color: Color(0xFFD92B2B), fontSize: 11, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // --- Viewport Card Widget ---
  Widget _buildViewportCard() {
    final baseUrl = ref.watch(controllerUrlProvider);
    final activeProject = ref.watch(activeProjectProvider);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD2D2D6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 1. JointStateVisualizer
          Positioned.fill(
            child: JointStateVisualizer(
              robotModel: activeProject?.robotModel ?? 'jaka_zu5',
              endEffector: activeProject?.endEffector ?? 'smal',
              telemetryWsUrl: baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/telemetry',
              showHeader: false,
            ),
          ),
          // 2. Floating Title & Left Buttons
          Positioned(
            left: 12,
            top: 12,
            child: _buildLeftFloatingControls(),
          ),
          // 3. Floating Dropdowns on Top Right
          Positioned(
            right: 12,
            top: 12,
            child: _buildTopRightFloatingControls(),
          ),
          // 4. Coordinates overlay on bottom center
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: _buildCartesianOverlayBar(),
          ),
          // 5. Compass Gizmo on bottom right
          Positioned(
            right: 20,
            bottom: 64,
            child: _buildCompassGizmo(),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftFloatingControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Title Box
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 3,
                offset: const Offset(0, 1.5),
              )
            ],
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Floating',
                style: TextStyle(
                  color: Color(0xFF555555),
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Jogging',
                style: TextStyle(
                  color: Color(0xFF555555),
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Factory, Open, Safe buttons
        _buildLeftSquareButton(LucideIcons.building, 'Factory'),
        const SizedBox(height: 8),
        _buildLeftSquareButton(LucideIcons.folderOpen, 'Open'),
        const SizedBox(height: 8),
        _buildLeftSquareButton(LucideIcons.shieldCheck, 'Safe'),
      ],
    );
  }

  Widget _buildLeftSquareButton(IconData icon, String label) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 3,
            offset: const Offset(0, 1.5),
          )
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF555555)),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF555555),
              fontSize: 8,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopRightFloatingControls() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Coordinate select dropdown
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 3,
              )
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: Color(0xFFD92B2B),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(LucideIcons.globe, size: 11, color: Colors.white),
                ),
              ),
              const SizedBox(width: 6),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _coordSystem,
                  style: const TextStyle(color: Color(0xFF121212), fontSize: 11, fontWeight: FontWeight.bold),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _coordSystem = val;
                      });
                    }
                  },
                  items: ['World', 'Joint', 'Tool'].map((sys) => DropdownMenuItem(
                    value: sys,
                    child: Text('$sys Coordi...'),
                  )).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Tool select dropdown
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 3,
              )
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.pocketKnife, size: 14, color: Color(0xFF121212)),
              const SizedBox(width: 4),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: 'smal',
                  style: const TextStyle(color: Color(0xFF121212), fontSize: 11, fontWeight: FontWeight.bold),
                  onChanged: (val) {},
                  items: ['smal', 'none'].map((t) => DropdownMenuItem(
                    value: t,
                    child: Text(t),
                  )).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Compass button
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 3,
              )
            ],
          ),
          child: IconButton(
            icon: const Icon(LucideIcons.compass, size: 14, color: Color(0xFF555555)),
            padding: EdgeInsets.zero,
            onPressed: () {},
          ),
        ),
        const SizedBox(width: 8),
        // Tool dragging exit toggle
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 3,
              )
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Tool Dragging : ',
                style: TextStyle(color: Color(0xFF707075), fontSize: 10, fontWeight: FontWeight.bold),
              ),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _toolDragging = !_toolDragging;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _toolDragging ? const Color(0xFF2EA85C).withOpacity(0.12) : const Color(0xFFECECEF),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: _toolDragging ? const Color(0xFF2EA85C) : const Color(0xFFD2D2D6)),
                  ),
                  child: Text(
                    _toolDragging ? 'Active' : 'Exit',
                    style: TextStyle(
                      color: _toolDragging ? const Color(0xFF2EA85C) : const Color(0xFF121212),
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCartesianOverlayBar() {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 6,
            offset: const Offset(0, 3),
          )
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildCoordinateOverlayItem('X', '${_tcp['X']}', 'mm'),
          _buildCoordinateOverlayItem('Y', '${_tcp['Y']}', 'mm'),
          _buildCoordinateOverlayItem('Z', '${_tcp['Z']}', 'mm'),
          _buildCoordinateOverlayItem('RX', '${_tcp['RX']}', '°'),
          _buildCoordinateOverlayItem('RY', '${_tcp['RY']}', '°'),
          _buildCoordinateOverlayItem('RZ', '${_tcp['RZ']}', '°'),
        ],
      ),
    );
  }

  Widget _buildCoordinateOverlayItem(String label, String val, String unit) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            color: Color(0xFF1F6FEB),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '$label : ',
          style: const TextStyle(
            color: Color(0xFF707075),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          '$val$unit',
          style: const TextStyle(
            color: Color(0xFF121212),
            fontSize: 11,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }

  Widget _buildCompassGizmo() {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFF11111B).withOpacity(0.6),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white24),
      ),
      child: const Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(LucideIcons.compass, size: 24, color: Colors.white70),
            Text(
              'Z',
              style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  // --- Joint Jogger Tab Card Widget ---
  Widget _buildJointJoggerCard() {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final cardBg = isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFFFFFFF);
    final borderCol = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);
    final textCol = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextCol = isDarkMode ? Colors.grey : const Color(0xFF555555);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        children: [
          // Tab Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isDarkMode ? const Color(0xFF11111B) : const Color(0xFFECECEF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    _buildTabButton('Joint', _selectedTab == 'Joint'),
                    const SizedBox(width: 4),
                    _buildTabButton('Parameter', _selectedTab == 'Parameter'),
                  ],
                ),
              ),
              Row(
                children: [
                  Text(
                    'Stepping(°) : ',
                    style: TextStyle(color: subtextCol, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: isDarkMode ? const Color(0xFF11111B) : const Color(0xFFF0F0F4),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: borderCol),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _stepping,
                        dropdownColor: isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFFFFFFF),
                        style: TextStyle(color: textCol, fontSize: 11, fontWeight: FontWeight.bold),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _stepping = val;
                            });
                          }
                        },
                        items: ['Continuous', '0.01', '0.1', '1.0', '10.0'].map((opt) => DropdownMenuItem(
                          value: opt,
                          child: Text(opt),
                        )).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Spacer(),
          // Joint wedges
          if (_selectedTab == 'Joint')
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(6, (index) {
                final label = 'J${index + 1}';
                final val = _joints[index];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${val.toStringAsFixed(3)}°',
                      style: TextStyle(
                        color: textCol,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 6),
                    JointJogWedge(
                      label: label,
                      value: val,
                      onIncrement: () => _jogJoint(index, _stepping == 'Continuous' ? 1.0 : double.parse(_stepping)),
                      onDecrement: () => _jogJoint(index, _stepping == 'Continuous' ? -1.0 : -double.parse(_stepping)),
                    ),
                  ],
                );
              }),
            )
          else
            Center(
              child: Text(
                'Joint Parameter settings & configuration values',
                style: TextStyle(color: subtextCol, fontSize: 12),
              ),
            ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildTabButton(String text, bool isActive) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedTab = text;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? (isDarkMode ? const Color(0xFF1E1E2E) : Colors.white) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  )
                ]
              : [],
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isActive ? (isDarkMode ? Colors.white : const Color(0xFF121212)) : Colors.grey,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // --- Cartesian Jogger Card Widget ---
  Widget _buildCartesianJoggerCard() {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final cardBg = isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFFFFFFF);
    final borderCol = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);
    final textCol = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextCol = isDarkMode ? Colors.grey : const Color(0xFF555555);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Cartesian :',
                style: TextStyle(color: textCol, fontSize: 14, fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  Text(
                    'Stepping(mm) : ',
                    style: TextStyle(color: subtextCol, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                  Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: isDarkMode ? const Color(0xFF11111B) : const Color(0xFFF0F0F4),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: borderCol),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _stepping,
                        dropdownColor: isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFFFFFFF),
                        style: TextStyle(color: textCol, fontSize: 10, fontWeight: FontWeight.bold),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _stepping = val;
                            });
                          }
                        },
                        items: ['Continuous', '0.01', '0.1', '1.0', '10.0'].map((opt) => DropdownMenuItem(
                          value: opt,
                          child: Text(opt),
                        )).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          // Z Capsule & Diamond X/Y Pad
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildVerticalZCapsule(),
              _buildDiamondDirectionPad(),
            ],
          ),
          const SizedBox(height: 20),
          // RZ Bone Capsule
          Center(
            child: _buildBoneCapsule(
              label: 'RZ',
              onDec: () => _jogTcp('RZ', -2.0),
              onInc: () => _jogTcp('RZ', 2.0),
            ),
          ),
          const SizedBox(height: 16),
          // Slanted RX/RY block
          _buildSlantedBlock(),
          const Spacer(),
          // Speed override section
          _buildSpeedSection(),
        ],
      ),
    );
  }

  Widget _buildVerticalZCapsule() {
    return _buildNeomorphicCapsule(
      width: 50,
      height: 140,
      borderRadius: 25,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Z+ button
          GestureDetector(
            onTapDown: (_) => _startTcpJogging('Z', 5.0),
            onTapUp: (_) => _stopTcpJogging(),
            onTapCancel: () => _stopTcpJogging(),
            child: Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: Color(0xFFF0F0F4),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFD0D0D6),
                    offset: Offset(1.5, 1.5),
                    blurRadius: 3,
                  ),
                  BoxShadow(
                    color: Colors.white,
                    offset: Offset(-1.5, -1.5),
                    blurRadius: 3,
                  ),
                ],
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('▲', style: TextStyle(fontSize: 8, color: Color(0xFF707075), height: 1.0)),
                  SizedBox(height: 2),
                  Text('Z+', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                ],
              ),
            ),
          ),
          // Z- button
          GestureDetector(
            onTapDown: (_) => _startTcpJogging('Z', -5.0),
            onTapUp: (_) => _stopTcpJogging(),
            onTapCancel: () => _stopTcpJogging(),
            child: Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: Color(0xFFF0F0F4),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFD0D0D6),
                    offset: Offset(1.5, 1.5),
                    blurRadius: 3,
                  ),
                  BoxShadow(
                    color: Colors.white,
                    offset: Offset(-1.5, -1.5),
                    blurRadius: 3,
                  ),
                ],
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Z-', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                  SizedBox(height: 2),
                  Text('▼', style: TextStyle(fontSize: 8, color: Color(0xFF707075), height: 1.0)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDiamondDirectionPad() {
    return SizedBox(
      width: 150,
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Rotated background plate
          Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: 108,
              height: 108,
              decoration: BoxDecoration(
                color: const Color(0xFFF0F0F4),
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0xFFD0D0D6),
                    offset: Offset(3, 3),
                    blurRadius: 5,
                  ),
                  BoxShadow(
                    color: Colors.white,
                    offset: Offset(-3, -3),
                    blurRadius: 5,
                  ),
                ],
              ),
            ),
          ),
          // Center circle recess
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFFF0F0F4),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFE2E2E6), width: 1.5),
            ),
          ),
          // Y+ Button (Top)
          Positioned(
            top: 14,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging('Y', 5.0),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              behavior: HitTestBehavior.opaque,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('▲', style: TextStyle(fontSize: 10, color: Color(0xFF707075), height: 1.0)),
                    SizedBox(height: 2),
                    Text('Y+', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                  ],
                ),
              ),
            ),
          ),
          // Y- Button (Bottom)
          Positioned(
            bottom: 14,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging('Y', -5.0),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              behavior: HitTestBehavior.opaque,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Y-', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                    SizedBox(height: 2),
                    Text('▼', style: TextStyle(fontSize: 10, color: Color(0xFF707075), height: 1.0)),
                  ],
                ),
              ),
            ),
          ),
          // X- Button (Left)
          Positioned(
            left: 14,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging('X', -5.0),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              behavior: HitTestBehavior.opaque,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('◀', style: TextStyle(fontSize: 10, color: Color(0xFF707075))),
                    SizedBox(width: 3),
                    Text('X-', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                  ],
                ),
              ),
            ),
          ),
          // X+ Button (Right)
          Positioned(
            right: 14,
            child: GestureDetector(
              onTapDown: (_) => _startTcpJogging('X', 5.0),
              onTapUp: (_) => _stopTcpJogging(),
              onTapCancel: () => _stopTcpJogging(),
              behavior: HitTestBehavior.opaque,
              child: const SizedBox(
                width: 40,
                height: 40,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('X+', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF121212))),
                    SizedBox(width: 3),
                    Text('▶', style: TextStyle(fontSize: 10, color: Color(0xFF707075))),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBoneCapsule({
    required String label,
    required VoidCallback onDec,
    required VoidCallback onInc,
  }) {
    return Container(
      width: 200,
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F0F4),
        borderRadius: BorderRadius.circular(23),
        boxShadow: const [
          BoxShadow(
            color: Color(0xFFD0D0D6),
            offset: Offset(2, 2),
            blurRadius: 4,
          ),
          BoxShadow(
            color: Colors.white,
            offset: Offset(-2, -2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Decrement button
          GestureDetector(
            onTapDown: (_) => _startTcpJogging(label, -2.0),
            onTapUp: (_) => _stopTcpJogging(),
            onTapCancel: () => _stopTcpJogging(),
            child: Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: Color(0xFFF0F0F4),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFD0D0D6),
                    offset: Offset(1.5, 1.5),
                    blurRadius: 3,
                  ),
                  BoxShadow(
                    color: Colors.white,
                    offset: Offset(-1.5, -1.5),
                    blurRadius: 3,
                  ),
                ],
              ),
              child: const Icon(LucideIcons.minus, size: 14, color: Color(0xFF707075)),
            ),
          ),
          // Label
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF333344),
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          // Increment button
          GestureDetector(
            onTapDown: (_) => _startTcpJogging(label, 2.0),
            onTapUp: (_) => _stopTcpJogging(),
            onTapCancel: () => _stopTcpJogging(),
            child: Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: Color(0xFFF0F0F4),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0xFFD0D0D6),
                    offset: Offset(1.5, 1.5),
                    blurRadius: 3,
                  ),
                  BoxShadow(
                    color: Colors.white,
                    offset: Offset(-1.5, -1.5),
                    blurRadius: 3,
                  ),
                ],
              ),
              child: const Icon(LucideIcons.plus, size: 14, color: Color(0xFF707075)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlantedBlock() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildSlantedBoneCapsule(label: 'RX', angle: -0.3),
        const SizedBox(width: 8),
        const SizedBox(
          width: 70,
          height: 70,
          child: CustomPaint(painter: AxisCubePainter()),
        ),
        const SizedBox(width: 8),
        _buildSlantedBoneCapsule(label: 'RY', angle: 0.3),
      ],
    );
  }

  Widget _buildSlantedBoneCapsule({
    required String label,
    required double angle,
  }) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final baseColor = isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFF0F0F4);
    final shadowColor = isDarkMode ? Colors.black.withOpacity(0.5) : const Color(0xFFD0D0D6);
    final highlightColor = isDarkMode ? const Color(0xFF3E3E4E).withOpacity(0.4) : Colors.white;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.rotate(
          angle: angle,
          child: Container(
            width: 38,
            height: 100,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: baseColor,
              borderRadius: BorderRadius.circular(19),
              boxShadow: [
                BoxShadow(
                  color: shadowColor,
                  offset: const Offset(2, 2),
                  blurRadius: 4,
                ),
                BoxShadow(
                  color: highlightColor,
                  offset: const Offset(-2, -2),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTapDown: (_) => _startTcpJogging(label, 2.0),
                  onTapUp: (_) => _stopTcpJogging(),
                  onTapCancel: () => _stopTcpJogging(),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: baseColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: shadowColor.withOpacity(0.6),
                          offset: const Offset(1, 1),
                          blurRadius: 2,
                        ),
                        BoxShadow(
                          color: highlightColor,
                          offset: const Offset(-1, -1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                    child: Transform.rotate(
                      angle: -angle,
                      child: const Icon(LucideIcons.plus, size: 12, color: Color(0xFF707075)),
                    ),
                  ),
                ),
                GestureDetector(
                  onTapDown: (_) => _startTcpJogging(label, -2.0),
                  onTapUp: (_) => _stopTcpJogging(),
                  onTapCancel: () => _stopTcpJogging(),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: baseColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: shadowColor.withOpacity(0.6),
                          offset: const Offset(1, 1),
                          blurRadius: 2,
                        ),
                        BoxShadow(
                          color: highlightColor,
                          offset: const Offset(-1, -1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                    child: Transform.rotate(
                      angle: -angle,
                      child: const Icon(LucideIcons.minus, size: 12, color: Color(0xFF707075)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            color: isDarkMode ? Colors.white70 : const Color(0xFF707075),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildSpeedSection() {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final textCol = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextCol = isDarkMode ? Colors.grey : const Color(0xFF555555);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'Speed',
          style: TextStyle(color: textCol, fontSize: 11, fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3.0,
                  activeTrackColor: const Color(0xFFD92B2B),
                  inactiveTrackColor: isDarkMode ? const Color(0xFF313244) : const Color(0xFFD2D2D6),
                  thumbColor: const Color(0xFFFFFFFF),
                  overlayColor: const Color(0xFFD92B2B).withOpacity(0.12),
                  thumbShape: const NeomorphicSliderThumbShape(),
                ),
                child: Slider(
                  value: _jogSpeed,
                  min: 1.0,
                  max: 100.0,
                  onChanged: (val) {
                    setState(() {
                      _jogSpeed = val;
                    });
                  },
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  const SizedBox(width: 16),
                  Text('1 5', style: TextStyle(color: subtextCol, fontSize: 8, fontFamily: 'monospace')),
                  const Spacer(flex: 20),
                  Text('20', style: TextStyle(color: subtextCol, fontSize: 8, fontFamily: 'monospace')),
                  const Spacer(flex: 30),
                  Text('50', style: TextStyle(color: subtextCol, fontSize: 8, fontFamily: 'monospace')),
                  const Spacer(flex: 50),
                  Text('100', style: TextStyle(color: subtextCol, fontSize: 8, fontFamily: 'monospace')),
                  const SizedBox(width: 16),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isDarkMode ? const Color(0xFF11111B) : const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${_jogSpeed.toInt()}',
                style: TextStyle(
                  color: textCol,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '%',
                style: TextStyle(color: subtextCol, fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNeomorphicCapsule({
    required Widget child,
    double? width,
    double? height,
    double borderRadius = 20,
  }) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final baseColor = isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFF0F0F4);
    final shadowColor = isDarkMode ? Colors.black.withOpacity(0.5) : const Color(0xFFD0D0D6);
    final highlightColor = isDarkMode ? const Color(0xFF3E3E4E).withOpacity(0.4) : Colors.white;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            offset: const Offset(3, 3),
            blurRadius: 6,
          ),
          BoxShadow(
            color: highlightColor,
            offset: const Offset(-3, -3),
            blurRadius: 6,
          ),
        ],
      ),
      child: child,
    );
  }
}

// --- Neomorphic slider thumb shape ---
class NeomorphicSliderThumbShape extends SliderComponentShape {
  const NeomorphicSliderThumbShape();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) {
    return const Size(36, 20);
  }

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final Canvas canvas = context.canvas;
    final double width = 32.0;
    final double height = 18.0;
    final Rect rect = Rect.fromCenter(center: center, width: width, height: height);
    final RRect rrect = RRect.fromRectAndRadius(rect, const Radius.circular(9.0));

    final Paint shadowPaint = Paint()
      ..color = const Color(0xFFB0B0B5).withOpacity(0.6)
      ..imageFilter = ui.ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5);
    canvas.drawRRect(rrect.shift(const Offset(1, 1)), shadowPaint);

    final Paint highlightPaint = Paint()
      ..color = Colors.white
      ..imageFilter = ui.ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5);
    canvas.drawRRect(rrect.shift(const Offset(-1, -1)), highlightPaint);

    canvas.drawRRect(rrect, Paint()..color = const Color(0xFFF0F0F4));

    final Paint arrowPaint = Paint()
      ..color = const Color(0xFF707075)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final Path path = Path();
    path.moveTo(center.dx - 4, center.dy - 3);
    path.lineTo(center.dx - 7, center.dy);
    path.lineTo(center.dx - 4, center.dy + 3);
    path.moveTo(center.dx + 4, center.dy - 3);
    path.lineTo(center.dx + 7, center.dy);
    path.lineTo(center.dx + 4, center.dy + 3);

    canvas.drawPath(path, arrowPaint);
  }
}

// --- Neomorphic J1-J6 Joint Jog Widget ---
class JointJogWedge extends StatefulWidget {
  final String label;
  final double value;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const JointJogWedge({
    super.key,
    required this.label,
    required this.value,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  State<JointJogWedge> createState() => _JointJogWedgeState();
}

class _JointJogWedgeState extends State<JointJogWedge> {
  bool _isPlusPressed = false;
  bool _isMinusPressed = false;
  Timer? _jogTimer;

  void _startJogging(bool isIncrement) {
    _jogTimer?.cancel();
    _jogTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (isIncrement) {
        widget.onIncrement();
      } else {
        widget.onDecrement();
      }
    });
    if (isIncrement) {
      widget.onIncrement();
    } else {
      widget.onDecrement();
    }
  }

  void _stopJogging() {
    _jogTimer?.cancel();
    setState(() {
      _isPlusPressed = false;
      _isMinusPressed = false;
    });
  }

  @override
  void dispose() {
    _jogTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (details) {
        final Offset localOffset = details.localPosition;
        final Offset center = const Offset(80, 80);
        final double dx = localOffset.dx - center.dx;
        final double dy = localOffset.dy - center.dy;
        final double d = math.sqrt(dx * dx + dy * dy);
        double theta = math.atan2(dy, dx);
        if (theta < 0) theta += 2 * math.pi;

        final double rInner = 44.0;
        final double rOuter = 72.0;

        if (d >= rInner && d <= rOuter) {
          if (theta >= 225 * math.pi / 180 && theta <= 268 * math.pi / 180) {
            setState(() => _isPlusPressed = true);
            _startJogging(true);
          } else if (theta >= 180 * math.pi / 180 && theta <= 222 * math.pi / 180) {
            setState(() => _isMinusPressed = true);
            _startJogging(false);
          }
        }
      },
      onTapUp: (_) => _stopJogging(),
      onTapCancel: () => _stopJogging(),
      child: CustomPaint(
        size: const Size(90, 90),
        painter: JointWedgePainter(
          label: widget.label,
          isPlusPressed: _isPlusPressed,
          isMinusPressed: _isMinusPressed,
        ),
      ),
    );
  }
}

class JointWedgePainter extends CustomPainter {
  final String label;
  final bool isPlusPressed;
  final bool isMinusPressed;

  JointWedgePainter({
    required this.label,
    required this.isPlusPressed,
    required this.isMinusPressed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Offset center = Offset(w - 10, h - 10);
    final double rOuter = 72.0;
    final double rInner = 44.0;
    final double rMid = (rOuter + rInner) / 2;

    final Color baseColor = const Color(0xFFF0F0F4);
    final Color shadowColor = const Color(0xFFD0D0D6);
    final Color highlightColor = Colors.white;

    void drawSegment(double startAngle, double sweepAngle, bool isPressed) {
      final Path path = Path();
      path.moveTo(
        center.dx + rInner * math.cos(startAngle),
        center.dy + rInner * math.sin(startAngle),
      );
      path.lineTo(
        center.dx + rOuter * math.cos(startAngle),
        center.dy + rOuter * math.sin(startAngle),
      );
      path.arcTo(
        Rect.fromCircle(center: center, radius: rOuter),
        startAngle,
        sweepAngle,
        false,
      );
      path.lineTo(
        center.dx + rInner * math.cos(startAngle + sweepAngle),
        center.dy + rInner * math.sin(startAngle + sweepAngle),
      );
      path.arcTo(
        Rect.fromCircle(center: center, radius: rInner),
        startAngle + sweepAngle,
        -sweepAngle,
        false,
      );
      path.close();

      if (isPressed) {
        canvas.drawPath(path, Paint()..color = baseColor);
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFC8C8CF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      } else {
        canvas.save();
        canvas.translate(1.5, 1.5);
        canvas.drawPath(path, Paint()..color = shadowColor.withOpacity(0.8)..imageFilter = ui.ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5));
        canvas.restore();

        canvas.save();
        canvas.translate(-1.5, -1.5);
        canvas.drawPath(path, Paint()..color = highlightColor..imageFilter = ui.ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5));
        canvas.restore();

        canvas.drawPath(path, Paint()..color = baseColor);
      }
    }

    drawSegment(228 * math.pi / 180, 40 * math.pi / 180, isPlusPressed);
    drawSegment(182 * math.pi / 180, 40 * math.pi / 180, isMinusPressed);

    final Paint linePaint = Paint()
      ..color = const Color(0xFF707075)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: rMid),
      222 * math.pi / 180,
      6 * math.pi / 180,
      false,
      linePaint,
    );

    final double arrowAngle = 225 * math.pi / 180;
    final Offset arrowCenter = Offset(center.dx + rMid * math.cos(arrowAngle), center.dy + rMid * math.sin(arrowAngle));
    canvas.drawCircle(arrowCenter, 1.5, Paint()..color = const Color(0xFF707075));

    final double upperMidAngle = 248 * math.pi / 180;
    final Offset upperArrowCenter = Offset(center.dx + rMid * math.cos(upperMidAngle), center.dy + rMid * math.sin(upperMidAngle));
    final double tangentUpper = upperMidAngle + math.pi / 2;
    _drawArrow(canvas, upperArrowCenter, tangentUpper, 4.0, const Color(0xFF121212));

    final double lowerMidAngle = 202 * math.pi / 180;
    final Offset lowerArrowCenter = Offset(center.dx + rMid * math.cos(lowerMidAngle), center.dy + rMid * math.sin(lowerMidAngle));
    final double tangentLower = lowerMidAngle - math.pi / 2;
    _drawArrow(canvas, lowerArrowCenter, tangentLower, 4.0, const Color(0xFF121212));

    final textPainter = TextPainter(
      text: TextSpan(
        text: '✓ $label',
        style: const TextStyle(
          color: Color(0xFF121212),
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(canvas, Offset(center.dx - 22 - textPainter.width / 2, center.dy - 22 - textPainter.height / 2));
  }

  void _drawArrow(Canvas canvas, Offset position, double angle, double length, Color color) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final Path path = Path();
    path.moveTo(
      position.dx - length * math.cos(angle),
      position.dy - length * math.sin(angle),
    );
    path.lineTo(
      position.dx + length * math.cos(angle),
      position.dy + length * math.sin(angle),
    );
    path.moveTo(
      position.dx + length * math.cos(angle),
      position.dy + length * math.sin(angle),
    );
    path.lineTo(
      position.dx + (length - 3) * math.cos(angle) + 2.5 * math.cos(angle + math.pi / 2),
      position.dy + (length - 3) * math.sin(angle) + 2.5 * math.sin(angle + math.pi / 2),
    );
    path.moveTo(
      position.dx + length * math.cos(angle),
      position.dy + length * math.sin(angle),
    );
    path.lineTo(
      position.dx + (length - 3) * math.cos(angle) + 2.5 * math.cos(angle - math.pi / 2),
      position.dy + (length - 3) * math.sin(angle) + 2.5 * math.sin(angle - math.pi / 2),
    );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant JointWedgePainter oldDelegate) {
    return oldDelegate.label != label ||
        oldDelegate.isPlusPressed != isPlusPressed ||
        oldDelegate.isMinusPressed != isMinusPressed;
  }
}

// --- Isometric 3D Coordinate Axis Cube Widget ---
class AxisCubePainter extends CustomPainter {
  const AxisCubePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;

    final Paint redPaint = Paint()..color = const Color(0xFFD92B2B)..strokeWidth = 1.5..strokeCap = StrokeCap.round;
    final Paint greenPaint = Paint()..color = const Color(0xFF2EA85C)..strokeWidth = 1.5..strokeCap = StrokeCap.round;
    final Paint bluePaint = Paint()..color = const Color(0xFF1F6FEB)..strokeWidth = 1.5..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(cx, cy), Offset(cx, cy - 22), bluePaint);
    _drawArrowHead(canvas, Offset(cx, cy - 22), -math.pi / 2, const Color(0xFF1F6FEB));

    canvas.drawLine(Offset(cx, cy), Offset(cx + 18, cy + 10), redPaint);
    _drawArrowHead(canvas, Offset(cx + 18, cy + 10), math.pi / 6, const Color(0xFFD92B2B));

    canvas.drawLine(Offset(cx, cy), Offset(cx - 18, cy + 10), greenPaint);
    _drawArrowHead(canvas, Offset(cx - 18, cy + 10), 5 * math.pi / 6, const Color(0xFF2EA85C));

    final Paint cubePaint = Paint()
      ..color = const Color(0xFFECECEF)
      ..style = PaintingStyle.fill;
    final Paint cubeStroke = Paint()
      ..color = const Color(0xFF707075)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    final Path topFace = Path()
      ..moveTo(cx, cy - 6)
      ..lineTo(cx + 8, cy - 2)
      ..lineTo(cx, cy + 2)
      ..lineTo(cx - 8, cy - 2)
      ..close();
    canvas.drawPath(topFace, cubePaint);
    canvas.drawPath(topFace, cubeStroke);

    final Path leftFace = Path()
      ..moveTo(cx - 8, cy - 2)
      ..lineTo(cx, cy + 2)
      ..lineTo(cx, cy + 10)
      ..lineTo(cx - 8, cy + 6)
      ..close();
    canvas.drawPath(leftFace, Paint()..color = const Color(0xFFDCDCE0));
    canvas.drawPath(leftFace, cubeStroke);

    final Path rightFace = Path()
      ..moveTo(cx, cy + 2)
      ..lineTo(cx + 8, cy - 2)
      ..lineTo(cx + 8, cy + 6)
      ..lineTo(cx, cy + 10)
      ..close();
    canvas.drawPath(rightFace, Paint()..color = const Color(0xFFC0C0C6));
    canvas.drawPath(rightFace, cubeStroke);
  }

  void _drawArrowHead(Canvas canvas, Offset tip, double angle, Color color) {
    final Paint paint = Paint()..color = color..style = PaintingStyle.fill;
    final Path path = Path();
    path.moveTo(tip.dx, tip.dy);
    path.lineTo(
      tip.dx - 4 * math.cos(angle - math.pi / 6),
      tip.dy - 4 * math.sin(angle - math.pi / 6),
    );
    path.lineTo(
      tip.dx - 4 * math.cos(angle + math.pi / 6),
      tip.dy - 4 * math.sin(angle + math.pi / 6),
    );
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class CurvedArcPainter extends CustomPainter {
  const CurvedArcPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    
    final Path path = Path();
    path.moveTo(0, h - 8);
    path.quadraticBezierTo(w / 2, -12, w, h - 8);
    path.lineTo(w - 12, h + 12);
    path.quadraticBezierTo(w / 2, 4, 12, h + 12);
    path.close();
    
    final Paint shadowPaint = Paint()
      ..color = const Color(0xFFD0D0D6)
      ..imageFilter = ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2);
    canvas.drawPath(path.shift(const Offset(2, 2)), shadowPaint);

    final Paint highlightPaint = Paint()
      ..color = Colors.white
      ..imageFilter = ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2);
    canvas.drawPath(path.shift(const Offset(-2, -2)), highlightPaint);

    canvas.drawPath(path, Paint()..color = const Color(0xFFF0F0F4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
