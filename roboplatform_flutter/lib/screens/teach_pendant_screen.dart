// lib/screens/teach_pendant_screen.dart

import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../services/providers.dart';
import '../models/runtime_status.dart';
import 'boot_splash.dart';
import 'project_list_screen.dart';
import 'home_dashboard_screen.dart';
import 'manual_operation_screen.dart';
import 'project_console_screen.dart';
import 'dashboard_screen.dart';
import 'ai_chat_screen.dart';
import '../widgets/voice_assistant_overlay.dart';

class TeachPendantScreen extends ConsumerStatefulWidget {
  const TeachPendantScreen({super.key});

  @override
  ConsumerState<TeachPendantScreen> createState() => _TeachPendantScreenState();
}

class _TeachPendantScreenState extends ConsumerState<TeachPendantScreen> with TickerProviderStateMixin {
  bool _booted = false;
  bool _isBusy = false;
  bool _bottomNavVisible = true;
  bool _voiceOverlayVisible = false;
  Timer? _hideNavTimer;
  late AnimationController _entryController;
  late Animation<double> _dockGlideAnimation;
  late Animation<double> _topBarFadeAnimation;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _dockGlideAnimation = Tween<double>(begin: -64.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: Curves.easeOutCubic,
      ),
    );
    _topBarFadeAnimation = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.8, curve: Curves.easeIn),
    );
  }

  void _startHideNavTimer() {
    _hideNavTimer?.cancel();
    _hideNavTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _bottomNavVisible = false);
    });
  }

  @override
  void dispose() {
    _hideNavTimer?.cancel();
    _entryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_booted) {
      return BootSplashWidget(
        onComplete: () {
          setState(() {
            _booted = true;
          });
          _entryController.forward();
        },
      );
    }

    final activeTab = ref.watch(pendantTabProvider);

    // Auto-hide bottom nav after 5 seconds on manual operation tab
    ref.listen(pendantTabProvider, (previous, next) {
      _hideNavTimer?.cancel();
      if (next == PendantTab.manual) {
        _startHideNavTimer();
      } else if (!_bottomNavVisible) {
        setState(() => _bottomNavVisible = true);
      }
    });

    final activeProject = ref.watch(activeProjectProvider);
    final isRealMode = ref.watch(isRealModeProvider);
    final isHalted = ref.watch(isEmergencyHaltedProvider);
    final statusAsync = ref.watch(runtimeStatusProvider);
    final status = statusAsync.value;
    final isRunning = status?.state == RuntimeState.running || status?.state == RuntimeState.starting;

    final projectsListAsync = ref.watch(projectsListProvider);
    final isConnected = projectsListAsync.hasValue && !projectsListAsync.hasError;

    // Force active tab to Home if not connected
    if (!isConnected && activeTab != PendantTab.home) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(pendantTabProvider.notifier).state = PendantTab.home;
      });
    }

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: Stack(
        children: [
          // Main content + Top bar
          Column(
            children: [
              // 1. SHARED TOP STATUS BAR (Hidden when Manual or Home HMI is active for custom integration)
              if (activeTab != PendantTab.manual && activeTab != PendantTab.home)
                AnimatedBuilder(
                  animation: _topBarFadeAnimation,
                  builder: (context, child) {
                    return Opacity(
                      opacity: _topBarFadeAnimation.value,
                      child: child,
                    );
                  },
                  child: _buildTopBar(activeProject, isRealMode, isRunning, status),
                ),
              
              // 2. ACTIVE VIEW WINDOW
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: (activeTab == PendantTab.manual || activeTab == PendantTab.home) ? 0.0 : 64.0, // filled edge-to-edge dock is height 64.0
                  ),
                  child: _buildActiveTabContent(activeTab),
                ),
              ),
            ],
          ),

          // 3. SOLID BOTTOM NAVIGATION BAR (Edge-to-edge for every screen)
          AnimatedBuilder(
            animation: _dockGlideAnimation,
            builder: (context, child) {
              return Positioned(
                bottom: _dockGlideAnimation.value,
                left: 0.0,
                right: 0.0,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeInOutCubic,
                  offset: _bottomNavVisible ? Offset.zero : const Offset(0, 1.5),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 400),
                    opacity: _bottomNavVisible ? 1.0 : 0.0,
                    child: Opacity(
                      opacity: _entryController.value,
                      child: child!,
                    ),
                  ),
                ),
              );
            },
            child: _buildBottomNavigationDock(activeTab, isConnected),
          ),

          // 4. GLOBAL EMERGENCY STOP OVERLAY
          if (isHalted && activeProject != null)
            _buildEmergencyHaltOverlay(activeProject),

          // 5. VOICE ASSISTANT OVERLAY (auto-dismissed if e-halt fires while open)
          if (_voiceOverlayVisible && !isHalted)
            VoiceAssistantOverlay(
              onClose: () => setState(() => _voiceOverlayVisible = false),
            ),

          // 6. Double-tap to re-show hidden bottom nav on manual tab
          if (activeTab == PendantTab.manual && !_bottomNavVisible)
            Positioned.fill(
              child: GestureDetector(
                onDoubleTap: () {
                  setState(() => _bottomNavVisible = true);
                  _startHideNavTimer();
                },
                behavior: HitTestBehavior.translucent,
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveTabContent(PendantTab activeTab) {
    switch (activeTab) {
      case PendantTab.projects:
        return const ProjectListScreen();
      case PendantTab.manual:
        return const ManualOperationScreen();
      case PendantTab.home:
        return const HomeDashboardScreen();
      case PendantTab.console:
        return const ProjectConsoleScreen();
      case PendantTab.studio:
        return const DashboardScreen(
          // Pass placeholders or default arguments since they are managed inside
          project: null,
          manifest: null,
          apiClient: null,
        ); // DashboardScreen handles active project state provider internally when params are null!
      case PendantTab.aiChat:
        return const AiChatScreen();
    }
  }

  Widget _buildTopBar(dynamic activeProject, bool isRealMode, bool isRunning, RuntimeStatus? status) {
    final isDarkMode = ref.watch(isDarkModeProvider);

    return Container(
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.background,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Brand + Active project name
          Row(
            children: [
              const Text(
                'SMAL',
                style: TextStyle(
                  color: Color(0xFFD92B2B), // JAKA Industrial Red
                  fontFamily: 'Outfit',
                  fontWeight: FontWeight.w900,
                  fontSize: 22,
                  letterSpacing: 2.0,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Robotics OS',
                style: TextStyle(
                  color: isDarkMode ? Colors.grey : Colors.grey[700],
                  fontFamily: 'Outfit',
                  fontWeight: FontWeight.w400,
                  fontSize: 14,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 16),
              Container(width: 1.5, height: 24, color: Theme.of(context).dividerColor),
              const SizedBox(width: 16),
              Text(
                activeProject != null ? activeProject.name.toUpperCase() : 'NO TARGET LOADED',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onBackground,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),

          // Center: AI Supervisor status tail
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 32.0),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: isDarkMode ? Colors.black : const Color(0xFFE2E2E6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.brainCircuit, color: Color(0xFFFAB387), size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      status != null 
                          ? 'Supervisor: ${status.errorMessage ?? _supervisorMessage(status)}'
                          : 'Supervisor: Awaiting project manifest loadout.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onBackground.withOpacity(0.8), 
                        fontFamily: 'monospace', 
                        fontSize: 12
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Right: Theme + Mode selection
          Row(
            children: [
              // Theme Toggle Button
              IconButton(
                icon: Icon(
                  isDarkMode ? LucideIcons.sun : LucideIcons.moon,
                  color: Theme.of(context).colorScheme.onBackground,
                  size: 24,
                ),
                tooltip: isDarkMode ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                onPressed: () {
                  ref.read(isDarkModeProvider.notifier).state = !isDarkMode;
                },
              ),
              const SizedBox(width: 12),
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  children: [
                    _buildTopModeButton('SIM', !isRealMode, () {
                      if (!isRunning) ref.read(isRealModeProvider.notifier).state = false;
                    }),
                    _buildTopModeButton('REAL', isRealMode, () {
                      if (!isRunning) ref.read(isRealModeProvider.notifier).state = true;
                    }),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              if (isRunning)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isRealMode ? const Color(0xFFFAB387).withOpacity(0.15) : const Color(0xFFD92B2B).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isRealMode ? const Color(0xFFFAB387) : const Color(0xFFD92B2B),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.lock, size: 12, color: Colors.white),
                      const SizedBox(width: 6),
                      Text(
                        isRealMode ? 'HARDWARE ACTIVE' : 'SANDBOX SIM',
                        style: TextStyle(
                          color: isRealMode ? const Color(0xFFFAB387) : const Color(0xFFD92B2B),
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildTopModeButton(String label, bool active, VoidCallback onTap) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active 
              ? (label == 'REAL' ? const Color(0xFFFAB387) : const Color(0xFFD92B2B)) 
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.black : (isDarkMode ? Colors.grey : Colors.grey[600]),
            fontWeight: FontWeight.bold,
            fontSize: 11,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavigationDock(PendantTab activeTab, bool isConnected) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final bgColor = isDarkMode ? const Color(0xFF1E1E1F) : Colors.white;
    final borderColor = isDarkMode ? const Color(0xFF2E2E30) : const Color(0xFFE2E2E6);

    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          top: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Row(
        children: [
          const SizedBox(width: 48),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildDockTab(PendantTab.projects, Icons.computer_outlined, 'projects', activeTab, isConnected),
                _buildDockTab(PendantTab.manual, Icons.touch_app_outlined, 'manual operation', activeTab, isConnected),
                _buildDockTab(PendantTab.home, Icons.home_outlined, 'Home SMAL', activeTab, isConnected),
                _buildDockTab(PendantTab.console, Icons.tune_outlined, 'Operator consile', activeTab, isConnected),
                _buildDockTab(PendantTab.studio, Icons.analytics_outlined, 'studio', activeTab, isConnected),
                _buildDockTab(PendantTab.aiChat, Icons.chat_bubble_outline, 'AI Chat', activeTab, isConnected),
              ],
            ),
          ),
          const SizedBox(width: 24),
          GestureDetector(
            onTap: () => setState(() => _voiceOverlayVisible = true),
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: isDarkMode ? const Color(0xFF2E2E30) : const Color(0xFFE2E2E6),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(
                  LucideIcons.mic,
                  size: 12,
                  color: isDarkMode ? Colors.grey[400] : const Color(0xFF707075),
                ),
              ),
            ),
          ),
          const SizedBox(width: 24),
        ],
      ),
    );
  }

  Widget _buildDockTab(PendantTab tab, IconData icon, String label, PendantTab activeTab, bool isConnected) {
    final isSel = tab == activeTab;
    final activeColor = const Color(0xFFD92B2B);
    final isDarkMode = ref.watch(isDarkModeProvider);
    final unselectedColor = isDarkMode ? Colors.grey[400]! : const Color(0xFF707075);
    final isTabEnabled = isConnected || tab == PendantTab.home;

    // Use beautiful solid icons on selection
    IconData getIcon() {
      if (isSel) {
        if (tab == PendantTab.projects) return Icons.computer;
        if (tab == PendantTab.manual) return Icons.touch_app;
        if (tab == PendantTab.home) return Icons.home;
        if (tab == PendantTab.console) return Icons.tune;
        if (tab == PendantTab.studio) return Icons.analytics;
        if (tab == PendantTab.aiChat) return Icons.chat_bubble;
      }
      return icon;
    }

    return Expanded(
      child: Opacity(
        opacity: isTabEnabled ? 1.0 : 0.35,
        child: GestureDetector(
          onTap: isTabEnabled
              ? () {
                  ref.read(pendantTabProvider.notifier).state = tab;
                }
              : null,
          child: Container(
            color: Colors.transparent,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  getIcon(),
                  color: isSel ? activeColor : unselectedColor,
                  size: isSel ? 26 : 24,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: isSel ? activeColor : unselectedColor,
                    fontSize: 11,
                    fontWeight: isSel ? FontWeight.w900 : FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 3),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutQuad,
                  width: isSel ? 24.0 : 0.0,
                  height: 3,
                  decoration: BoxDecoration(
                    color: activeColor,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmergencyHaltOverlay(dynamic activeProject) {
    return Positioned.fill(
      child: Container(
        color: Colors.red.withOpacity(0.4),
        child: Center(
          child: Container(
            padding: const EdgeInsets.all(32),
            margin: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF11111B),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFD92B2B), width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.6),
                  blurRadius: 24,
                )
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.shieldAlert, size: 64, color: Color(0xFFD92B2B)),
                const SizedBox(height: 16),
                const Text(
                  'ACTUATOR SHUTDOWN ENGAGED',
                  style: TextStyle(
                    color: Color(0xFFD92B2B),
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'The hardware controller has been triggered with a hardware Emergency Stop.\n'
                  'All joint actuation signals have been halted to prevent structural damage.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFCDD6F4), fontSize: 13),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2EA85C),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(LucideIcons.checkCircle, color: Colors.white),
                  label: const Text(
                    'RESET SAFETY CONTROLLER',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  onPressed: _isBusy
                      ? null
                      : () async {
                          setState(() => _isBusy = true);
                          try {
                            await ref.read(apiClientProvider).haltProject(activeProject.id);
                          } catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Safety reset failed: $e'),
                                backgroundColor: const Color(0xFFD92B2B),
                              ),
                            );
                          } finally {
                            if (mounted) {
                              setState(() => _isBusy = false);
                            }
                          }
                        },
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _supervisorMessage(RuntimeStatus status) {
    if (status.safetyState == SafetyState.emergencyHalted) return 'Machine halt condition active. Reset safety block to proceed.';
    if (status.state == RuntimeState.running) return 'Runtime online. Monitoring ROS topic connections.';
    if (status.state == RuntimeState.starting) return 'Starting workspace launch sequences...';
    if (status.state == RuntimeState.error) return 'Process supervisor fault. Inspect diagnostics.';
    return 'Awaiting project loadout.';
  }
}
