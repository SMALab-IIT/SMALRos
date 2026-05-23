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
  final ProjectSummary project;
  final Manifest manifest;
  final ApiClient apiClient;
  final String baseUrl;

  const DashboardScreen({
    super.key,
    required this.project,
    required this.manifest,
    required this.apiClient,
    required this.baseUrl,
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
    setState(() => _isBusy = true);
    try {
      final status = ref.read(runtimeStatusProvider).value;
      final isRunning = status?.state == RuntimeState.running || status?.state == RuntimeState.starting;
      final isRealMode = ref.read(isRealModeProvider);
      final apiClient = ref.read(apiClientProvider);

      if (isRunning) {
        await apiClient.stopProject(widget.project.id);
      } else {
        bool confirmedRealMode = false;
        if (isRealMode && widget.manifest.safety.requiresRealModeConfirmation) {
          final approved = await _showRealModeConfirmationDialog();
          if (!approved) {
            setState(() => _isBusy = false);
            return;
          }
          confirmedRealMode = true;
        }
        await apiClient.startProject(
          widget.project.id,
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
    setState(() => _isBusy = true);
    try {
      await ref.read(apiClientProvider).haltProject(widget.project.id);
    } catch (e) {
      _showErrorSnackBar('Emergency Halt failed to report: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _executeWorkflow(WorkflowButton btn) async {
    setState(() => _isBusy = true);
    try {
      await ref.read(apiClientProvider).executeWorkflow(widget.project.id, btn.label);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Executed: ${btn.label}'),
          backgroundColor: const Color(0xFFA6E3A1),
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
        backgroundColor: const Color(0xFF89B4FA),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showErrorSnackBar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFFF38BA8),
      ),
    );
  }

  Future<bool> _showRealModeConfirmationDialog() async {
    List<bool> checkStates = [false, false, false];
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            return StatefulBuilder(
              builder: (context, setDialogState) {
                final allChecked = checkStates.every((e) => e);
                return AlertDialog(
                  backgroundColor: const Color(0xFF1E1E2E),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: Row(
                    children: const [
                      Icon(LucideIcons.alertTriangle, color: Color(0xFFFAB387)),
                      SizedBox(width: 8),
                      Text(
                        'REAL MODE SAFETY CHECKLIST',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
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
                            'You are about to start ${widget.project.name} in REAL mode. '
                            'Confirm the robot cell is clear and hardware is ready.',
                            style: const TextStyle(color: Color(0xFFCDD6F4), fontSize: 13),
                          ),
                          const SizedBox(height: 16),
                          if (widget.manifest.hardware.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF11111B),
                                border: Border.all(color: const Color(0xFF313244)),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'HARDWARE TARGETS',
                                    style: TextStyle(
                                      color: Color(0xFFFAB387),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  ...widget.manifest.hardware.map((device) => Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 2),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(device.label, style: const TextStyle(color: Colors.white, fontSize: 12)),
                                            Text(device.ip, style: const TextStyle(color: Color(0xFFFAB387), fontFamily: 'monospace', fontSize: 12)),
                                          ],
                                        ),
                                      )),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          const Text(
                            'Confirm the following pre-flight diagnostics prior to engaging physical JAKA actuators:',
                            style: TextStyle(color: Color(0xFFCDD6F4), fontSize: 13),
                          ),
                          const SizedBox(height: 8),
                          CheckboxListTile(
                            title: const Text('Actuation perimeter cleared of all operators & obstructions',
                                style: TextStyle(color: Colors.white, fontSize: 12)),
                            value: checkStates[0],
                            activeColor: const Color(0xFFFAB387),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: (val) => setDialogState(() => checkStates[0] = val ?? false),
                          ),
                          CheckboxListTile(
                            title: const Text('E-Stop physical pendant is within arm reach and functional',
                                style: TextStyle(color: Colors.white, fontSize: 12)),
                            value: checkStates[1],
                            activeColor: const Color(0xFFFAB387),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: (val) => setDialogState(() => checkStates[1] = val ?? false),
                          ),
                          CheckboxListTile(
                            title: const Text('Robot payload limits calibrated and end-effector mounted securely',
                                style: TextStyle(color: Colors.white, fontSize: 12)),
                            value: checkStates[2],
                            activeColor: const Color(0xFFFAB387),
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
                        backgroundColor: allChecked ? const Color(0xFFFAB387) : Colors.grey,
                        disabledBackgroundColor: Colors.grey.withOpacity(0.3),
                      ),
                      onPressed: allChecked ? () => Navigator.of(context).pop(true) : null,
                      child: const Text('ENGAGE MOTORS', style: TextStyle(color: Color(0xFF1E1E2E), fontWeight: FontWeight.bold)),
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

    final currentProjectStatus = status?.state == RuntimeState.running
        ? ProjectStatus.running
        : (status?.state == RuntimeState.starting ? ProjectStatus.starting : ProjectStatus.idle);

    return Scaffold(
      backgroundColor: const Color(0xFF11111B), // Premium dark mode background
      body: Stack(
        children: [
          // Main Body column
          Column(
            children: [
              // Top control bar styled in Catppuccin Mantle
              _buildTopBar(isRealMode, currentProjectStatus),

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
                              project: widget.project,
                              manifest: widget.manifest,
                              currentStatus: currentProjectStatus,
                              isRealMode: isRealMode,
                              isBusy: _isBusy,
                              isHalted: isHalted,
                              baseUrl: widget.baseUrl,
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
                          project: widget.project,
                          manifest: widget.manifest,
                          apiClient: widget.apiClient,
                          baseUrl: widget.baseUrl,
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
                      color: const Color(0xFF11111B),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFF38BA8), width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.5),
                          blurRadius: 20,
                        )
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.shieldAlert, size: 64, color: Color(0xFFF38BA8)),
                        const SizedBox(height: 16),
                        const Text(
                          'ACTUATOR SHUTDOWN ENGAGED',
                          style: TextStyle(
                            color: Color(0xFFF38BA8),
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
                            backgroundColor: const Color(0xFFA6E3A1),
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          ),
                          icon: const Icon(LucideIcons.checkCircle, color: Color(0xFF11111B)),
                          label: const Text(
                            'RESET SAFETY CONTROLLER',
                            style: TextStyle(color: Color(0xFF11111B), fontWeight: FontWeight.bold),
                          ),
                          onPressed: () async {
                            setState(() => _isBusy = true);
                            try {
                              await ref.read(apiClientProvider).haltProject(widget.project.id);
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

  Widget _buildTopBar(bool isRealMode, ProjectStatus currentProjectStatus) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      decoration: const BoxDecoration(
        color: Color(0xFF181825), // Catppuccin Mantle
        border: Border(
          bottom: BorderSide(color: Color(0xFF313244)),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Back button + Sidebar toggle + Title
          Row(
            children: [
              IconButton(
                icon: const Icon(LucideIcons.arrowLeft, color: Color(0xFFCDD6F4), size: 20),
                tooltip: 'Back to Project Console',
                onPressed: () => Navigator.pop(context),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(
                  _isSidebarOpen ? LucideIcons.sidebarClose : LucideIcons.sidebarOpen,
                  color: const Color(0xFF89B4FA),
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
              const Text(
                'ROBOGLOVE STUDIO',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 1,
                height: 16,
                color: const Color(0xFF45475A),
              ),
              const SizedBox(width: 8),
              Text(
                widget.project.name.toUpperCase(),
                style: const TextStyle(
                  color: Color(0xFFCDD6F4),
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
                  color: const Color(0xFF11111B),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF313244)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: currentProjectStatus == ProjectStatus.running ? const Color(0xFFA6E3A1) : Colors.grey,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      currentProjectStatus == ProjectStatus.running ? 'RUNNING' : 'IDLE',
                      style: TextStyle(
                        color: currentProjectStatus == ProjectStatus.running ? const Color(0xFFA6E3A1) : Colors.grey,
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
                  color: isRealMode ? const Color(0xFFFAB387).withOpacity(0.15) : const Color(0xFF89B4FA).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isRealMode ? const Color(0xFFFAB387) : const Color(0xFF89B4FA),
                  ),
                ),
                child: Text(
                  isRealMode ? 'REAL ACTUATORS' : 'SIMULATOR',
                  style: TextStyle(
                    color: isRealMode ? const Color(0xFFFAB387) : const Color(0xFF89B4FA),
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
