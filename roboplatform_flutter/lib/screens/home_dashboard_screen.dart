// lib/screens/home_dashboard_screen.dart

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../services/providers.dart';
import '../models/runtime_status.dart';
import '../widgets/joint_state_visualizer.dart';
import '../widgets/robot_showcase_visualizer.dart';

class HomeDashboardScreen extends ConsumerStatefulWidget {
  const HomeDashboardScreen({super.key});

  @override
  ConsumerState<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends ConsumerState<HomeDashboardScreen> with TickerProviderStateMixin {
  late TextEditingController _ipController;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  
  // Custom HMI States
  bool _robotPowered = false;
  bool _powering = false;
  bool _robotEnabled = false;
  bool _enabling = false;
  
  // Selected Robot: 'Zu5' | 'Custom Robot'
  String _selectedRobot = 'Zu5';

  @override
  void initState() {
    super.initState();
    _ipController = TextEditingController(text: ref.read(controllerUrlProvider));
    
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );
    
    _animationController.forward();
  }

  @override
  void dispose() {
    _ipController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _togglePower(dynamic activeProject) async {
    if (_powering) return;
    setState(() => _powering = true);
    
    // Simulate high-tech hardware communication delay
    await Future.delayed(const Duration(milliseconds: 1500));
    
    if (mounted) {
      setState(() {
        _powering = false;
        _robotPowered = !_robotPowered;
        // If system turns off, disable jogging too
        if (!_robotPowered) _robotEnabled = false;
      });
    }
  }

  Future<void> _toggleEnable(dynamic activeProject) async {
    if (!_robotPowered || _enabling) return;
    setState(() => _enabling = true);
    
    // Simulate high-tech controller handshake delay
    await Future.delayed(const Duration(milliseconds: 1000));
    
    if (mounted) {
      setState(() {
        _enabling = false;
        _robotEnabled = !_robotEnabled;
      });
    }
  }

  void _showSettingsDialog() {
    final isDarkMode = ref.read(isDarkModeProvider);
    _ipController.text = ref.read(controllerUrlProvider);

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'CONTROLLER SETTINGS',
            style: TextStyle(
              color: isDarkMode ? Colors.white : Colors.black,
              fontFamily: 'Outfit',
              fontWeight: FontWeight.bold,
              fontSize: 14,
              letterSpacing: 1.0,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CONTROLLER ENDPOINT IP ADDRESS',
                style: TextStyle(
                  color: isDarkMode ? Colors.grey[400] : Colors.grey[600],
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _ipController,
                style: TextStyle(
                  color: isDarkMode ? Colors.white : Colors.black,
                  fontFamily: 'monospace',
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: 'e.g. http://10.26.83.57:8000',
                  hintStyle: const TextStyle(color: Colors.grey),
                  filled: true,
                  fillColor: isDarkMode ? const Color(0xFF121212) : const Color(0xFFF4F4F6),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: isDarkMode ? const Color(0xFF2D2D2D) : const Color(0xFFE2E2E6)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFD92B2B), width: 1.5),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCEL', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD92B2B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                final text = _ipController.text.trim();
                if (text.isNotEmpty) {
                  String normalized = text;
                  if (!normalized.startsWith('http://') && !normalized.startsWith('https://')) {
                    normalized = 'http://$normalized';
                  }
                  ref.read(controllerUrlProvider.notifier).state = normalized;
                  ref.invalidate(projectsListProvider);
                  Navigator.pop(context);
                }
              },
              child: const Text('CONNECT', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeProject = ref.watch(activeProjectProvider);
    final statusAsync = ref.watch(runtimeStatusProvider);
    final baseUrl = ref.watch(controllerUrlProvider);
    final status = statusAsync.value;
    final isHalted = ref.watch(isEmergencyHaltedProvider);
    final projectsListAsync = ref.watch(projectsListProvider);
    
    // Theme configurations
    final isDarkMode = ref.watch(isDarkModeProvider);
    final bgColor = isDarkMode ? const Color(0xFF0F0F10) : const Color(0xFFF6F6F9);
    final cardColor = isDarkMode ? const Color(0xFF161618) : Colors.white;
    final textColor = isDarkMode ? Colors.white : const Color(0xFF1E1E1F);
    final subtextColor = isDarkMode ? Colors.grey[400]! : const Color(0xFF6B6D74);
    final borderColor = isDarkMode ? const Color(0xFF242426) : const Color(0xFFE2E2E6);

    return Scaffold(
      backgroundColor: bgColor,
      body: projectsListAsync.when(
        loading: () => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 64,
                height: 64,
                child: CircularProgressIndicator(
                  color: Color(0xFFD92B2B),
                  strokeWidth: 4,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'SCANNING CONTROLLER NETWORK...',
                style: TextStyle(
                  color: subtextColor,
                  fontFamily: 'Outfit',
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  letterSpacing: 2.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Testing socket connection at $baseUrl',
                style: TextStyle(
                  color: subtextColor.withOpacity(0.6),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        error: (error, stack) {
          if (_ipController.text != baseUrl) {
            _ipController.text = baseUrl;
          }
          return Container(
            color: bgColor,
            padding: const EdgeInsets.all(24.0),
            child: Center(
              child: SingleChildScrollView(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 580),
                  padding: const EdgeInsets.all(36.0),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFFD92B2B).withOpacity(0.2), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(isDarkMode ? 0.4 : 0.04),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      )
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD92B2B).withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.unplug,
                          size: 40,
                          color: Color(0xFFD92B2B),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'CONTROLLER DISCONNECTED',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: textColor,
                          fontFamily: 'Outfit',
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Could not communicate with the SMAL active robot controller. '
                        'Please verify the uvicorn network status or configure a new endpoint target.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: subtextColor, fontSize: 13, height: 1.5),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _ipController,
                        style: TextStyle(
                          color: textColor,
                          fontFamily: 'monospace',
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintText: 'e.g. http://10.26.83.57:8000',
                          filled: true,
                          fillColor: isDarkMode ? const Color(0xFF1E1E20) : const Color(0xFFF4F4F6),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFD92B2B), width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD92B2B),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            final text = _ipController.text.trim();
                            if (text.isNotEmpty) {
                              String normalized = text;
                              if (!normalized.startsWith('http://') && !normalized.startsWith('https://')) {
                                normalized = 'http://$normalized';
                              }
                              ref.read(controllerUrlProvider.notifier).state = normalized;
                              ref.invalidate(projectsListProvider);
                            }
                          },
                          child: const Text(
                            'RETRY NETWORK HANDSHAKE',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
        data: (projects) {
          final isConnected = projects.isNotEmpty;
          
          return FadeTransition(
            opacity: _fadeAnimation,
            child: Stack(
              children: [
                // 1. Futuristic volumetric background mesh & floating particles
                Positioned.fill(
                  child: FuturisticLabBackground(isDarkMode: isDarkMode),
                ),

                // 2. Large Central active Robot visualization (occupies the full background)
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 600),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: child,
                    ),
                    child: RobotShowcaseVisualizer(
                      key: ValueKey(_selectedRobot),
                      urdfPath: _selectedRobot == 'Zu5'
                          ? '/api/packages/jaka_description/urdf/jaka_zu5.urdf'
                          : '/api/packages/my_robot_description/urdf/my_robot.urdf',
                    ),
                  ),
                ),

                // 3. Spaced layout container
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40.0, vertical: 24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // A. Premium Operating Environment Top Bar
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Brand plate
                            Row(
                              children: [
                                Image.asset(
                                  'assets/images/logo-nobg.png', 
                                  height: 40,
                                  errorBuilder: (context, error, stack) => Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFD92B2B),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'SMAL',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontFamily: 'Outfit',
                                        fontWeight: FontWeight.w900,
                                        fontSize: 14,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'SMAL ROBOTICS',
                                      style: TextStyle(
                                        color: textColor,
                                        fontFamily: 'Outfit',
                                        fontWeight: FontWeight.w900,
                                        fontSize: 20,
                                        letterSpacing: 1.5,
                                      ),
                                    ),
                                    Text(
                                      'Operating OS v1.0',
                                      style: TextStyle(
                                        color: subtextColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),

                            // Small utility controls
                            Row(
                              children: [
                                // Connection indicator
                                _buildUtilityIndicator(
                                  icon: LucideIcons.network,
                                  label: 'ONLINE',
                                  color: const Color(0xFF2EA85C),
                                  onTap: () => ref.invalidate(projectsListProvider),
                                ),
                                const SizedBox(width: 16),
                                // Settings
                                _buildUtilityButton(
                                  icon: LucideIcons.settings,
                                  onTap: _showSettingsDialog,
                                ),
                                const SizedBox(width: 16),
                                // Logs
                                _buildUtilityButton(
                                  icon: LucideIcons.fileSpreadsheet,
                                  onTap: () {
                                    ref.read(pendantTabProvider.notifier).state = PendantTab.console;
                                  },
                                ),
                                const SizedBox(width: 16),
                                // Emergency Halt
                                _buildEstopButton(activeProject),
                              ],
                            ),
                          ],
                        ),

                        // Center Spacer to push selector down
                        const Spacer(),

                        // B. Segmented Robot Selector on the side/below (now put above the bottom navigation)
                        Center(
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDarkMode ? const Color(0xFF1E1E20) : const Color(0xFFEBECEF),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(color: borderColor, width: 1.0),
                            ),
                            padding: const EdgeInsets.all(4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildRobotSelectorOption('Zu5', 'JAKA Zu5 Cobot'),
                                _buildRobotSelectorOption('Custom Robot', 'Custom Robot'),
                              ],
                            ),
                          ),
                        ),
                        
                        // Leave space for the bottom navigation bar (height 64 + 16px breathing space = 80px)
                        const SizedBox(height: 80),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildUtilityIndicator({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontFamily: 'Outfit',
                fontWeight: FontWeight.bold,
                fontSize: 13,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUtilityButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: isDarkMode ? const Color(0xFF1E1E20) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isDarkMode ? const Color(0xFF28282A) : const Color(0xFFE2E2E6)),
        ),
        child: Center(
          child: Icon(
            icon,
            color: isDarkMode ? Colors.white : const Color(0xFF555555),
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _buildEstopButton(dynamic activeProject) {
    final isHalted = ref.watch(isEmergencyHaltedProvider);
    final isDarkMode = ref.watch(isDarkModeProvider);
    
    return InkWell(
      onTap: activeProject == null
          ? null
          : () async {
              try {
                await ref.read(apiClientProvider).haltProject(activeProject.id);
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('E-Stop execution failed: $e'),
                    backgroundColor: const Color(0xFFD92B2B),
                  ),
                );
              }
            },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: isHalted ? const Color(0xFFD92B2B) : const Color(0xFFD92B2B).withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD92B2B)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.shieldAlert, color: isHalted ? Colors.white : const Color(0xFFD92B2B), size: 16),
            const SizedBox(width: 8),
            Text(
              isHalted ? 'HALTED' : 'ESTOP',
              style: TextStyle(
                color: isHalted ? Colors.white : const Color(0xFFD92B2B),
                fontFamily: 'Outfit',
                fontWeight: FontWeight.bold,
                fontSize: 13,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRobotSelectorOption(String option, String displayLabel) {
    final active = _selectedRobot == option;
    final isDarkMode = ref.watch(isDarkModeProvider);
    
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedRobot = option;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active 
              ? (isDarkMode ? const Color(0xFF28282A) : Colors.white) 
              : Colors.transparent,
          borderRadius: BorderRadius.circular(26),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(isDarkMode ? 0.2 : 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  )
                ]
              : null,
        ),
        child: Text(
          displayLabel,
          style: TextStyle(
            color: active 
                ? (isDarkMode ? Colors.white : const Color(0xFFD92B2B)) 
                : (isDarkMode ? Colors.grey[500] : const Color(0xFF707075)),
            fontFamily: 'Outfit',
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            fontSize: 11,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildPremiumControllerButton({
    required String label,
    required String subtitle,
    required IconData icon,
    required bool active,
    required bool busy,
    required Color activeColor,
    required VoidCallback onTap,
    required bool isDarkMode,
    bool disabled = false,
  }) {
    final width = 230.0;
    
    // Define interactive color styles
    final currentBg = disabled
        ? (isDarkMode ? const Color(0xFF141415) : const Color(0xFFF0F0F2))
        : active
            ? activeColor
            : isDarkMode
                ? const Color(0xFF1C1C1E)
                : Colors.white;

    final currentBorder = disabled
        ? (isDarkMode ? const Color(0xFF1D1D1F) : const Color(0xFFE2E2E6))
        : active
            ? Colors.transparent
            : isDarkMode
                ? const Color(0xFF28282A)
                : const Color(0xFFE2E2E6);

    final currentText = disabled
        ? Colors.grey[600]!
        : active
            ? Colors.white
            : isDarkMode
                ? Colors.white
                : const Color(0xFF1E1E1F);

    final currentSubtext = disabled
        ? Colors.grey[700]!
        : active
            ? Colors.white.withOpacity(0.8)
            : isDarkMode
                ? Colors.grey[500]!
                : const Color(0xFF707075);

    return Opacity(
      opacity: disabled ? 0.5 : 1.0,
      child: InkWell(
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: width,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: currentBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: currentBorder, width: 1.5),
            boxShadow: active && !disabled
                ? [
                    BoxShadow(
                      color: activeColor.withOpacity(0.4),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    )
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withOpacity(isDarkMode ? 0.3 : 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    )
                  ],
          ),
          child: Row(
            children: [
              // Icon
              busy
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: active ? Colors.white : const Color(0xFFD92B2B),
                      ),
                    )
                  : Icon(
                      icon,
                      color: active ? Colors.white : activeColor,
                      size: 20,
                    ),
              const SizedBox(width: 14),
              // Labels
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: currentText,
                        fontFamily: 'Outfit',
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: currentSubtext,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Background Particle System ──────────────────────────────────────────────

class FuturisticLabBackground extends StatefulWidget {
  final bool isDarkMode;
  const FuturisticLabBackground({super.key, required this.isDarkMode});

  @override
  State<FuturisticLabBackground> createState() => _FuturisticLabBackgroundState();
}

class _FuturisticLabBackgroundState extends State<FuturisticLabBackground> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<Particle> _particles = [];
  final math.Random _random = math.Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();

    // Initialize 25 drifting particles
    for (int i = 0; i < 25; i++) {
      _particles.add(Particle(
        x: _random.nextDouble(),
        y: _random.nextDouble(),
        radius: _random.nextDouble() * 3 + 1,
        speed: _random.nextDouble() * 0.02 + 0.005,
        opacity: _random.nextDouble() * 0.3 + 0.1,
      ));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        // Update particles position
        for (var p in _particles) {
          p.y -= p.speed * 0.01;
          if (p.y < 0.0) {
            p.y = 1.0;
            p.x = _random.nextDouble();
          }
        }
        return CustomPaint(
          painter: LabBackgroundPainter(
            isDarkMode: widget.isDarkMode,
            particles: _particles,
          ),
          child: Container(),
        );
      },
    );
  }
}

class Particle {
  double x;
  double y;
  double radius;
  double speed;
  double opacity;

  Particle({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.opacity,
  });
}

class LabBackgroundPainter extends CustomPainter {
  final bool isDarkMode;
  final List<Particle> particles;

  LabBackgroundPainter({
    required this.isDarkMode,
    required this.particles,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    
    // 1. Draw glowing radial background spot in the center
    final rect = Offset.zero & size;
    final radialGradient = RadialGradient(
      center: Alignment.center,
      radius: 0.8,
      colors: [
        isDarkMode 
            ? const Color(0xFFD92B2B).withOpacity(0.06) 
            : const Color(0xFFD92B2B).withOpacity(0.03),
        Colors.transparent,
      ],
    );
    paint.shader = radialGradient.createShader(rect);
    canvas.drawRect(rect, paint);
    paint.shader = null;

    // 2. Draw subtle mesh grid lines
    paint.color = isDarkMode 
        ? Colors.white.withOpacity(0.02) 
        : Colors.black.withOpacity(0.015);
    paint.strokeWidth = 1.0;

    const double gridSpacing = 40.0;
    for (double x = 0; x < size.width; x += gridSpacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += gridSpacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }

    // 3. Draw animated particles
    for (var p in particles) {
      paint.color = (isDarkMode ? Colors.white : const Color(0xFFD92B2B)).withOpacity(p.opacity);
      canvas.drawCircle(
        Offset(p.x * size.width, p.y * size.height),
        p.radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
