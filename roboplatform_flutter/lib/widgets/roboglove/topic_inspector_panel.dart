// lib/widgets/roboglove/topic_inspector_panel.dart

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../services/providers.dart';

class TopicInspectorPanel extends ConsumerStatefulWidget {
  final String foxgloveWsUrl;

  const TopicInspectorPanel({
    super.key,
    required this.foxgloveWsUrl,
  });

  @override
  ConsumerState<TopicInspectorPanel> createState() => _TopicInspectorPanelState();
}

class _TopicInspectorPanelState extends ConsumerState<TopicInspectorPanel> {
  WebSocketChannel? _wsChannel;
  StreamSubscription? _wsSubscription;
  Timer? _reconnectTimer;

  bool _isConnected = false;
  String? _errorMessage;

  // Reconnect backoff state
  int _reconnectAttempts = 0;
  static const int _kBaseBackoffSec = 4;
  static const int _kMaxBackoffSec = 30;
  // 4503 is our custom "bridge starting" close code — back off longer
  static const int _kStartingBackoffSec = 15;
  static const int _kStartingMaxBackoffSec = 60;
  
  // Advertised channels/topics from Foxglove Bridge
  List<Map<String, dynamic>> _channels = [];
  String? _selectedTopic;
  int? _selectedChannelId;
  int _subscriptionId = 1;

  // Received messages details
  dynamic _latestPayload;
  int _messageCount = 0;
  double _msgRateHz = 0.0;
  DateTime? _lastMsgTime;
  Timer? _rateTimer;
  int _prevMessageCount = 0;

  @override
  void initState() {
    super.initState();
    _connect();
    _startRateCalculator();
  }

  void _connect() {
    _reconnectTimer?.cancel();
    _wsSubscription?.cancel();
    _wsChannel?.sink.close();

    try {
      // Connect to the Foxglove proxy WebSocket
      _wsChannel = WebSocketChannel.connect(Uri.parse(widget.foxgloveWsUrl));
      _wsSubscription = _wsChannel!.stream.listen(
        (data) {
          if (!_isConnected) {
            setState(() {
              _isConnected = true;
              _errorMessage = null;
              _reconnectAttempts = 0; // reset on successful connection
            });
          }

          if (data is String) {
            // Text frame (JSON)
            _handleTextMessage(data);
          } else {
            // Decapsulate standard web-socket binary packages (ByteBuffer, List<int>, TypedData, etc.)
            Uint8List? bytes;
            if (data is Uint8List) {
              bytes = data;
            } else if (data is List<int>) {
              bytes = Uint8List.fromList(data);
            } else if (data is ByteBuffer) {
              bytes = data.asUint8List();
            } else if (data is TypedData) {
              bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
            }

            if (bytes != null) {
              _handleBinaryMessage(bytes);
            }
          }
        },
        onError: (err) {
          setState(() {
            _isConnected = false;
            _errorMessage = err.toString();
          });
          _scheduleReconnect();
        },
        onDone: () {
          // Check the WebSocket close code to decide backoff duration
          final closeCode = _wsChannel?.closeCode;
          setState(() {
            _isConnected = false;
          });
          _scheduleReconnect(bridgeStarting: closeCode == 4503);
        },
        cancelOnError: true,
      );
    } catch (e) {
      setState(() {
        _isConnected = false;
        _errorMessage = e.toString();
      });
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect({bool bridgeStarting = false}) {
    _reconnectTimer?.cancel();
    if (!mounted) return;
    _reconnectAttempts++;
    final int delaySec;
    if (bridgeStarting) {
      // Exponential backoff starting at 15 s, capped at 60 s
      delaySec = (_kStartingBackoffSec * _reconnectAttempts)
          .clamp(_kStartingBackoffSec, _kStartingMaxBackoffSec);
    } else {
      // Normal exponential backoff starting at 4 s, capped at 30 s
      delaySec = (_kBaseBackoffSec * _reconnectAttempts)
          .clamp(_kBaseBackoffSec, _kMaxBackoffSec);
    }
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (mounted) {
        _connect();
      }
    });
  }

  void _startRateCalculator() {
    _rateTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final diff = _messageCount - _prevMessageCount;
      setState(() {
        _msgRateHz = diff.toDouble();
        _prevMessageCount = _messageCount;
      });
    });
  }

  void _handleTextMessage(String rawJson) {
    try {
      final Map<String, dynamic> msg = jsonDecode(rawJson);
      final String op = msg['op'] ?? '';

      if (op == 'advertise') {
        final List<dynamic> channelsList = msg['channels'] ?? [];
        setState(() {
          _channels = channelsList.map((c) => Map<String, dynamic>.from(c)).toList();
          
          // Try to auto-select /joint_states if available and none selected yet
          if (_selectedTopic == null && _channels.isNotEmpty) {
            final hasJointStates = _channels.any((c) => c['topic'] == '/joint_states');
            if (hasJointStates) {
              _selectTopic('/joint_states');
            } else {
              _selectTopic(_channels.first['topic']);
            }
          }
        });
      }
    } catch (e) {
      // JSON parse error
    }
  }

  void _handleBinaryMessage(Uint8List bytes) {
    if (bytes.length < 13) return;

    final byteData = ByteData.sublistView(bytes);
    final int opcode = byteData.getUint8(0);

    if (opcode == 1) {
      // 0x01 = Message Data
      final int subId = byteData.getUint32(1, Endian.little);
      if (subId != _subscriptionId) return;

      final payloadBytes = bytes.sublist(13);
      _messageCount++;
      _lastMsgTime = DateTime.now();

      try {
        // Try decoding as UTF-8 JSON
        final rawString = utf8.decode(payloadBytes);
        final decoded = jsonDecode(rawString);
        setState(() {
          _latestPayload = decoded;
        });
      } catch (e) {
        // If not JSON, render it as hexadecimal and raw telemetry string
        final hexString = payloadBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
        final printableString = String.fromCharCodes(payloadBytes.where((c) => c >= 32 && c <= 126));
        setState(() {
          _latestPayload = {
            'info': 'Binary topic stream parsed (non-JSON encoding)',
            'payloadSize': '${payloadBytes.length} bytes',
            'hexDump': hexString.length > 500 ? '${hexString.substring(0, 500)}...' : hexString,
            'printableAscii': printableString.length > 300 ? '${printableString.substring(0, 300)}...' : printableString,
          };
        });
      }
    }
  }

  void _selectTopic(String topicName) {
    // 1. Unsubscribe from old subscription
    if (_selectedChannelId != null) {
      _wsChannel?.sink.add(jsonEncode({
        'op': 'unsubscribe',
        'subscriptionIds': [_subscriptionId],
      }));
    }

    final channel = _channels.firstWhere((c) => c['topic'] == topicName, orElse: () => {});
    if (channel.isEmpty) return;

    setState(() {
      _selectedTopic = topicName;
      _selectedChannelId = channel['id'];
      _latestPayload = null;
      _messageCount = 0;
      _prevMessageCount = 0;
      _msgRateHz = 0.0;
    });

    // 2. Subscribe to new channel ID
    _wsChannel?.sink.add(jsonEncode({
      'op': 'subscribe',
      'subscriptions': [
        {
          'id': _subscriptionId,
          'channelId': channel['id'],
        }
      ],
    }));
  }

  @override
  void didUpdateWidget(covariant TopicInspectorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.foxgloveWsUrl != widget.foxgloveWsUrl) {
      _connect();
    }
  }

  @override
  void dispose() {
    _rateTimer?.cancel();
    _reconnectTimer?.cancel();
    _wsSubscription?.cancel();
    _wsChannel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = ref.watch(isDarkModeProvider);
    final headerBg = isDarkMode ? const Color(0xFF11111B) : const Color(0xFFECECEF);
    final borderCol = isDarkMode ? const Color(0xFF313244) : const Color(0xFFD2D2D6);
    final dropdownBg = isDarkMode ? const Color(0xFF181825) : const Color(0xFFFFFFFF);
    final textCol = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextColor = isDarkMode ? Colors.grey : const Color(0xFF555555);
    final indicatorCol = isDarkMode ? const Color(0xFFFAB387) : const Color(0xFFE28413);
    final blueCol = isDarkMode ? const Color(0xFF89B4FA) : const Color(0xFF1F6FEB);
    final activeGreen = isDarkMode ? const Color(0xFFA6E3A1) : const Color(0xFF2EA85C);

    if (!_isConnected) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: blueCol),
              const SizedBox(height: 16),
              Text(
                'Connecting to Foxglove Bridge...',
                style: TextStyle(color: textCol, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: Color(0xFFF38BA8), fontSize: 11, fontFamily: 'monospace'),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // Topic selection dropdown
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
          decoration: BoxDecoration(
            color: headerBg,
            border: Border(bottom: BorderSide(color: borderCol)),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.radio, size: 14, color: Colors.grey),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedTopic,
                    dropdownColor: dropdownBg,
                    isExpanded: true,
                    style: TextStyle(color: textCol, fontSize: 12, fontWeight: FontWeight.bold),
                    hint: Text('Select a ROS2 topic to inspect...', style: TextStyle(color: subtextColor, fontSize: 12)),
                    onChanged: (val) {
                      if (val != null) {
                        _selectTopic(val);
                      }
                    },
                    items: _channels.map((c) {
                      final String topic = c['topic'] ?? '';
                      final String type = c['schemaName'] ?? '';
                      return DropdownMenuItem(
                        value: topic,
                        child: Text('$topic ($type)', style: TextStyle(color: textCol, fontSize: 12)),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Live rate diagnostics
        if (_selectedTopic != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
            color: dropdownBg,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Received: $_messageCount msgs',
                  style: TextStyle(color: subtextColor, fontSize: 10),
                ),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: activeGreen,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Rate: ${_msgRateHz.toStringAsFixed(1)} Hz',
                      style: TextStyle(color: activeGreen, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ],
            ),
          ),
        // Message payload inspector
        Expanded(
          child: Container(
            color: isDarkMode ? const Color(0xFF11111B) : const Color(0xFFFFFFFF),
            width: double.infinity,
            child: _selectedTopic == null
                ? Center(
                    child: Text('Select an active topic above to begin streaming', style: TextStyle(color: subtextColor, fontSize: 12)),
                  )
                : (_latestPayload == null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: indicatorCol),
                            ),
                            const SizedBox(height: 12),
                            Text('Waiting for messages...', style: TextStyle(color: subtextColor, fontSize: 12)),
                          ],
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(12.0),
                        child: JsonTreeView(
                          value: _latestPayload,
                          isRoot: true,
                        ),
                      )),
          ),
        ),
      ],
    );
  }
}

class JsonTreeView extends ConsumerStatefulWidget {
  final dynamic value;
  final String? keyLabel;
  final bool isRoot;

  const JsonTreeView({
    super.key,
    required this.value,
    this.keyLabel,
    this.isRoot = false,
  });

  @override
  ConsumerState<JsonTreeView> createState() => _JsonTreeViewState();
}

class _JsonTreeViewState extends ConsumerState<JsonTreeView> {
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    // Auto expand root node or nodes that are not extremely large
    if (widget.isRoot) {
      _isExpanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dynamic val = widget.value;
    final isDarkMode = ref.watch(isDarkModeProvider);
    final blueCol = isDarkMode ? const Color(0xFF89B4FA) : const Color(0xFF1F6FEB);
    final textCol = isDarkMode ? Colors.white : const Color(0xFF121212);

    if (val is Map) {
      final keys = val.keys.toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isExpanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                  size: 14,
                  color: Colors.grey,
                ),
                const SizedBox(width: 4),
                if (widget.keyLabel != null) ...[
                  Text(
                    '${widget.keyLabel}: ',
                    style: TextStyle(color: blueCol, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ],
                Text(
                  '{${keys.length} fields}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
          if (_isExpanded)
            Padding(
              padding: const EdgeInsets.only(left: 16.0, top: 4.0, bottom: 4.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: keys.map((k) {
                  return JsonTreeView(
                    value: val[k],
                    keyLabel: k.toString(),
                  );
                }).toList(),
              ),
            ),
        ],
      );
    } else if (val is List) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isExpanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                  size: 14,
                  color: Colors.grey,
                ),
                const SizedBox(width: 4),
                if (widget.keyLabel != null) ...[
                  Text(
                    '${widget.keyLabel}: ',
                    style: TextStyle(color: blueCol, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ],
                Text(
                  '[${val.length} items]',
                  style: const TextStyle(color: Colors.grey, fontSize: 12, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
          if (_isExpanded)
            Padding(
              padding: const EdgeInsets.only(left: 16.0, top: 4.0, bottom: 4.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(val.length, (index) {
                  return JsonTreeView(
                    value: val[index],
                    keyLabel: index.toString(),
                  );
                }),
              ),
            ),
        ],
      );
    } else {
      // Primitive value leaf
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(width: 18),
            if (widget.keyLabel != null) ...[
              Text(
                '${widget.keyLabel}: ',
                style: TextStyle(color: textCol, fontSize: 12),
              ),
            ],
            Expanded(
              child: _buildPrimitiveValue(val, isDarkMode),
            ),
          ],
        ),
      );
    }
  }

  Widget _buildPrimitiveValue(dynamic val, bool isDarkMode) {
    Color valColor = isDarkMode ? const Color(0xFFA6E3A1) : const Color(0xFF2EA85C); // Default string green
    String textVal = val.toString();

    if (val is num) {
      valColor = isDarkMode ? const Color(0xFFFAB387) : const Color(0xFFE28413); // Numbers in orange
      
      // Premium snap-formatting for system telemetry & diagnostics
      final key = widget.keyLabel?.toLowerCase() ?? '';
      if (key.contains('memory') || key.contains('swap')) {
        double bytes = val.toDouble();
        if (bytes > 1024 * 1024 * 1024) {
          textVal = '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
        } else if (bytes > 1024 * 1024) {
          textVal = '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
        } else if (bytes > 1024) {
          textVal = '${(bytes / 1024).toStringAsFixed(2)} KB';
        } else {
          textVal = '${bytes.toStringAsFixed(0)} B';
        }
      } else if (key.contains('percent') || key.contains('cpu_usage')) {
        double pct = val.toDouble();
        // Telemetry percentages are usually 0-100 or 0-1.
        textVal = pct > 1.0 ? '${pct.toStringAsFixed(2)}%' : '${(pct * 100.0).toStringAsFixed(2)}%';
      } else if (val is double) {
        textVal = val.toStringAsFixed(4);
      }
    } else if (val is bool) {
      valColor = isDarkMode ? const Color(0xFFCBA6F7) : const Color(0xFF7C3AED); // Booleans in purple
    } else if (val == null) {
      valColor = Colors.grey;
      textVal = 'null';
    } else {
      textVal = '"$val"';
    }

    return Text(
      textVal,
      style: TextStyle(
        color: valColor,
        fontFamily: 'monospace',
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
