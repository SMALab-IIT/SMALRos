// lib/screens/project_console_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/project.dart';
import '../models/runtime_status.dart';
import '../services/providers.dart';
import '../widgets/terminal_logs_widget.dart';
import 'dashboard_screen.dart';

class ProjectConsoleScreen extends ConsumerStatefulWidget {
  const ProjectConsoleScreen({super.key});

  @override
  ConsumerState<ProjectConsoleScreen> createState() => _ProjectConsoleScreenState();
}

class _ProjectConsoleScreenState extends ConsumerState<ProjectConsoleScreen> {
  bool _isBusy = false;

  void _showErrorSnackBar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFFF38BA8),
      ),
    );
  }

  Future<void> _toggleRuntime(ProjectSummary project, RuntimeStatus? status, bool isRealMode) async {
    setState(() => _isBusy = true);
    try {
      final apiClient = ref.read(apiClientProvider);
      final isRunning = status?.state == RuntimeState.running || status?.state == RuntimeState.starting;

      if (isRunning) {
        await apiClient.stopProject(project.id);
      } else {
        bool confirmedRealMode = false;
        if (isRealMode) {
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
      _showErrorSnackBar('Runtime execution failed: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _executeWorkflowAction(ProjectSummary project, WorkflowButton btn) async {
    setState(() => _isBusy = true);
    try {
      final apiClient = ref.read(apiClientProvider);
      await apiClient.executeWorkflow(project.id, btn.label);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Triggered action: ${btn.label}'),
          backgroundColor: const Color(0xFFA6E3A1),
        ),
      );
    } catch (e) {
      _showErrorSnackBar('Workflow command execution failed: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _triggerEmergencyHalt(ProjectSummary project) async {
    setState(() => _isBusy = true);
    try {
      final apiClient = ref.read(apiClientProvider);
      await apiClient.haltProject(project.id);
    } catch (e) {
      _showErrorSnackBar('Emergency Halt failed to dispatch: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  Future<bool> _showRealModeConfirmationDialog() async {
    List<bool> checkStates = [false, false, false];
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            return StatefulBuilder(
              builder: (context, setDialogState) {
                final allChecked = checkStates.every((checked) => checked);
                return AlertDialog(
                  backgroundColor: const Color(0xFF1E1E2E),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: Row(
                    children: const [
                      Icon(LucideIcons.shieldAlert, color: Color(0xFFF9E2AF), size: 28),
                      SizedBox(width: 12),
                      Text(
                        'PHYSICAL ACTUATOR CHECKLIST',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'WARNING: Running in REAL mode activates high-torque robotic hardware. Please confirm all safety checkpoints:',
                        style: TextStyle(color: Color(0xFFCDD6F4), fontSize: 13),
                      ),
                      const SizedBox(height: 16),
                      CheckboxListTile(
                        value: checkStates[0],
                        title: const Text('Workspace is cleared of all personnel and hazards.', style: TextStyle(fontSize: 13)),
                        activeColor: const Color(0xFFFAB387),
                        onChanged: (val) => setDialogState(() => checkStates[0] = val ?? false),
                      ),
                      CheckboxListTile(
                        value: checkStates[1],
                        title: const Text('Emergency stop button is physically accessible.', style: TextStyle(fontSize: 13)),
                        activeColor: const Color(0xFFFAB387),
                        onChanged: (val) => setDialogState(() => checkStates[1] = val ?? false),
                      ),
                      CheckboxListTile(
                        value: checkStates[2],
                        title: const Text('Robot physical limits and DH offsets verified.', style: TextStyle(fontSize: 13)),
                        activeColor: const Color(0xFFFAB387),
                        onChanged: (val) => setDialogState(() => checkStates[2] = val ?? false),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      child: const Text('CANCEL', style: TextStyle(color: Color(0xFFA6ADC8))),
                      onPressed: () => Navigator.pop(context, false),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: allChecked ? const Color(0xFFFAB387) : Colors.grey[800],
                        foregroundColor: allChecked ? Colors.black : Colors.grey[500],
                      ),
                      onPressed: allChecked ? () => Navigator.pop(context, true) : null,
                      child: const Text('ACTIVATE PHYSICAL DEPLOYMENT'),
                    ),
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
    final project = ref.watch(activeProjectProvider);
    final manifestAsyncValue = ref.watch(activeManifestProvider);
    final statusAsyncValue = ref.watch(runtimeStatusProvider);
    final isRealMode = ref.watch(isRealModeProvider);
    final isHalted = ref.watch(isEmergencyHaltedProvider);
    final baseUrl = ref.watch(controllerUrlProvider);

    if (project == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF11111B),
        body: Center(child: Text('No active project selected.')),
      );
    }

    final status = statusAsyncValue.value;
    final isRunning = status?.state == RuntimeState.running;
    final isStarting = status?.state == RuntimeState.starting;
    final isOperational = isRunning || isStarting;

    final logsWsUrl = baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/logs';

    return Scaffold(
      backgroundColor: const Color(0xFF11111B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF181825),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, color: Color(0xFFCDD6F4)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'OPERATOR CONSOLE',
              style: TextStyle(fontSize: 10, color: Color(0xFFBAC2DE), letterSpacing: 1.5, fontWeight: FontWeight.bold),
            ),
            Text(
              project.name.toUpperCase(),
              style: const TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 0.5),
            ),
          ],
        ),
        actions: [
          // SIM / REAL Toggle
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF313244),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  _buildToggleOption(
                    label: 'SIM',
                    isSelected: !isRealMode,
                    onTap: isOperational ? null : () => ref.read(isRealModeProvider.notifier).state = false,
                  ),
                  _buildToggleOption(
                    label: 'REAL',
                    isSelected: isRealMode,
                    onTap: isOperational ? null : () => ref.read(isRealModeProvider.notifier).state = true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          // START / STOP PROJECT Button
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isOperational ? const Color(0xFFF38BA8) : const Color(0xFF89B4FA),
                foregroundColor: const Color(0xFF11111B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              icon: _isBusy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF11111B)))
                  : Icon(isOperational ? LucideIcons.stopCircle : LucideIcons.playCircle, size: 16),
              label: Text(
                isOperational ? 'STOP PROJECT' : 'START PROJECT',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              onPressed: _isBusy ? null : () => _toggleRuntime(project, status, isRealMode),
            ),
          ),
          const SizedBox(width: 12),
          // E-HALT Button
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFF38BA8), width: 1.5),
                backgroundColor: const Color(0xFFF38BA8).withOpacity(0.08),
                foregroundColor: const Color(0xFFF38BA8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              icon: const Icon(LucideIcons.alertTriangle, size: 16),
              label: const Text('E-HALT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              onPressed: () => _triggerEmergencyHalt(project),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Stack(
        children: [
          Row(
            children: [
              // Left Column (Controls & Telemetry, 60% Width)
              Expanded(
                flex: 6,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Status Metric Row
                      _buildMetricRow(status, project),
                      const SizedBox(height: 16),
                      // Project Description Card
                      _buildDescriptionCard(project, manifestAsyncValue),
                      const SizedBox(height: 16),
                      // Workflow Commands Card
                      _buildWorkflowCard(project, manifestAsyncValue, isOperational),
                      const SizedBox(height: 16),
                      // Managed Processes Card
                      _buildProcessesCard(status),
                    ],
                  ),
                ),
              ),
              // Vertical Divider
              Container(width: 1, color: const Color(0xFF313244)),
              // Right Column (Logs Console, 40% Width)
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'RUNTIME LOGS',
                        style: TextStyle(color: Color(0xFFBAC2DE), fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: TerminalLogsWidget(logsWsUrl: logsWsUrl),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Universal E-Halt Overlay
          if (isHalted)
            Positioned.fill(
              child: Container(
                color: Colors.black.withOpacity(0.92),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.octagonAlert, size: 100, color: Color(0xFFF38BA8)),
                      const SizedBox(height: 24),
                      const Text(
                        'EMERGENCY HALT ACTIVE',
                        style: TextStyle(color: Color(0xFFF38BA8), fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 1),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'All joint actuation signals hard-cut. Safety circuits are engaged.',
                        style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 15),
                      ),
                      const SizedBox(height: 32),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFA6E3A1),
                          foregroundColor: const Color(0xFF11111B),
                          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(LucideIcons.rotateCcw),
                        label: const Text('RESET SAFETY CONTROLLER', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: () async {
                          setState(() => _isBusy = true);
                          try {
                            // Sending halt command resets safety state back to normal
                            await ref.read(apiClientProvider).haltProject(project.id);
                          } catch (e) {
                            _showErrorSnackBar('Safety reset failed: $e');
                          } finally {
                            setState(() => _isBusy = false);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildToggleOption({required String label, required bool isSelected, required VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFAB387) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? const Color(0xFF11111B) : const Color(0xFFCDD6F4),
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildMetricRow(RuntimeStatus? status, ProjectSummary project) {
    String runtimeVal = 'IDLE';
    Color runtimeCol = const Color(0xFFA6ADC8);
    if (status != null) {
      runtimeVal = status.state.name.toUpperCase();
      switch (status.state) {
        case RuntimeState.running:
          runtimeCol = const Color(0xFFA6E3A1);
          break;
        case RuntimeState.starting:
        case RuntimeState.stopping:
          runtimeCol = const Color(0xFFF9E2AF);
          break;
        case RuntimeState.error:
          runtimeCol = const Color(0xFFF38BA8);
          break;
        case RuntimeState.idle:
        default:
          runtimeCol = const Color(0xFFA6ADC8);
      }
    }

    final bridgeVal = status?.bridgeStatus ?? 'UNKNOWN';
    final bridgeCol = bridgeVal.toUpperCase() == 'CONNECTED' || bridgeVal.toUpperCase() == 'RUNNING'
        ? const Color(0xFFA6E3A1)
        : const Color(0xFFF9E2AF);

    return Row(
      children: [
        Expanded(child: _buildStatusCard('RUNTIME', runtimeVal, runtimeCol, LucideIcons.cpu)),
        const SizedBox(width: 12),
        Expanded(child: _buildStatusCard('ROBOT', project.robotModel.toUpperCase(), const Color(0xFF89B4FA), LucideIcons.bot)),
        const SizedBox(width: 12),
        Expanded(child: _buildStatusCard('END EFFECTOR', project.endEffector.toUpperCase(), const Color(0xFFCBA6F7), LucideIcons.hand)),
        const SizedBox(width: 12),
        Expanded(child: _buildStatusCard('BRIDGE', bridgeVal.toUpperCase(), bridgeCol, LucideIcons.radio)),
      ],
    );
  }

  Widget _buildStatusCard(String label, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF313244)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 10, color: Color(0xFFBAC2DE), letterSpacing: 0.5, fontWeight: FontWeight.bold)),
              Icon(icon, size: 14, color: color),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(fontSize: 16, color: color, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildDescriptionCard(ProjectSummary project, AsyncValue<Manifest?> manifestAsync) {
    return manifestAsync.when(
      data: (manifest) {
        if (manifest == null) return const SizedBox();
        final uri = Uri.parse(ref.read(controllerUrlProvider));
        final host = uri.host.isNotEmpty ? uri.host : 'localhost';
        final bridgeAddress = 'ws://$host:8765';
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2E),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF313244)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('PROJECT DESCRIPTION', style: TextStyle(fontSize: 10, color: Color(0xFFBAC2DE), fontWeight: FontWeight.bold)),
                  // OPEN FOXGLOVE Action
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF313244),
                      foregroundColor: const Color(0xFF89B4FA),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: Color(0xFF89B4FA), width: 1),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                    icon: const Icon(LucideIcons.externalLink, size: 14),
                    label: const Text('OPEN FOXGLOVE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DashboardScreen(
                            project: project,
                            manifest: manifest,
                            apiClient: ref.read(apiClientProvider),
                            baseUrl: ref.read(controllerUrlProvider),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                manifest.project.description,
                style: const TextStyle(fontSize: 14, color: Color(0xFFCDD6F4), height: 1.4),
              ),
              const SizedBox(height: 8),
              Text(
                bridgeAddress,
                style: const TextStyle(fontSize: 12, color: Color(0xFFBAC2DE), fontFamily: 'monospace'),
              ),
              const SizedBox(height: 16),
              // Topic telemetry lists
              Row(
                children: manifest.topics.take(2).map((t) {
                  return Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF11111B),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF313244)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.topic, style: const TextStyle(color: Color(0xFF89B4FA), fontSize: 13, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(
                            '${t.displayType.toUpperCase()} / ${t.timeoutSec}s',
                            style: const TextStyle(color: Color(0xFFBAC2DE), fontSize: 11, fontFamily: 'monospace'),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())),
      error: (err, _) => Container(
        padding: const EdgeInsets.all(16),
        color: const Color(0xFFF38BA8).withOpacity(0.1),
        child: Text('Error loading description: $err', style: const TextStyle(color: Color(0xFFF38BA8))),
      ),
    );
  }

  Widget _buildWorkflowCard(ProjectSummary project, AsyncValue<Manifest?> manifestAsync, bool isOperational) {
    return manifestAsync.when(
      data: (manifest) {
        if (manifest == null || manifest.workflowButtons.isEmpty) return const SizedBox();
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2E),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF313244)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('WORKFLOW COMMANDS', style: TextStyle(fontSize: 10, color: Color(0xFFBAC2DE), fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('MANIFEST-DEFINED OPERATOR ACTIONS', style: TextStyle(fontSize: 11, color: Color(0xFFBAC2DE))),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: manifest.workflowButtons.map((btn) {
                  final allowed = btn.allowedModes.isEmpty ||
                      (ref.watch(isRealModeProvider) && btn.allowedModes.contains('real')) ||
                      (!ref.watch(isRealModeProvider) && btn.allowedModes.contains('simulation'));
                  final enabled = allowed && (!btn.requiresRunning || isOperational);

                  return InkWell(
                    onTap: enabled ? () => _executeWorkflowAction(project, btn) : null,
                    borderRadius: BorderRadius.circular(8),
                    child: Opacity(
                      opacity: enabled ? 1.0 : 0.4,
                      child: Container(
                        width: 250,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF11111B),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: enabled ? const Color(0xFF45475A) : const Color(0xFF313244)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(LucideIcons.play, size: 14, color: enabled ? const Color(0xFFA6E3A1) : const Color(0xFFA6ADC8)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    btn.label.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: enabled ? const Color(0xFFCDD6F4) : const Color(0xFFA6ADC8),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              btn.action,
                              style: const TextStyle(fontSize: 11, color: Color(0xFFBAC2DE), fontFamily: 'monospace'),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
      loading: () => const SizedBox(),
      error: (_, __) => const SizedBox(),
    );
  }

  Widget _buildProcessesCard(RuntimeStatus? status) {
    final processes = status?.processes ?? [];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF313244)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('MANAGED PROCESSES', style: TextStyle(fontSize: 10, color: Color(0xFFBAC2DE), fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          if (processes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No managed processes are active.',
                style: TextStyle(color: Color(0xFFBAC2DE), fontSize: 13, fontStyle: FontStyle.italic),
              ),
            )
          else
            Table(
              columnWidths: const {
                0: FlexColumnWidth(3),
                1: FlexColumnWidth(2),
                2: FlexColumnWidth(2),
                3: FlexColumnWidth(2),
              },
              children: [
                // Header
                const TableRow(
                  children: [
                    Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('ROLE', style: TextStyle(color: Color(0xFFBAC2DE), fontSize: 11, fontWeight: FontWeight.bold))),
                    Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('PID', style: TextStyle(color: Color(0xFFBAC2DE), fontSize: 11, fontWeight: FontWeight.bold))),
                    Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('STATE', style: TextStyle(color: Color(0xFFBAC2DE), fontSize: 11, fontWeight: FontWeight.bold))),
                    Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('RESTARTS', style: TextStyle(color: Color(0xFFBAC2DE), fontSize: 11, fontWeight: FontWeight.bold))),
                  ],
                ),
                // Rows
                ...processes.map((p) {
                  Color stateCol = const Color(0xFFA6ADC8);
                  if (p.state.toLowerCase() == 'running') {
                    stateCol = const Color(0xFFA6E3A1);
                  } else if (p.state.toLowerCase() == 'failed') {
                    stateCol = const Color(0xFFF38BA8);
                  }

                  return TableRow(
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: Color(0xFF313244), width: 0.5)),
                    ),
                    children: [
                      Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(p.role, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))),
                      Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(p.pid?.toString() ?? '--', style: const TextStyle(color: Color(0xFFBAC2DE), fontSize: 13, fontFamily: 'monospace'))),
                      Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(p.state.toUpperCase(), style: TextStyle(color: stateCol, fontSize: 13, fontWeight: FontWeight.bold, fontFamily: 'monospace'))),
                      Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(p.restartCount.toString(), style: const TextStyle(color: Color(0xFFBAC2DE), fontSize: 13))),
                    ],
                  );
                }).toList(),
              ],
            ),
        ],
      ),
    );
  }
}
