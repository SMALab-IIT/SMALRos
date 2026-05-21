// lib/screens/dashboard_screen.dart

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/project.dart';
import '../services/api_client.dart';
import '../widgets/camera_feed_widget.dart';
import '../widgets/joint_state_visualizer.dart';
import '../widgets/terminal_logs_widget.dart';

class DashboardScreen extends StatefulWidget {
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
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late ProjectStatus _currentStatus;
  bool _isRealMode = false;
  bool _isBusy = false;
  bool _isHalted = false;

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.project.status;
  }

  Future<void> _toggleRuntime() async {
    setState(() => _isBusy = true);
    try {
      if (_currentStatus == ProjectStatus.running) {
        await widget.apiClient.stopProject(widget.project.id);
        setState(() => _currentStatus = ProjectStatus.idle);
      } else {
        bool confirmedRealMode = false;
        if (_isRealMode && widget.manifest.safety.requiresRealModeConfirmation) {
          final approved = await _showRealModeConfirmationDialog();
          if (!approved) {
            setState(() => _isBusy = false);
            return;
          }
          confirmedRealMode = true;
        }
        await widget.apiClient.startProject(
          widget.project.id,
          _isRealMode ? 'real' : 'simulation',
          confirmedRealMode: confirmedRealMode,
        );
        setState(() => _currentStatus = ProjectStatus.running);
      }
    } catch (e) {
      _showErrorSnackBar('Runtime toggle failed: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _triggerEmergencyHalt() async {
    setState(() {
      _isHalted = true;
      _isBusy = true;
    });
    try {
      await widget.apiClient.haltProject(widget.project.id);
    } catch (e) {
      _showErrorSnackBar('Emergency Halt failed to report: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _executeWorkflow(WorkflowButton btn) async {
    setState(() => _isBusy = true);
    try {
      await widget.apiClient.executeWorkflow(widget.project.id, btn.label);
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
                    children: [
                      Icon(LucideIcons.alertTriangle, color: const Color(0xFFFAB387)),
                      const SizedBox(width: 8),
                      const Text(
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
    final activeColor = _currentStatus == ProjectStatus.running ? const Color(0xFFA6E3A1) : const Color(0xFFCDD6F4);

    return Scaffold(
      backgroundColor: const Color(0xFF11111B), // Premium dark mode background
      body: Stack(
        children: [
          // Main layout grid
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                // Top control bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.project.name.toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: _currentStatus == ProjectStatus.running ? const Color(0xFFA6E3A1) : Colors.grey,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _currentStatus == ProjectStatus.running
                                  ? 'RUNNING: ${_isRealMode ? "PHYSICAL ROBOT" : "GAZEBO SIMULATOR"}'
                                  : 'SYSTEM IDLE',
                              style: const TextStyle(color: Colors.grey, fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                    // Action controls
                    Row(
                      children: [
                        // Mode switch toggle
                        if (_currentStatus != ProjectStatus.running) ...[
                          const Text('Simulation', style: TextStyle(color: Colors.grey, fontSize: 13)),
                          Switch(
                            value: _isRealMode,
                            activeColor: const Color(0xFFFAB387),
                            inactiveThumbColor: const Color(0xFF89B4FA),
                            onChanged: (val) => setState(() => _isRealMode = val),
                          ),
                          const Text('Physical Actuators', style: TextStyle(color: Color(0xFFFAB387), fontSize: 13)),
                          const SizedBox(width: 16),
                        ],
                        // Start / Stop toggle
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _currentStatus == ProjectStatus.running
                                ? const Color(0xFF313244)
                                : (_isRealMode ? const Color(0xFFFAB387) : const Color(0xFF89B4FA)),
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: Icon(
                            _currentStatus == ProjectStatus.running ? LucideIcons.stopCircle : LucideIcons.playCircle,
                            color: _currentStatus == ProjectStatus.running ? const Color(0xFFF38BA8) : const Color(0xFF11111B),
                          ),
                          label: Text(
                            _currentStatus == ProjectStatus.running ? 'STOP ENGINE' : 'START RUNTIME',
                            style: TextStyle(
                              color: _currentStatus == ProjectStatus.running ? const Color(0xFFF38BA8) : const Color(0xFF11111B),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: _isBusy ? null : _toggleRuntime,
                        ),
                        const SizedBox(width: 12),
                        // Emergency Halt
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF38BA8),
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: Icon(LucideIcons.shieldAlert, color: const Color(0xFF11111B)),
                          label: const Text(
                            'EMERGENCY HALT',
                            style: TextStyle(color: Color(0xFF11111B), fontWeight: FontWeight.bold),
                          ),
                          onPressed: _currentStatus == ProjectStatus.running ? _triggerEmergencyHalt : null,
                        )
                      ],
                    )
                  ],
                ),
                const SizedBox(height: 16),
                // System details summary cards row
                Row(
                  children: [
                    _buildSummaryCard('ROBOT ARM', widget.project.robotModel, LucideIcons.pocketKnife, const Color(0xFF89B4FA)),
                    const SizedBox(width: 12),
                    _buildSummaryCard('END EFFECTOR', widget.project.endEffector, LucideIcons.hand, const Color(0xFFA6E3A1)),
                    const SizedBox(width: 12),
                    _buildSummaryCard('SAFETY INTEGRITY', _isHalted ? 'HALTED' : 'NORMAL', LucideIcons.shield,
                        _isHalted ? const Color(0xFFF38BA8) : const Color(0xFFA6E3A1)),
                  ],
                ),
                const SizedBox(height: 16),
                // Split Pane tablet grid
                Expanded(
                  child: Row(
                    children: [
                      // Left Column: Custom commands and Log panel
                      Expanded(
                        flex: 2,
                        child: Column(
                          children: [
                            // Custom commands grid card
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E1E2E),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFF313244)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(LucideIcons.workflow, color: Color(0xFFFAB387), size: 18),
                                      SizedBox(width: 8),
                                      Text(
                                        'Workflow Control Board',
                                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: widget.manifest.workflowButtons.map((btn) {
                                      final allowed =
                                          _currentStatus == ProjectStatus.running && !_isHalted && !_isBusy;
                                      return ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF313244),
                                          side: const BorderSide(color: Color(0xFF45475A)),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        ),
                                        onPressed: allowed ? () => _executeWorkflow(btn) : null,
                                        child: Text(
                                          btn.label,
                                          style: const TextStyle(color: Color(0xFFCDD6F4), fontWeight: FontWeight.bold),
                                        ),
                                      );
                                    }).toList(),
                                  )
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            // Real-time terminal log viewer
                            Expanded(
                              child: TerminalLogsWidget(
                                logsWsUrl: widget.baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/logs',
                              ),
                            )
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      // Right Column: 3D Visualization and Camera Viewports
                      Expanded(
                        flex: 3,
                        child: Column(
                          children: [
                            // 3D Kinematics simulation
                            Expanded(
                              flex: 3,
                              child: JointStateVisualizer(
                                robotModel: widget.project.robotModel,
                                endEffector: widget.project.endEffector,
                                telemetryWsUrl: widget.baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/telemetry',
                              ),
                            ),
                            const SizedBox(height: 16),
                            // Live video stream
                            Expanded(
                              flex: 2,
                              child: CameraFeedWidget(
                                streamUrl: widget.baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/camera/ws',
                                useWebSocketProxy: true,
                              ),
                            )
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              ],
            ),
          ),
          // Full-screen safety halt overlay block
          if (_isHalted)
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
                        Icon(LucideIcons.shieldAlert, size: 64, color: const Color(0xFFF38BA8)),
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
                          icon: Icon(LucideIcons.checkCircle, color: const Color(0xFF11111B)),
                          label: const Text(
                            'RESET SAFETY CONTROLLER',
                            style: TextStyle(color: Color(0xFF11111B), fontWeight: FontWeight.bold),
                          ),
                          onPressed: () {
                            setState(() {
                              _isHalted = false;
                              _currentStatus = ProjectStatus.idle;
                            });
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

  Widget _buildSummaryCard(String label, String value, IconData icon, Color accentColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E2E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF313244)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: accentColor, size: 20),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.grey, fontSize: 10, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                )
              ],
            )
          ],
        ),
      ),
    );
  }
}
