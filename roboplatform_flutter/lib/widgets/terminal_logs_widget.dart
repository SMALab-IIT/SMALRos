// lib/widgets/terminal_logs_widget.dart

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../services/providers.dart';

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

class TerminalLogsWidget extends ConsumerStatefulWidget {
  final String logsWsUrl;
  final int maxBufferSize;

  const TerminalLogsWidget({
    super.key,
    required this.logsWsUrl,
    this.maxBufferSize = 500,
  });

  @override
  ConsumerState<TerminalLogsWidget> createState() => _TerminalLogsWidgetState();
}

class _TerminalLogsWidgetState extends ConsumerState<TerminalLogsWidget> {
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
    final isDarkMode = ref.watch(isDarkModeProvider);
    final cardBg = isDarkMode ? const Color(0xFF11111B) : const Color(0xFFF8F8FA);
    final headerBg = isDarkMode ? const Color(0xFF181825) : const Color(0xFFECECEF);
    final borderCol = isDarkMode ? const Color(0xFF313244) : const Color(0xFFD2D2D6);
    final textCol = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextCol = isDarkMode ? Colors.grey : const Color(0xFF555555);
    final greenCol = isDarkMode ? const Color(0xFFA6E3A1) : const Color(0xFF2EA85C);
    final redCol = isDarkMode ? const Color(0xFFF38BA8) : const Color(0xFFD92B2B);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderCol),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Console header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: headerBg,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.terminal, size: 16, color: greenCol),
                      const SizedBox(width: 6),
                      Text(
                        'Console',
                        style: TextStyle(
                          color: textCol,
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
                            color: isDarkMode ? const Color(0xFF313244) : const Color(0xFFFFFFFF),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: isDarkMode ? const Color(0xFF45475A) : const Color(0xFFD2D2D6)),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: _selectedRole,
                              dropdownColor: isDarkMode ? const Color(0xFF1E1E2E) : const Color(0xFFFFFFFF),
                              icon: Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Icon(LucideIcons.chevronDown, size: 10, color: textCol),
                              ),
                              isDense: true,
                              style: TextStyle(
                                color: textCol,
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
                                    style: TextStyle(color: textCol),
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
                        style: TextStyle(color: subtextCol, fontSize: 10),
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
                          color: _autoScroll
                              ? (isDarkMode ? const Color(0xFF313244) : const Color(0xFFECECEF))
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: isDarkMode ? const Color(0xFF313244) : const Color(0xFFD2D2D6)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _autoScroll ? LucideIcons.lock : LucideIcons.unlock,
                              size: 12,
                              color: _autoScroll ? greenCol : subtextCol,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Auto-scroll',
                              style: TextStyle(
                                color: _autoScroll ? greenCol : subtextCol,
                                fontSize: 11,
                              ),
                            )
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: Icon(LucideIcons.trash2, size: 14, color: redCol),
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
                  final timestampCol = isDarkMode ? const Color(0xFF9399B2) : const Color(0xFF555555);
                  final roleCol = isDarkMode ? const Color(0xFFB4BEFE) : const Color(0xFF1F6FEB);

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2.0),
                    child: RichText(
                      text: TextSpan(
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: textCol,
                        ),
                        children: [
                          TextSpan(
                            text: '[${log.timestamp}] ',
                            style: TextStyle(color: timestampCol),
                          ),
                          if (_selectedRole == 'all' && log.role.isNotEmpty && log.role != 'system')
                            TextSpan(
                              text: '${log.role.toUpperCase()} ',
                              style: TextStyle(
                                  color: roleCol,
                                  fontWeight: FontWeight.bold),
                            ),
                          TextSpan(
                            text: '${log.level.padRight(5)} ',
                            style: TextStyle(color: _getLevelColor(log.level, isDarkMode), fontWeight: FontWeight.bold),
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

  Color _getLevelColor(String level, bool isDarkMode) {
    switch (level.toUpperCase()) {
      case 'ERROR':
        return isDarkMode ? const Color(0xFFF38BA8) : const Color(0xFFD92B2B); // Red
      case 'WARNING':
      case 'WARN':
        return isDarkMode ? const Color(0xFFFAB387) : const Color(0xFFE28413); // Orange
      case 'SYSTEM':
        return isDarkMode ? const Color(0xFFF9E2AF) : const Color(0xFF8B5CF6); // Yellow/Purple
      case 'DEBUG':
        return isDarkMode ? const Color(0xFF94E2D5) : const Color(0xFF0D9488); // Teal
      case 'INFO':
      default:
        return isDarkMode ? const Color(0xFFA6E3A1) : const Color(0xFF2EA85C); // Green
    }
  }
}
