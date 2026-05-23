// lib/widgets/roboglove/sidebar_drawer.dart

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../models/project.dart';

class SidebarDrawer extends StatefulWidget {
  final ProjectSummary project;
  final Manifest manifest;
  final ProjectStatus currentStatus;
  final bool isRealMode;
  final bool isBusy;
  final bool isHalted;
  final VoidCallback onToggleRuntime;
  final Function(bool) onModeChanged;
  final VoidCallback onTriggerEmergencyHalt;
  final Function(String) onAddPanel;
  final String baseUrl;
  final Function(double) onWidthChanged;

  const SidebarDrawer({
    super.key,
    required this.project,
    required this.manifest,
    required this.currentStatus,
    required this.isRealMode,
    required this.isBusy,
    required this.isHalted,
    required this.onToggleRuntime,
    required this.onModeChanged,
    required this.onTriggerEmergencyHalt,
    required this.onAddPanel,
    required this.baseUrl,
    required this.onWidthChanged,
  });

  @override
  State<SidebarDrawer> createState() => _SidebarDrawerState();
}

class _SidebarDrawerState extends State<SidebarDrawer> {
  WebSocketChannel? _foxgloveChannel;
  StreamSubscription? _foxgloveSubscription;
  Timer? _reconnectTimer;
  bool _isBridgeConnected = false;

  List<Map<String, String>> _activeTopics = [];
  String _topicSearchQuery = '';

  // Foxglove Dual-Pane Navigation State
  String _activeTab = 'diagnostics'; // 'diagnostics' | 'panels' | 'topics'
  bool _isDetailOpen = true;

  @override
  void initState() {
    super.initState();
    _connectToFoxgloveBridge();
  }

  void _connectToFoxgloveBridge() {
    _reconnectTimer?.cancel();
    _foxgloveSubscription?.cancel();
    _foxgloveChannel?.sink.close();

    final wsUrl = widget.baseUrl
            .replaceAll('http://', 'ws://')
            .replaceAll('https://', 'wss://') +
        '/simulation/ws/foxglove';

    try {
      _foxgloveChannel = WebSocketChannel.connect(Uri.parse(wsUrl));
      _foxgloveSubscription = _foxgloveChannel!.stream.listen(
        (data) {
          if (!_isBridgeConnected) {
            setState(() {
              _isBridgeConnected = true;
            });
          }

          Map<String, dynamic>? msg;
          if (data is Map) {
            msg = Map<String, dynamic>.from(data);
          } else if (data is String) {
            try {
              msg = jsonDecode(data);
            } catch (_) {}
          }

          if (msg != null) {
            try {
              final String op = msg['op'] ?? '';
              if (op == 'advertise') {
                final List<dynamic> channelsList = msg['channels'] ?? [];
                final List<Map<String, String>> topics = [];

                for (var chan in channelsList) {
                  topics.add({
                    'topic': chan['topic'] ?? '',
                    'type': chan['schemaName'] ?? '',
                  });
                }

                setState(() {
                  _activeTopics = topics;
                });
              }
            } catch (e) {
              // Ignore parse errors
            }
          }
        },
        onError: (err) {
          _handleDisconnect();
        },
        onDone: () {
          _handleDisconnect();
        },
        cancelOnError: true,
      );
    } catch (e) {
      _handleDisconnect();
    }
  }

  void _handleDisconnect() {
    setState(() {
      _isBridgeConnected = false;
      _activeTopics = [];
    });
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    if (!mounted) return;
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        _connectToFoxgloveBridge();
      }
    });
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _foxgloveSubscription?.cancel();
    _foxgloveChannel?.sink.close();
    super.dispose();
  }

  void _onTabTap(String tab) {
    if (_activeTab == tab) {
      setState(() {
        _isDetailOpen = !_isDetailOpen;
      });
    } else {
      setState(() {
        _activeTab = tab;
        _isDetailOpen = true;
      });
    }
    widget.onWidthChanged(_isDetailOpen ? 320.0 : 55.0);
  }

  @override
  Widget build(BuildContext context) {
    final filteredTopics = _activeTopics.where((t) {
      final topic = t['topic']!.toLowerCase();
      final type = t['type']!.toLowerCase();
      final query = _topicSearchQuery.toLowerCase();
      return topic.contains(query) || type.contains(query);
    }).toList();

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        color: Color(0xFF1E1E2E), // Catppuccin Base panel
        border: Border(
          right: BorderSide(color: Color(0xFF313244)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Thin Icon Ribbon Column (width: 55.0)
          Container(
            width: 55.0,
            decoration: const BoxDecoration(
              color: Color(0xFF181825), // Catppuccin Mantle
              border: Border(
                right: BorderSide(color: Color(0xFF313244)),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 16),
                _buildRibbonTabItem('diagnostics', LucideIcons.activity, 'Cockpit & Diagnostics'),
                const SizedBox(height: 12),
                _buildRibbonTabItem('panels', LucideIcons.layoutGrid, 'Workspace Panels'),
                const SizedBox(height: 12),
                _buildRibbonTabItem('topics', LucideIcons.radio, 'Active ROS2 Topics'),
                const Spacer(),
                _buildBottomStatusIndicator(),
                const SizedBox(height: 16),
              ],
            ),
          ),

          // 2. Sliding Detail Pane (width: 265.0 or 0.0px)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            width: _isDetailOpen ? 265.0 : 0.0,
            clipBehavior: Clip.antiAlias,
            decoration: const BoxDecoration(
              color: Color(0xFF1E1E2E), // Catppuccin Base
            ),
            child: SizedBox(
              width: 265.0, // Prevent wrapping under shrinking animation
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildDetailHeader(),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12.0),
                      child: _buildDetailContent(filteredTopics),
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

  Widget _buildRibbonTabItem(String tab, IconData icon, String tooltip) {
    final isActive = _activeTab == tab;
    final isDetailVisibleAndActive = isActive && _isDetailOpen;
    final color = isDetailVisibleAndActive ? const Color(0xFFFAB387) : const Color(0xFFCDD6F4); // Peach or Text

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => _onTabTap(tab),
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Left accent indicator bar
              if (isActive)
                Positioned(
                  left: 0,
                  top: 12,
                  bottom: 12,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: isDetailVisibleAndActive ? const Color(0xFFFAB387) : const Color(0xFF89B4FA),
                      borderRadius: const BorderRadius.only(
                        topRight: Radius.circular(2),
                        bottomRight: Radius.circular(2),
                      ),
                    ),
                  ),
                ),
              // Icon with background highlight
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDetailVisibleAndActive
                      ? const Color(0xFFFAB387).withOpacity(0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomStatusIndicator() {
    final statusColor = widget.currentStatus == ProjectStatus.running ? const Color(0xFFA6E3A1) : Colors.grey;
    return Tooltip(
      message: widget.currentStatus == ProjectStatus.running ? 'Runtime: Running' : 'Runtime: Idle',
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: statusColor,
          shape: BoxShape.circle,
          boxShadow: [
            if (widget.currentStatus == ProjectStatus.running)
              BoxShadow(
                color: const Color(0xFFA6E3A1).withOpacity(0.4),
                blurRadius: 6,
                spreadRadius: 2,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailHeader() {
    String title = '';
    IconData icon = LucideIcons.helpCircle;
    Color iconColor = const Color(0xFFCDD6F4);

    switch (_activeTab) {
      case 'diagnostics':
        title = 'DIAGNOSTICS';
        icon = LucideIcons.activity;
        iconColor = const Color(0xFFF38BA8);
        break;
      case 'panels':
        title = 'PANEL CATALOG';
        icon = LucideIcons.layoutGrid;
        iconColor = const Color(0xFF89B4FA);
        break;
      case 'topics':
        title = 'ROS2 TOPICS';
        icon = LucideIcons.radio;
        iconColor = const Color(0xFFFAB387);
        break;
    }

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      decoration: const BoxDecoration(
        color: Color(0xFF181825), // Mantle header
        border: Border(
          bottom: BorderSide(color: Color(0xFF313244)),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
                letterSpacing: 1.2,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(LucideIcons.chevronLeft, color: Colors.grey, size: 16),
            tooltip: 'Collapse detail panel',
            onPressed: () {
              setState(() {
                _isDetailOpen = false;
              });
              widget.onWidthChanged(55.0);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDetailContent(List<Map<String, String>> filteredTopics) {
    switch (_activeTab) {
      case 'diagnostics':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildStatusCard(),
            const SizedBox(height: 12),
            _buildEngineSelectorCard(),
            const SizedBox(height: 12),
            _buildRuntimeButtonsCard(),
          ],
        );
      case 'panels':
        return _buildPanelCatalogSection();
      case 'topics':
        return _buildTopicsExplorerSection(filteredTopics);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildStatusCard() {
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: const Color(0xFF11111B),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0xFF313244)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'HARDWARE METRICS',
            style: TextStyle(
              color: Color(0xFFCDD6F4),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          _buildMetricRow('Robot Type', widget.project.robotModel, LucideIcons.bot, const Color(0xFF89B4FA)),
          const SizedBox(height: 6),
          _buildMetricRow('End Effector', widget.project.endEffector, LucideIcons.hand, const Color(0xFFA6E3A1)),
          const SizedBox(height: 6),
          _buildMetricRow(
            'Safety Controller',
            widget.isHalted ? 'HALTED' : 'NORMAL',
            widget.isHalted ? LucideIcons.shieldAlert : LucideIcons.shieldCheck,
            widget.isHalted ? const Color(0xFFF38BA8) : const Color(0xFFA6E3A1),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricRow(String label, String value, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 8),
        Text(
          '$label:',
          style: const TextStyle(color: Colors.grey, fontSize: 11),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildEngineSelectorCard() {
    final activeColor = widget.isRealMode ? const Color(0xFFFAB387) : const Color(0xFF89B4FA);
    final allowed = widget.currentStatus != ProjectStatus.running && !widget.isBusy;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: const Color(0xFF11111B),
        borderRadius: BorderRadius.circular(12.0),
        border: Border.all(color: const Color(0xFF313244)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                widget.isRealMode ? LucideIcons.cpu : LucideIcons.monitorPlay,
                color: activeColor,
                size: 16,
              ),
              const SizedBox(width: 8),
              Text(
                widget.isRealMode ? 'PHYSICAL MOTORS' : 'GAZEBO SIMULATOR',
                style: TextStyle(
                  color: activeColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          SizedBox(
            height: 28,
            child: Switch(
              value: widget.isRealMode,
              activeColor: const Color(0xFFFAB387),
              activeTrackColor: const Color(0xFFFAB387).withOpacity(0.3),
              inactiveThumbColor: const Color(0xFF89B4FA),
              inactiveTrackColor: const Color(0xFF89B4FA).withOpacity(0.3),
              onChanged: allowed ? (val) => widget.onModeChanged(val) : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRuntimeButtonsCard() {
    final isRunning = widget.currentStatus == ProjectStatus.running;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Start/Stop runtime button
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: isRunning
                ? const Color(0xFF313244)
                : (widget.isRealMode ? const Color(0xFFFAB387) : const Color(0xFF89B4FA)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            disabledBackgroundColor: Colors.grey.withOpacity(0.2),
          ),
          icon: Icon(
            isRunning ? LucideIcons.stopCircle : LucideIcons.playCircle,
            color: isRunning ? const Color(0xFFF38BA8) : const Color(0xFF11111B),
            size: 16,
          ),
          label: Text(
            isRunning ? 'STOP RUNTIME' : 'START RUNTIME',
            style: TextStyle(
              color: isRunning ? const Color(0xFFF38BA8) : const Color(0xFF11111B),
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          onPressed: widget.isBusy ? null : widget.onToggleRuntime,
        ),
        const SizedBox(height: 8),
        // Emergency halt pendant button
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFF38BA8),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          icon: const Icon(LucideIcons.shieldAlert, color: Color(0xFF11111B), size: 16),
          label: const Text(
            'EMERGENCY HALT',
            style: TextStyle(
              color: Color(0xFF11111B),
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          onPressed: isRunning ? widget.onTriggerEmergencyHalt : null,
        ),
      ],
    );
  }

  Widget _buildPanelCatalogSection() {
    final List<Map<String, dynamic>> panelCatalog = [
      {'name': '3D Viewport', 'icon': LucideIcons.box, 'desc': 'Interactive robot joint rendering.'},
      {'name': 'Camera Image', 'icon': LucideIcons.camera, 'desc': 'Subscribes to live camera feed.'},
      {'name': 'Logs Console', 'icon': LucideIcons.terminal, 'desc': 'Filters multi-role debug logs.'},
      {'name': 'Topic Inspector', 'icon': LucideIcons.eye, 'desc': 'Drill down ROS2 topic JSON packages.'},
      {'name': 'Workflow Controls', 'icon': LucideIcons.workflow, 'desc': 'Execute operator macro buttons.'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(LucideIcons.layoutGrid, color: Color(0xFFFAB387), size: 14),
            SizedBox(width: 8),
            Text(
              'WORKSPACE PANEL CATALOG',
              style: TextStyle(
                color: Color(0xFFCDD6F4),
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: panelCatalog.length,
          separatorBuilder: (context, index) => const SizedBox(height: 6),
          itemBuilder: (context, index) {
            final panel = panelCatalog[index];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF11111B),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF313244)),
              ),
              child: Row(
                children: [
                  Icon(panel['icon'] as IconData, color: const Color(0xFF89B4FA), size: 16),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          panel['name'] as String,
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          panel['desc'] as String,
                          style: const TextStyle(color: Colors.grey, fontSize: 9),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.plusCircle, color: Color(0xFFA6E3A1), size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'Insert panel into layout',
                    onPressed: () => widget.onAddPanel(panel['name'] as String),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildTopicsExplorerSection(List<Map<String, String>> filteredTopics) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(LucideIcons.radio, color: Color(0xFFFAB387), size: 14),
                SizedBox(width: 8),
                Text(
                  'ACTIVE ROS2 TOPICS',
                  style: TextStyle(
                    color: Color(0xFFCDD6F4),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: _isBridgeConnected ? const Color(0xFFA6E3A1) : Colors.grey,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  _isBridgeConnected ? 'ACTIVE' : 'OFFLINE',
                  style: TextStyle(
                    color: _isBridgeConnected ? const Color(0xFFA6E3A1) : Colors.grey,
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Search bar
        Container(
          height: 32,
          decoration: BoxDecoration(
            color: const Color(0xFF11111B),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF313244)),
          ),
          child: TextField(
            style: const TextStyle(color: Colors.white, fontSize: 11),
            decoration: const InputDecoration(
              hintText: 'Filter active topics...',
              hintStyle: TextStyle(color: Colors.grey, fontSize: 11),
              prefixIcon: Icon(LucideIcons.search, color: Colors.grey, size: 12),
              border: InputBorder.none,
              contentPadding: EdgeInsets.only(bottom: 12),
            ),
            onChanged: (val) {
              setState(() {
                _topicSearchQuery = val;
              });
            },
          ),
        ),
        const SizedBox(height: 8),
        if (filteredTopics.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF11111B),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                _isBridgeConnected
                    ? 'No topics match search'
                    : 'Bridge offline. Waiting for socket...',
                style: const TextStyle(color: Colors.grey, fontSize: 10, fontStyle: FontStyle.italic),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          Container(
            constraints: const BoxConstraints(maxHeight: 200),
            decoration: BoxDecoration(
              color: const Color(0xFF11111B),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF313244)),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: filteredTopics.length,
              separatorBuilder: (context, index) => const Divider(color: Color(0xFF313244), height: 1),
              itemBuilder: (context, index) {
                final topic = filteredTopics[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        topic['topic']!,
                        style: const TextStyle(
                          color: Color(0xFFCDD6F4),
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        topic['type']!,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontFamily: 'monospace',
                          fontSize: 8,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
