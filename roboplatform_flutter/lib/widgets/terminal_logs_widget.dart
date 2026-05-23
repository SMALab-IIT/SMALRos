// lib/widgets/terminal_logs_widget.dart

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class LogMessage {
  final String timestamp;
  final String level;
  final String message;
  final String role;
  final String stream;

  LogMessage({
    required this.timestamp,
    required this.level,
    required this.message,
    required this.role,
    required this.stream,
  });

  factory LogMessage.fromJson(Map<String, dynamic> json) {
    final message = json['line'] ?? json['message'] ?? '';
    final String stream = json['stream'] ?? 'stdout';
    final String role = json['role'] ?? 'system';
    
    String level = json['level'] ?? 'INFO';
    if (stream == 'stderr') {
      level = 'ERROR';
    }

    final String timestamp = json['timestamp'] ?? 
        DateTime.now().toIso8601String().substring(11, 19);

    return LogMessage(
      timestamp: timestamp,
      level: level,
      message: message,
      role: role,
      stream: stream,
    );
  }
}

class TerminalLogsWidget extends StatefulWidget {
  final String logsWsUrl;
  final int maxBufferSize;

  const TerminalLogsWidget({
    super.key,
    required this.logsWsUrl,
    this.maxBufferSize = 500,
  });

  @override
  State<TerminalLogsWidget> createState() => _TerminalLogsWidgetState();
}

class _TerminalLogsWidgetState extends State<TerminalLogsWidget> {
  final List<LogMessage> _logsBuffer = [];
  final ScrollController _scrollController = ScrollController();
  WebSocketChannel? _wsChannel;
  StreamSubscription? _subscription;
  bool _autoScroll = true;
  String _selectedRole = 'all';

  @override
  void initState() {
    super.initState();
    _initWebSocket();
    _scrollController.addListener(_onScroll);
  }

  void _initWebSocket() {
    _subscription?.cancel();
    _wsChannel?.sink.close();
    try {
      _wsChannel = WebSocketChannel.connect(Uri.parse(widget.logsWsUrl));
      _subscription = _wsChannel!.stream.listen(
        (event) {
          if (!mounted) return;
          try {
            final data = jsonDecode(event as String);
            final log = LogMessage.fromJson(data);
            setState(() {
              if (_logsBuffer.length >= widget.maxBufferSize) {
                _logsBuffer.removeAt(0);
              }
              _logsBuffer.add(log);
            });
            _scrollToBottom();
          } catch (e) {
            // Silently swallow formatting issues
          }
        },
        onError: (err) {
          if (!mounted) return;
          _appendSystemMessage('WebSocket connection error: $err');
        },
        onDone: () {
          if (!mounted) return;
          _appendSystemMessage('Logs WebSocket disconnected. Reconnecting in 5s...');
          Future.delayed(const Duration(seconds: 5), () {
            if (mounted) _initWebSocket();
          });
        },
      );
    } catch (e) {
      _appendSystemMessage('Failed to initialize logs socket: $e');
    }
  }

  void _appendSystemMessage(String msg) {
    if (!mounted) return;
    setState(() {
      _logsBuffer.add(LogMessage(
        timestamp: DateTime.now().toIso8601String().substring(11, 19),
        level: 'SYSTEM',
        message: msg,
        role: 'system',
        stream: 'stdout',
      ));
    });
    _scrollToBottom();
  }

  void _onScroll() {
    // If the user scrolls up past a certain threshold, turn off auto-scroll
    if (_scrollController.hasClients) {
      final pos = _scrollController.position;
      final atBottom = pos.maxScrollExtent - pos.pixels < 30;
      if (atBottom != _autoScroll) {
        setState(() {
          _autoScroll = atBottom;
        });
      }
    }
  }

  void _scrollToBottom() {
    if (_autoScroll && _scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    }
  }

  Set<String> get _availableRoles {
    final Set<String> roles = {'all'};
    for (var log in _logsBuffer) {
      if (log.role.isNotEmpty) {
        roles.add(log.role);
      }
    }
    return roles;
  }

  String _getRoleDisplayName(String role) {
    switch (role.toLowerCase()) {
      case 'all':
        return 'All Terminals';
      case 'system':
        return 'System Session';
      case 'sim_stack':
        return 'Simulation Stack';
      case 'robot_driver':
        return 'Robot Driver';
      case 'moveit_config':
        return 'MoveIt Planning';
      case 'workflow':
        return 'Workflow Runner';
      default:
        return role
            .replaceAll('_', ' ')
            .split(' ')
            .map((str) => str.isNotEmpty
                ? '${str[0].toUpperCase()}${str.substring(1)}'
                : '')
            .join(' ');
    }
  }

  List<LogMessage> get _filteredLogs {
    if (_selectedRole == 'all') {
      return _logsBuffer;
    }
    return _logsBuffer
        .where((log) => log.role.toLowerCase() == _selectedRole.toLowerCase())
        .toList();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _subscription?.cancel();
    _wsChannel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF11111B), // Shell black
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF313244)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Console header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: const Color(0xFF181825),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.terminal, size: 16, color: Color(0xFFA6E3A1)),
                      const SizedBox(width: 6),
                      const Text(
                        'Console',
                        style: TextStyle(
                          color: Color(0xFFCDD6F4),
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Terminal instances selector
                      Flexible(
                        child: Container(
                          height: 24,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF313244),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFF45475A)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: _selectedRole,
                              dropdownColor: const Color(0xFF1E1E2E),
                              icon: const Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(LucideIcons.chevronDown, size: 10, color: Color(0xFFCDD6F4)),
                              ),
                              isDense: true,
                              style: const TextStyle(
                                color: Color(0xFFCDD6F4),
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                              onChanged: (String? newValue) {
                                if (newValue != null) {
                                  setState(() {
                                    _selectedRole = newValue;
                                  });
                                  _scrollToBottom();
                                }
                              },
                              items: _availableRoles
                                  .map<DropdownMenuItem<String>>((String role) {
                                return DropdownMenuItem<String>(
                                  value: role,
                                  child: Text(
                                    _getRoleDisplayName(role),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '(${_filteredLogs.length})',
                        style: const TextStyle(color: Colors.grey, fontSize: 10),
                      )
                    ],
                  ),
                ),
                Row(
                  children: [
                    // Lock Auto Scroll button
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _autoScroll = !_autoScroll;
                          if (_autoScroll) _scrollToBottom();
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _autoScroll ? const Color(0xFF313244) : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFF313244)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _autoScroll ? LucideIcons.lock : LucideIcons.unlock,
                              size: 12,
                              color: _autoScroll ? const Color(0xFFA6E3A1) : Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Auto-scroll',
                              style: TextStyle(
                                color: _autoScroll ? const Color(0xFFA6E3A1) : Colors.grey,
                                fontSize: 11,
                              ),
                            )
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(LucideIcons.trash2, size: 14, color: Color(0xFFF38BA8)),
                      onPressed: () {
                        setState(() {
                          _logsBuffer.clear();
                        });
                      },
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                    )
                  ],
                )
              ],
            ),
          ),
          // Console text output area
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: ListView.builder(
                controller: _scrollController,
                itemCount: _filteredLogs.length,
                itemBuilder: (context, index) {
                  final log = _filteredLogs[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2.0),
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: Color(0xFFCDD6F4),
                        ),
                        children: [
                          TextSpan(
                            text: '[${log.timestamp}] ',
                            style: const TextStyle(color: Color(0xFF9399B2)),
                          ),
                          if (_selectedRole == 'all' && log.role.isNotEmpty && log.role != 'system')
                            TextSpan(
                              text: '${log.role.toUpperCase()} ',
                              style: const TextStyle(
                                  color: Color(0xFFB4BEFE),
                                  fontWeight: FontWeight.bold),
                            ),
                          TextSpan(
                            text: '${log.level.padRight(5)} ',
                            style: TextStyle(color: _getLevelColor(log.level), fontWeight: FontWeight.bold),
                          ),
                          TextSpan(text: log.message),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getLevelColor(String level) {
    switch (level.toUpperCase()) {
      case 'ERROR':
        return const Color(0xFFF38BA8); // Red
      case 'WARNING':
      case 'WARN':
        return const Color(0xFFFAB387); // Orange
      case 'SYSTEM':
        return const Color(0xFFF9E2AF); // Yellow
      case 'DEBUG':
        return const Color(0xFF94E2D5); // Teal
      case 'INFO':
      default:
        return const Color(0xFFA6E3A1); // Green
    }
  }
}
