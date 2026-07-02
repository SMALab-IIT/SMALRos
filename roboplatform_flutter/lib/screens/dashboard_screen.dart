// lib/screens/dashboard_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/panel_layout.dart';
import '../models/project.dart';
import '../models/runtime_status.dart';
import '../services/api_client.dart';
import '../services/providers.dart';
import '../widgets/roboglove/panel_layout_renderer.dart';
import '../widgets/roboglove/sidebar_drawer.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final ProjectSummary? project;
  final Manifest? manifest;
  final ApiClient? apiClient;
  final String? baseUrl;

  const DashboardScreen({
    super.key,
    this.project,
    this.manifest,
    this.apiClient,
    this.baseUrl,
  });

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _isBusy = false;

  // RoboGlove Workspace State
  bool _isSidebarOpen = true;
  double _sidebarWidth = 320.0;
  late PanelNode _layoutRoot;

  @override
  void initState() {
    super.initState();

    // Initialize to a beautiful default 3-panel layout (Balanced BSP tree)
    _layoutRoot = SplitNode(
      isVertical: true,
      ratio: 0.55,
      childA: LeafNode(panelType: '3D Viewport'),
      childB: SplitNode(
        isVertical: false,
        ratio: 0.5,
        childA: LeafNode(panelType: 'Camera Image'),
        childB: LeafNode(panelType: 'Logs Console'),
      ),
    );
  }

  Future<void> _toggleRuntime() async {
    final project = widget.project ?? ref.read(activeProjectProvider);
    final manifest = widget.manifest ?? ref.read(activeManifestProvider).value;
    final ApiClient apiClient = widget.apiClient ?? ref.read(apiClientProvider);
    if (project == null || manifest == null) return;

    setState(() => _isBusy = true);
    try {
      final status = ref.read(runtimeStatusProvider).value;
      final isRunning = status?.state == RuntimeState.running || status?.state == RuntimeState.starting;
      final isRealMode = ref.read(isRealModeProvider);

      if (isRunning) {
        await apiClient.stopProject(project.id);
      } else {
        bool confirmedRealMode = false;
        if (isRealMode && manifest.safety.requiresRealModeConfirmation) {
          final approved = await _showRealModeConfirmationDialog();
          if (!approved) {
            setState(() => _isBusy = false);
            return;
          }
          confirmedRealMode = true;
        }
        await apiClient.startProject(
          project.id,
          isRealMode ? 'real' : 'simulation',
          confirmedRealMode: confirmedRealMode,
        );
      }
    } catch (e) {
      _showErrorSnackBar('Runtime toggle failed: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _triggerEmergencyHalt() async {
    final project = widget.project ?? ref.read(activeProjectProvider);
    final ApiClient apiClient = widget.apiClient ?? ref.read(apiClientProvider);
    if (project == null) return;

    setState(() => _isBusy = true);
    try {
      await apiClient.haltProject(project.id);
    } catch (e) {
      _showErrorSnackBar('Emergency Halt failed to report: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _executeWorkflow(WorkflowButton btn) async {
    final project = widget.project ?? ref.read(activeProjectProvider);
    final ApiClient apiClient = widget.apiClient ?? ref.read(apiClientProvider);
    if (project == null) return;

    setState(() => _isBusy = true);
    try {
      await apiClient.executeWorkflow(project.id, btn.label);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Executed: ${btn.label}'),
          backgroundColor: const Color(0xFF2EA85C),
        ),
      );
    } catch (e) {
      _showErrorSnackBar('Action execution failed: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  void _addPanelToLayout(String panelType) {
    setState(() {
      _layoutRoot = SplitNode(
        isVertical: true,
        ratio: 0.7,
        childA: _layoutRoot,
        childB: LeafNode(panelType: panelType),
      );
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added new $panelType panel to split layout.'),
        backgroundColor: const Color(0xFFD92B2B),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showErrorSnackBar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFFC0392B),
      ),
    );
  }

  Future<bool> _showRealModeConfirmationDialog() async {
    final project = widget.project ?? ref.read(activeProjectProvider);
    final manifest = widget.manifest ?? ref.read(activeManifestProvider).value;
    if (project == null || manifest == null) return false;

    List<bool> checkStates = [false, false, false];
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            return StatefulBuilder(
              builder: (context, setDialogState) {
                final allChecked = checkStates.every((e) => e);
                final isDarkMode = ref.read(isDarkModeProvider);
                final dialogBg = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
                final dialogTextColor = isDarkMode ? Colors.white : const Color(0xFF121212);
                final dialogSubtextColor = isDarkMode ? const Color(0xFFE0E0E0) : const Color(0xFF555555);
                final dialogInnerBg = isDarkMode ? const Color(0xFF0B0B0B) : const Color(0xFFECECEF);
                final dialogBorderColor = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);

                return AlertDialog(
                  backgroundColor: dialogBg,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: Row(
                    children: [
                      const Icon(LucideIcons.alertTriangle, color: Color(0xFFFF9F1C)),
                      const SizedBox(width: 8),
                      Text(
                        'REAL MODE SAFETY CHECKLIST',
                        style: TextStyle(color: dialogTextColor, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  content: SizedBox(
                    width: 500,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'You are about to start ${project.name} in REAL mode. '
                            'Confirm the robot cell is clear and hardware is ready.',
                            style: TextStyle(color: dialogSubtextColor, fontSize: 13),
                          ),
                          const SizedBox(height: 16),
                          if (manifest.hardware.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: dialogInnerBg,
                                border: Border.all(color: dialogBorderColor),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'HARDWARE TARGETS',
                                    style: TextStyle(
                                      color: Color(0xFFFF9F1C),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  ...manifest.hardware.map((device) => Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 2),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(device.label, style: TextStyle(color: dialogTextColor, fontSize: 12)),
                                            const Text(
                                              ' - ',
                                              style: TextStyle(color: Colors.grey, fontSize: 12),
                                            ),
                                            Text(device.ip, style: const TextStyle(color: Color(0xFFFF9F1C), fontFamily: 'monospace', fontSize: 12)),
                                          ],
                                        ),
                                      )),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          Text(
                            'Confirm the following pre-flight diagnostics prior to engaging physical JAKA actuators:',
                            style: TextStyle(color: dialogSubtextColor, fontSize: 13),
                          ),
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            title: Text('Actuation perimeter cleared of all operators & obstructions',
                                style: TextStyle(color: dialogTextColor, fontSize: 12)),
                            value: checkStates[0],
                            activeColor: const Color(0xFFFF9F1C),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: (val) => setDialogState(() => checkStates[0] = val ?? false),
                          ),
                          CheckboxListTile(
                            title: Text('E-Stop physical pendant is within arm reach and functional',
                                style: TextStyle(color: dialogTextColor, fontSize: 12)),
                            value: checkStates[1],
                            activeColor: const Color(0xFFFF9F1C),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: (val) => setDialogState(() => checkStates[1] = val ?? false),
                          ),
                          CheckboxListTile(
                            title: Text('Robot payload limits calibrated and end-effector mounted securely',
                                style: TextStyle(color: dialogTextColor, fontSize: 12)),
                            value: checkStates[2],
                            activeColor: const Color(0xFFFF9F1C),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: (val) => setDialogState(() => checkStates[2] = val ?? false),
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: allChecked ? const Color(0xFFFF9F1C) : (isDarkMode ? Colors.grey[800] : Colors.grey[300]),
                        disabledBackgroundColor: Colors.grey.withOpacity(0.3),
                      ),
                      onPressed: allChecked ? () => Navigator.of(context).pop(true) : null,
                      child: Text(
                        'ENGAGE MOTORS',
                        style: TextStyle(
                          color: allChecked ? const Color(0xFF121212) : Colors.grey,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  ],
                );
              },
            );
          },
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(runtimeStatusProvider).value;
    final isRealMode = ref.watch(isRealModeProvider);
    final isHalted = ref.watch(isEmergencyHaltedProvider);

    final project = widget.project ?? ref.watch(activeProjectProvider);
    final manifestAsyncValue = ref.watch(activeManifestProvider);
    final manifest = widget.manifest ?? manifestAsyncValue.value;
    final ApiClient apiClient = widget.apiClient ?? ref.watch(apiClientProvider);
    final String baseUrl = (widget.baseUrl != null && widget.baseUrl!.isNotEmpty)
        ? widget.baseUrl!
        : ref.watch(controllerUrlProvider);

    final isDarkMode = ref.watch(isDarkModeProvider);
    final bgColor = isDarkMode ? const Color(0xFF121212) : const Color(0xFFF4F4F6);
    final textColor = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextColor = isDarkMode ? Colors.grey : const Color(0xFF555555);

    if (project == null || manifest == null) {
      return Container(
        color: bgColor,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.terminal, size: 64, color: isDarkMode ? Colors.grey[700] : Colors.grey[400]),
              const SizedBox(height: 16),
              Text(
                'NO ACTIVE WORKSPACE TARGET LOADED',
                style: TextStyle(
                  color: textColor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Select an automation module in the Projects tab to engage Studio layout.',
                style: TextStyle(color: subtextColor, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    final currentProjectStatus = status?.state == RuntimeState.running
        ? ProjectStatus.running
        : (status?.state == RuntimeState.starting ? ProjectStatus.starting : ProjectStatus.idle);

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          // Main Body column
          Column(
            children: [
              // Top control bar styled in JAKA warm graphite base
              _buildTopBar(project, isRealMode, currentProjectStatus),

              // Combined sidebar + resizable panels
              Expanded(
                child: Row(
                  children: [
                    // Sidebar drawer with smooth animation
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                      width: _isSidebarOpen ? _sidebarWidth : 0.0,
                      child: _isSidebarOpen
                          ? SidebarDrawer(
                              project: project,
                              manifest: manifest,
                              currentStatus: currentProjectStatus,
                              isRealMode: isRealMode,
                              isBusy: _isBusy,
                              isHalted: isHalted,
                              baseUrl: baseUrl,
                              onToggleRuntime: _toggleRuntime,
                              onModeChanged: (val) => ref.read(isRealModeProvider.notifier).state = val,
                              onTriggerEmergencyHalt: _triggerEmergencyHalt,
                              onAddPanel: _addPanelToLayout,
                              onWidthChanged: (width) {
                                setState(() {
                                  _sidebarWidth = width;
                                });
                              },
                            )
                          : const SizedBox.shrink(),
                    ),

                    // Resizable Workspace layout
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: PanelLayoutRenderer(
                          node: _layoutRoot,
                          onReplace: (newNode) {
                            setState(() {
                              _layoutRoot = newNode;
                            });
                          },
                          project: project,
                          manifest: manifest,
                          apiClient: apiClient,
                          baseUrl: baseUrl,
                          isBusy: _isBusy,
                          isHalted: isHalted,
                          onExecuteWorkflow: _executeWorkflow,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Full-screen safety halt overlay block
          if (isHalted)
            Positioned.fill(
              child: Container(
                color: Colors.red.withOpacity(0.4),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(32),
                    margin: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: isDarkMode ? const Color(0xFF0B0B0B) : const Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFC0392B), width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(isDarkMode ? 0.5 : 0.15),
                          blurRadius: 20,
                        )
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.shieldAlert, size: 64, color: Color(0xFFC0392B)),
                        const SizedBox(height: 16),
                        const Text(
                          'ACTUATOR SHUTDOWN ENGAGED',
                          style: TextStyle(
                            color: Color(0xFFC0392B),
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'The hardware controller has been triggered with a hardware Emergency Stop.\n'
                          'All joint actuation signals have been halted to prevent structural damage.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: isDarkMode ? const Color(0xFF9E9E9E) : const Color(0xFF555555), fontSize: 13),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2EA85C),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          ),
                          icon: const Icon(LucideIcons.checkCircle, color: Colors.white),
                          label: const Text(
                            'RESET SAFETY CONTROLLER',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                          onPressed: () async {
                            setState(() => _isBusy = true);
                            try {
                              await apiClient.haltProject(project.id);
                            } catch (e) {
                              _showErrorSnackBar('Safety reset failed: $e');
                            } finally {
                              setState(() => _isBusy = false);
                            }
                          },
                        )
                      ],
                    ),
                  ),
                ),
              ),
            )
        ],
      ),
    );
  }

  Widget _buildTopBar(ProjectSummary project, bool isRealMode, ProjectStatus currentProjectStatus) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final topBarBg = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
    final borderColor = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);
    final innerBg = isDarkMode ? const Color(0xFF0B0B0B) : const Color(0xFFECECEF);
    final textColor = isDarkMode ? Colors.white : const Color(0xFF121212);
    final textAltColor = isDarkMode ? const Color(0xFFE0E0E0) : const Color(0xFF555555);

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      decoration: BoxDecoration(
        color: topBarBg, // Warm graphite menu
        border: Border(
          bottom: BorderSide(color: borderColor),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Sidebar toggle + Title
          Row(
            children: [
              IconButton(
                icon: Icon(
                  _isSidebarOpen ? LucideIcons.sidebarClose : LucideIcons.sidebarOpen,
                  color: const Color(0xFFD92B2B),
                  size: 20,
                ),
                tooltip: _isSidebarOpen ? 'Collapse Sidebar' : 'Expand Sidebar',
                onPressed: () {
                  setState(() {
                    _isSidebarOpen = !_isSidebarOpen;
                  });
                },
              ),
              const SizedBox(width: 8),
              Text(
                'ROBOGLOVE STUDIO',
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 1,
                height: 16,
                color: borderColor,
              ),
              const SizedBox(width: 8),
              Text(
                project.name.toUpperCase(),
                style: TextStyle(
                  color: textAltColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),

          // Right: Runtime telemetry details
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: innerBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: currentProjectStatus == ProjectStatus.running ? const Color(0xFF2EA85C) : Colors.grey,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      currentProjectStatus == ProjectStatus.running ? 'RUNNING' : 'IDLE',
                      style: TextStyle(
                        color: currentProjectStatus == ProjectStatus.running ? const Color(0xFF2EA85C) : Colors.grey,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isRealMode ? const Color(0xFFFF9F1C).withOpacity(0.15) : const Color(0xFFD92B2B).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isRealMode ? const Color(0xFFFF9F1C) : const Color(0xFFD92B2B),
                  ),
                ),
                child: Text(
                  isRealMode ? 'REAL ACTUATORS' : 'SIMULATOR',
                  style: TextStyle(
                    color: isRealMode ? const Color(0xFFFF9F1C) : const Color(0xFFD92B2B),
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          )
        ],
      ),
    );
  }
}
