// lib/screens/project_console_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/project.dart';
import '../models/runtime_status.dart';
import '../services/providers.dart';
import '../widgets/terminal_logs_widget.dart';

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
                final isDarkMode = ref.read(isDarkModeProvider);
                final dialogBg = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
                final dialogTextColor = isDarkMode ? Colors.white : const Color(0xFF121212);
                final dialogSubtextColor = isDarkMode ? const Color(0xFFE0E0E0) : const Color(0xFF555555);

                return AlertDialog(
                  backgroundColor: dialogBg,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: Row(
                    children: const [
                      Icon(LucideIcons.shieldAlert, color: Color(0xFFFF9F1C), size: 28),
                      SizedBox(width: 12),
                      Text(
                        'PHYSICAL ACTUATOR CHECKLIST',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                  titleTextStyle: TextStyle(color: dialogTextColor),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'WARNING: Running in REAL mode activates high-torque robotic hardware. Please confirm all safety checkpoints:',
                        style: TextStyle(color: dialogSubtextColor, fontSize: 13),
                      ),
                      const SizedBox(height: 16),
                      CheckboxListTile(
                        value: checkStates[0],
                        title: Text('Workspace is cleared of all personnel and hazards.', style: TextStyle(fontSize: 13, color: dialogTextColor)),
                        activeColor: const Color(0xFFFF9F1C),
                        onChanged: (val) => setDialogState(() => checkStates[0] = val ?? false),
                      ),
                      CheckboxListTile(
                        value: checkStates[1],
                        title: Text('Emergency stop button is physically accessible.', style: TextStyle(fontSize: 13, color: dialogTextColor)),
                        activeColor: const Color(0xFFFF9F1C),
                        onChanged: (val) => setDialogState(() => checkStates[1] = val ?? false),
                      ),
                      CheckboxListTile(
                        value: checkStates[2],
                        title: Text('Robot physical limits and DH offsets verified.', style: TextStyle(fontSize: 13, color: dialogTextColor)),
                        activeColor: const Color(0xFFFF9F1C),
                        onChanged: (val) => setDialogState(() => checkStates[2] = val ?? false),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
                      onPressed: () => Navigator.pop(context, false),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: allChecked ? const Color(0xFFD92B2B) : (isDarkMode ? Colors.grey[800] : Colors.grey[300]),
                        foregroundColor: allChecked ? Colors.white : (isDarkMode ? Colors.grey[400] : Colors.grey[600]),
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

    final isDarkMode = ref.watch(isDarkModeProvider);
    final bgColor = isDarkMode ? const Color(0xFF121212) : const Color(0xFFF4F4F6);
    final textColor = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextColor = isDarkMode ? Colors.grey : const Color(0xFF555555);
    final innerBorderColor = isDarkMode ? const Color(0xFF313244) : const Color(0xFFB0B0B5);

    if (project == null) {
      return Scaffold(
        backgroundColor: bgColor,
        body: Center(child: Text('No active project selected.', style: TextStyle(color: subtextColor))),
      );
    }

    final status = statusAsyncValue.value;
    final isRunning = status?.state == RuntimeState.running;
    final isStarting = status?.state == RuntimeState.starting;
    final isOperational = isRunning || isStarting;

    final logsWsUrl = baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/logs';

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          Row(
            children: [
              // Left Column (Controls & Telemetry, 60% Width)
              Expanded(
                flex: 6,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Action Row (instead of appBar)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'OPERATOR CONSOLE',
                                style: TextStyle(fontSize: 10, color: subtextColor, letterSpacing: 1.5, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                project.name.toUpperCase(),
                                style: TextStyle(fontSize: 18, color: textColor, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              // START / STOP PROJECT Button
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isOperational ? const Color(0xFFC0392B) : const Color(0xFFD92B2B),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                ),
                                icon: _isBusy
                                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : Icon(isOperational ? LucideIcons.stopCircle : LucideIcons.playCircle, size: 16),
                                label: Text(
                                  isOperational ? 'STOP RUNTIME' : 'START RUNTIME',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                onPressed: _isBusy ? null : () => _toggleRuntime(project, status, isRealMode),
                              ),
                              const SizedBox(width: 12),
                              // E-HALT Button
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFC0392B),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                ),
                                icon: const Icon(LucideIcons.alertTriangle, size: 16),
                                label: const Text('E-HALT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                onPressed: () => _triggerEmergencyHalt(project),
                              ),
                            ],
                          )
                        ],
                      ),
                      const SizedBox(height: 24),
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
              Container(width: 1, color: innerBorderColor),
              // Right Column (Logs Console, 40% Width)
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RUNTIME LOGS',
                        style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5),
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
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(LucideIcons.checkCircle, color: Colors.white),
                          label: const Text(
                            'RESET SAFETY CONTROLLER',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                          onPressed: () async {
                            setState(() => _isBusy = true);
                            try {
                              await ref.read(apiClientProvider).haltProject(project.id);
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
          color: isSelected ? const Color(0xFFFF9F1C) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : const Color(0xFFE0E0E0),
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildMetricRow(RuntimeStatus? status, ProjectSummary project) {
    String runtimeVal = 'IDLE';
    Color runtimeCol = const Color(0xFF9E9E9E);
    if (status != null) {
      runtimeVal = status.state.name.toUpperCase();
      switch (status.state) {
        case RuntimeState.running:
          runtimeCol = const Color(0xFF2EA85C);
          break;
        case RuntimeState.starting:
        case RuntimeState.stopping:
          runtimeCol = const Color(0xFFFF9F1C);
          break;
        case RuntimeState.error:
          runtimeCol = const Color(0xFFC0392B);
          break;
        case RuntimeState.idle:
        default:
          runtimeCol = const Color(0xFF9E9E9E);
      }
    }

    final bridgeVal = status?.bridgeStatus ?? 'UNKNOWN';
    final bridgeCol = bridgeVal.toUpperCase() == 'CONNECTED' || bridgeVal.toUpperCase() == 'RUNNING'
        ? const Color(0xFF2EA85C)
        : const Color(0xFFFF9F1C);

    return Row(
      children: [
        Expanded(child: _buildStatusCard('RUNTIME', runtimeVal, runtimeCol, LucideIcons.cpu)),
        const SizedBox(width: 12),
        Expanded(child: _buildStatusCard('ROBOT', project.robotModel.toUpperCase(), const Color(0xFFD92B2B), LucideIcons.bot)),
        const SizedBox(width: 12),
        Expanded(child: _buildStatusCard('END EFFECTOR', project.endEffector.toUpperCase(), const Color(0xFFD92B2B), LucideIcons.hand)),
        const SizedBox(width: 12),
        Expanded(child: _buildStatusCard('BRIDGE', bridgeVal.toUpperCase(), bridgeCol, LucideIcons.radio)),
      ],
    );
  }

  Widget _buildStatusCard(String label, String value, Color color, IconData icon) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final cardColor = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
    final borderColor = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);
    final subtextColor = isDarkMode ? Colors.grey : const Color(0xFF555555);
    final textColor = isDarkMode ? Colors.white : const Color(0xFF121212);

    final bg = isDarkMode ? cardColor : color.withOpacity(0.06);
    final borderCol = isDarkMode ? borderColor : color.withOpacity(0.18);
    final valCol = isDarkMode ? color : textColor;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: isDarkMode ? subtextColor : textColor.withOpacity(0.6),
                  letterSpacing: 0.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Icon(icon, size: 14, color: color),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              color: valCol,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildDescriptionCard(ProjectSummary project, AsyncValue<Manifest?> manifestAsync) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final cardColor = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
    final innerBgColor = isDarkMode ? const Color(0xFF0B0B0B) : const Color(0xFFECECEF);
    final textColor = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextColor = isDarkMode ? Colors.grey : const Color(0xFF555555);
    final borderColor = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);

    return manifestAsync.when(
      data: (manifest) {
        if (manifest == null) return const SizedBox();
        final uri = Uri.parse(ref.read(controllerUrlProvider));
        final host = uri.host.isNotEmpty ? uri.host : '127.0.0.1';
        final bridgeAddress = 'ws://$host:8765';
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('PROJECT DESCRIPTION', style: TextStyle(fontSize: 10, color: subtextColor, fontWeight: FontWeight.bold)),
                  // OPEN STUDIO Action
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDarkMode ? const Color(0xFF282828) : const Color(0xFFE2E2E6),
                      foregroundColor: const Color(0xFFD92B2B),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: Color(0xFFD92B2B), width: 1),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                    icon: const Icon(LucideIcons.externalLink, size: 14),
                    label: const Text('OPEN STUDIO', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    onPressed: () {
                      ref.read(pendantTabProvider.notifier).state = PendantTab.studio;
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                manifest.project.description,
                style: TextStyle(fontSize: 14, color: textColor, height: 1.4),
              ),
              const SizedBox(height: 8),
              Text(
                bridgeAddress,
                style: TextStyle(fontSize: 12, color: subtextColor, fontFamily: 'monospace'),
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
                        color: innerBgColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.topic, style: const TextStyle(color: Color(0xFFD92B2B), fontSize: 13, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(
                            '${t.displayType.toUpperCase()} / ${t.timeoutSec}s',
                            style: TextStyle(color: subtextColor, fontSize: 11, fontFamily: 'monospace'),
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
        color: const Color(0xFFC0392B).withOpacity(0.1),
        child: Text('Error loading description: $err', style: const TextStyle(color: Color(0xFFC0392B))),
      ),
    );
  }

  Widget _buildWorkflowCard(ProjectSummary project, AsyncValue<Manifest?> manifestAsync, bool isOperational) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final cardColor = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
    final innerBgColor = isDarkMode ? const Color(0xFF0B0B0B) : const Color(0xFFECECEF);
    final textColor = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextColor = isDarkMode ? Colors.grey : const Color(0xFF555555);
    final borderColor = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);
    final enabledBorderColor = isDarkMode ? const Color(0xFF3C3C3C) : const Color(0xFFB0B0B5);

    return manifestAsync.when(
      data: (manifest) {
        if (manifest == null || manifest.workflowButtons.isEmpty) return const SizedBox();
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('WORKFLOW COMMANDS', style: TextStyle(fontSize: 10, color: subtextColor, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('MANIFEST-DEFINED OPERATOR ACTIONS', style: TextStyle(fontSize: 11, color: subtextColor)),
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
                          color: innerBgColor,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: enabled ? enabledBorderColor : borderColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(LucideIcons.play, size: 14, color: enabled ? const Color(0xFF2EA85C) : subtextColor),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    btn.label.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: enabled ? textColor : subtextColor,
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
                              style: TextStyle(fontSize: 11, color: subtextColor, fontFamily: 'monospace'),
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
    final isDarkMode = ref.watch(isDarkModeProvider);
    final cardColor = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
    final textColor = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextColor = isDarkMode ? Colors.grey : const Color(0xFF555555);
    final borderColor = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('MANAGED PROCESSES', style: TextStyle(fontSize: 10, color: subtextColor, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          if (processes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No managed processes are active.',
                style: TextStyle(color: subtextColor, fontSize: 13, fontStyle: FontStyle.italic),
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
                TableRow(
                  children: [
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('ROLE', style: TextStyle(color: subtextColor, fontSize: 11, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('PID', style: TextStyle(color: subtextColor, fontSize: 11, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('STATE', style: TextStyle(color: subtextColor, fontSize: 11, fontWeight: FontWeight.bold))),
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('RESTARTS', style: TextStyle(color: subtextColor, fontSize: 11, fontWeight: FontWeight.bold))),
                  ],
                ),
                // Rows
                ...processes.map((p) {
                  Color stateCol = const Color(0xFF9E9E9E);
                  if (p.state.toLowerCase() == 'running') {
                    stateCol = const Color(0xFF2EA85C);
                  } else if (p.state.toLowerCase() == 'failed') {
                    stateCol = const Color(0xFFC0392B);
                  }

                  return TableRow(
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: borderColor, width: 0.5)),
                    ),
                    children: [
                      Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(p.role, style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.bold))),
                      Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(p.pid?.toString() ?? '--', style: TextStyle(color: subtextColor, fontSize: 13, fontFamily: 'monospace'))),
                      Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(p.state.toUpperCase(), style: TextStyle(color: stateCol, fontSize: 13, fontWeight: FontWeight.bold, fontFamily: 'monospace'))),
                      Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(p.restartCount.toString(), style: TextStyle(color: subtextColor, fontSize: 13))),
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
