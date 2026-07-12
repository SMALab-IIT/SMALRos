// lib/widgets/roboglove/panel_layout_renderer.dart

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/panel_layout.dart';
import '../../models/project.dart';
import '../../services/api_client.dart';
import '../../services/providers.dart';
import '../joint_state_visualizer.dart';
import '../terminal_logs_widget.dart';
import 'topic_inspector_panel.dart';
import 'camera_panel.dart';
import 'chat_panel.dart';

class PanelLayoutRenderer extends ConsumerWidget {
  final PanelNode node;
  final Function(PanelNode) onReplace;
  final VoidCallback? onClose;
  
  final ProjectSummary project;
  final Manifest manifest;
  final ApiClient apiClient;
  final String baseUrl;
  
  // State from parent dashboard screen to pass to custom panels if needed
  final bool isBusy;
  final bool isHalted;
  final Function(WorkflowButton) onExecuteWorkflow;

  const PanelLayoutRenderer({
    super.key,
    required this.node,
    required this.onReplace,
    this.onClose,
    required this.project,
    required this.manifest,
    required this.apiClient,
    required this.baseUrl,
    required this.isBusy,
    required this.isHalted,
    required this.onExecuteWorkflow,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    if (node is SplitNode) {
      final split = node as SplitNode;
      return LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final totalHeight = constraints.maxHeight;

          // Enforce minimum sizes of 100 pixels for each panel
          const double minSize = 100.0;
          double ratio = split.ratio;

          if (split.isVertical) {
            // Constrain ratio based on width limits
            final minRatio = minSize / max(totalWidth, 1.0);
            final maxRatio = 1.0 - minRatio;
            if (minRatio < maxRatio) {
              ratio = ratio.clamp(minRatio, maxRatio);
            }
            
            final remainingWidth = max(0.0, totalWidth - 6.0);
            final widthA = remainingWidth * ratio;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: widthA,
                  child: PanelLayoutRenderer(
                    node: split.childA,
                    onReplace: (newChild) => onReplace(
                      split.copyWith(childA: newChild, ratio: ratio),
                    ),
                    onClose: () => onReplace(split.childB),
                    project: project,
                    manifest: manifest,
                    apiClient: apiClient,
                    baseUrl: baseUrl,
                    isBusy: isBusy,
                    isHalted: isHalted,
                    onExecuteWorkflow: onExecuteWorkflow,
                  ),
                ),
                // Vertical Splitter Handle
                GestureDetector(
                  onHorizontalDragUpdate: (details) {
                    final deltaRatio = details.delta.dx / max(totalWidth, 1.0);
                    final newRatio = (split.ratio + deltaRatio).clamp(0.05, 0.95);
                    onReplace(split.copyWith(ratio: newRatio));
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeLeftRight,
                    child: Container(
                      width: 6,
                      color: isDarkMode ? const Color(0xFF11111B) : const Color(0xFFECECEF), // Theme-reactive gutter
                      child: Center(
                        child: Container(
                          width: 2,
                          height: 40,
                          decoration: BoxDecoration(
                            color: isDarkMode ? const Color(0xFF45475A) : const Color(0xFFB0B0B5),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: PanelLayoutRenderer(
                    node: split.childB,
                    onReplace: (newChild) => onReplace(
                      split.copyWith(childB: newChild, ratio: ratio),
                    ),
                    onClose: () => onReplace(split.childA),
                    project: project,
                    manifest: manifest,
                    apiClient: apiClient,
                    baseUrl: baseUrl,
                    isBusy: isBusy,
                    isHalted: isHalted,
                    onExecuteWorkflow: onExecuteWorkflow,
                  ),
                ),
              ],
            );
          } else {
            // Horizontal Split (top/bottom)
            final minRatio = minSize / max(totalHeight, 1.0);
            final maxRatio = 1.0 - minRatio;
            if (minRatio < maxRatio) {
              ratio = ratio.clamp(minRatio, maxRatio);
            }

            final remainingHeight = max(0.0, totalHeight - 6.0);
            final heightA = remainingHeight * ratio;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: heightA,
                  child: PanelLayoutRenderer(
                    node: split.childA,
                    onReplace: (newChild) => onReplace(
                      split.copyWith(childA: newChild, ratio: ratio),
                    ),
                    onClose: () => onReplace(split.childB),
                    project: project,
                    manifest: manifest,
                    apiClient: apiClient,
                    baseUrl: baseUrl,
                    isBusy: isBusy,
                    isHalted: isHalted,
                    onExecuteWorkflow: onExecuteWorkflow,
                  ),
                ),
                // Horizontal Splitter Handle
                GestureDetector(
                  onVerticalDragUpdate: (details) {
                    final deltaRatio = details.delta.dy / max(totalHeight, 1.0);
                    final newRatio = (split.ratio + deltaRatio).clamp(0.05, 0.95);
                    onReplace(split.copyWith(ratio: newRatio));
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeUpDown,
                    child: Container(
                      height: 6,
                      color: isDarkMode ? const Color(0xFF11111B) : const Color(0xFFECECEF), // Theme-reactive gutter
                      child: Center(
                        child: Container(
                          width: 40,
                          height: 2,
                          decoration: BoxDecoration(
                            color: isDarkMode ? const Color(0xFF45475A) : const Color(0xFFB0B0B5),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: PanelLayoutRenderer(
                    node: split.childB,
                    onReplace: (newChild) => onReplace(
                      split.copyWith(childB: newChild, ratio: ratio),
                    ),
                    onClose: () => onReplace(split.childA),
                    project: project,
                    manifest: manifest,
                    apiClient: apiClient,
                    baseUrl: baseUrl,
                    isBusy: isBusy,
                    isHalted: isHalted,
                    onExecuteWorkflow: onExecuteWorkflow,
                  ),
                ),
              ],
            );
          }
        },
      );
    } else {
      // Leaf Node panel viewport
      final leaf = node as LeafNode;
      return Container(
        margin: const EdgeInsets.all(2.0),
        decoration: BoxDecoration(
          color: isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFFFFFFF), // Catppuccin Base panel card / White
          borderRadius: BorderRadius.circular(8.0),
          border: Border.all(color: isDarkMode ? const Color(0xFF313244) : const Color(0xFFD2D2D6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // Panel Header Bar
            _buildPanelHeader(leaf, isDarkMode),
            // Panel Content Area
            Expanded(
              child: _buildPanelContent(leaf, isDarkMode),
            ),
          ],
        ),
      );
    }
  }

  Widget _buildPanelHeader(LeafNode leaf, bool isDarkMode) {
    IconData getHeaderIcon(String type) {
      switch (type) {
        case '3D Viewport':
          return LucideIcons.box;
        case 'Camera Image':
          return LucideIcons.camera;
        case 'Logs Console':
          return LucideIcons.terminal;
        case 'Topic Inspector':
          return LucideIcons.eye;
        case 'Workflow Controls':
          return LucideIcons.workflow;
        case 'AI Chat':
          return LucideIcons.messageCircle;
        default:
          return LucideIcons.layoutGrid;
      }
    }

    final headerBg = isDarkMode ? const Color(0xFF181825) : const Color(0xFFF4F4F6);
    final borderCol = isDarkMode ? const Color(0xFF313244) : const Color(0xFFD2D2D6);
    final textCol = isDarkMode ? Colors.white : const Color(0xFF121212);
    final blueCol = isDarkMode ? const Color(0xFF89B4FA) : const Color(0xFF1F6FEB);
    final dropdownBg = isDarkMode ? const Color(0xFF181825) : const Color(0xFFFFFFFF);

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(
          bottom: BorderSide(color: borderCol),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Icon + Panel Type Selection Dropdown
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                getHeaderIcon(leaf.panelType),
                color: blueCol,
                size: 16,
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: leaf.panelType,
                style: TextStyle(
                  color: textCol,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
                dropdownColor: dropdownBg,
                underline: const SizedBox(),
                icon: const Icon(LucideIcons.chevronDown, color: Colors.grey, size: 12),
                onChanged: (newType) {
                  if (newType != null) {
                    onReplace(LeafNode(panelType: newType));
                  }
                },
                items: [
                  DropdownMenuItem(value: '3D Viewport', child: Text('3D Viewport', style: TextStyle(color: textCol))),
                  DropdownMenuItem(value: 'Camera Image', child: Text('Camera Image', style: TextStyle(color: textCol))),
                  DropdownMenuItem(value: 'Logs Console', child: Text('Logs Console', style: TextStyle(color: textCol))),
                  DropdownMenuItem(value: 'Topic Inspector', child: Text('Topic Inspector', style: TextStyle(color: textCol))),
                  DropdownMenuItem(value: 'Workflow Controls', child: Text('Workflow Controls', style: TextStyle(color: textCol))),
                  DropdownMenuItem(value: 'AI Chat', child: Text('AI Chat', style: TextStyle(color: textCol))),
                ],
              ),
            ],
          ),
          
          // Right: Split & Close Actions
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(LucideIcons.columns, size: 14, color: Colors.grey),
                tooltip: 'Split Vertically',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  onReplace(
                    SplitNode(
                      isVertical: true,
                      ratio: 0.5,
                      childA: leaf,
                      childB: LeafNode(panelType: 'Topic Inspector'),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(LucideIcons.rows, size: 14, color: Colors.grey),
                tooltip: 'Split Horizontally',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  onReplace(
                    SplitNode(
                      isVertical: false,
                      ratio: 0.5,
                      childA: leaf,
                      childB: LeafNode(panelType: 'Topic Inspector'),
                    ),
                  );
                },
              ),
              if (onClose != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  icon: Icon(LucideIcons.x, size: 14, color: isDarkMode ? const Color(0xFFF38BA8) : const Color(0xFFD92B2B)),
                  tooltip: 'Close Panel',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onClose,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPanelContent(LeafNode leaf, bool isDarkMode) {
    switch (leaf.panelType) {
      case '3D Viewport':
        return JointStateVisualizer(
          robotModel: project.robotModel,
          endEffector: project.endEffector,
          telemetryWsUrl: baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/telemetry',
        );
      case 'Camera Image':
        return CameraPanel(
          baseUrl: baseUrl,
          initialTopic: leaf.topic,
        );
      case 'Logs Console':
        return TerminalLogsWidget(
          logsWsUrl: baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/logs',
        );
      case 'Topic Inspector':
        return TopicInspectorPanel(
          foxgloveWsUrl: baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/simulation/ws/foxglove',
        );
      case 'Workflow Controls':
        return _buildWorkflowControls(isDarkMode);
      case 'AI Chat':
        return ChatPanel(baseUrl: baseUrl, apiClient: apiClient, projectId: project.id);
      default:
        return const Center(
          child: Text(
            'Unknown panel type',
            style: TextStyle(color: Colors.grey),
          ),
        );
    }
  }

  Widget _buildWorkflowControls(bool isDarkMode) {
    final buttons = manifest.workflowButtons;
    if (buttons.isEmpty) {
      return const Center(
        child: Text(
          'No workflow buttons defined in manifest',
          style: TextStyle(color: Colors.grey, fontSize: 13),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.workflow, color: isDarkMode ? const Color(0xFFFAB387) : const Color(0xFFE28413), size: 16),
              const SizedBox(width: 8),
              Text(
                'Workflow Commands',
                style: TextStyle(color: isDarkMode ? Colors.white : const Color(0xFF121212), fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: buttons.map((btn) {
              final allowed = !isHalted && !isBusy;
              return ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDarkMode ? const Color(0xFF313244) : const Color(0xFFECECEF),
                  side: BorderSide(color: isDarkMode ? const Color(0xFF45475A) : const Color(0xFFD2D2D6)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onPressed: allowed ? () => onExecuteWorkflow(btn) : null,
                child: Text(
                  btn.label,
                  style: TextStyle(color: isDarkMode ? const Color(0xFFCDD6F4) : const Color(0xFF121212), fontWeight: FontWeight.bold),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
