// lib/widgets/roboglove/camera_panel.dart

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../services/providers.dart';

class CameraPanel extends ConsumerStatefulWidget {
  final String baseUrl;
  final String? initialTopic;

  const CameraPanel({
    super.key,
    required this.baseUrl,
    this.initialTopic,
  });

  @override
  ConsumerState<CameraPanel> createState() => _CameraPanelState();
}

class _CameraPanelState extends ConsumerState<CameraPanel> {
  WebSocketChannel? _wsChannel;
  StreamSubscription? _wsSubscription;
  Timer? _reconnectTimer;

  // Foxglove bridge connection for discovering topics
  WebSocketChannel? _foxgloveChannel;
  StreamSubscription? _foxgloveSubscription;
  Timer? _foxgloveReconnectTimer;

  bool _isStreaming = true;
  String? _errorMessage;
  Uint8List? _frameBytes;

  List<String> _cameraTopics = [];
  String? _selectedTopic;

  // Foxglove reconnect backoff
  int _foxgloveReconnectAttempts = 0;
  static const int _kFoxBaseBackoffSec = 5;
  static const int _kFoxMaxBackoffSec = 30;
  static const int _kFoxStartingBackoffSec = 15;
  static const int _kFoxStartingMaxBackoffSec = 60;

  @override
  void initState() {
    super.initState();
    _selectedTopic = widget.initialTopic;
    _connectFoxglove();
    _initStream();
  }

  void _connectFoxglove() {
    _foxgloveReconnectTimer?.cancel();
    _foxgloveSubscription?.cancel();
    _foxgloveChannel?.sink.close();

    final foxgloveUrl = widget.baseUrl
        .replaceAll('http://', 'ws://')
        .replaceAll('https://', 'wss://') +
        '/simulation/ws/foxglove';

    try {
      _foxgloveChannel = WebSocketChannel.connect(Uri.parse(foxgloveUrl));
      _foxgloveSubscription = _foxgloveChannel!.stream.listen(
        (data) {
          // Reset backoff on successful data
          _foxgloveReconnectAttempts = 0;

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
                final List<String> topics = [];

                for (var chan in channelsList) {
                  final String topic = chan['topic'] ?? '';
                  final String schemaName = chan['schemaName'] ?? '';
                  // Filter topics that are image types or have camera/image in their names
                  if (schemaName.contains('Image') ||
                      schemaName.contains('CompressedImage') ||
                      topic.contains('image') ||
                      topic.contains('camera') ||
                      topic.contains('zed')) {
                    topics.add(topic);
                  }
                }

                setState(() {
                  _cameraTopics = topics;
                  // If we don't have a topic selected yet, try to pick the first one
                  if (_selectedTopic == null && topics.isNotEmpty) {
                    // Prioritize color/image_raw or raw feeds
                    final defaultTopic = topics.firstWhere(
                      (t) => t.contains('color/image_raw') || t.contains('image_raw'),
                      orElse: () => topics.first,
                    );
                    _selectedTopic = defaultTopic;
                    _initStream(); // Restart stream with selected topic
                  }
                });
              }
            } catch (e) {
              // Ignore JSON decode errors
            }
          }
        },
        onError: (err) {
          _scheduleFoxgloveReconnect();
        },
        onDone: () {
          final closeCode = _foxgloveChannel?.closeCode;
          _scheduleFoxgloveReconnect(bridgeStarting: closeCode == 4503);
        },
        cancelOnError: true,
      );
    } catch (e) {
      _scheduleFoxgloveReconnect();
    }
  }

  void _scheduleFoxgloveReconnect({bool bridgeStarting = false}) {
    _foxgloveReconnectTimer?.cancel();
    if (!mounted) return;
    _foxgloveReconnectAttempts++;
    final int delaySec;
    if (bridgeStarting) {
      delaySec = (_kFoxStartingBackoffSec * _foxgloveReconnectAttempts)
          .clamp(_kFoxStartingBackoffSec, _kFoxStartingMaxBackoffSec);
    } else {
      delaySec = (_kFoxBaseBackoffSec * _foxgloveReconnectAttempts)
          .clamp(_kFoxBaseBackoffSec, _kFoxMaxBackoffSec);
    }
    _foxgloveReconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (mounted) _connectFoxglove();
    });
  }

  void _initStream() {
    _reconnectTimer?.cancel();
    _wsSubscription?.cancel();
    _wsChannel?.sink.close();

    if (!_isStreaming) return;

    final topicParam = _selectedTopic != null ? '?topic=${Uri.encodeComponent(_selectedTopic!)}' : '';
    final streamUrl = widget.baseUrl
        .replaceAll('http://', 'ws://')
        .replaceAll('https://', 'wss://') +
        '/camera/ws$topicParam';

    try {
      _wsChannel = WebSocketChannel.connect(Uri.parse(streamUrl));
      _wsSubscription = _wsChannel!.stream.listen(
        (data) {
          try {
            Map<String, dynamic>? msg;
            if (data is Map) {
              msg = Map<String, dynamic>.from(data);
            } else if (data is String) {
              msg = jsonDecode(data);
            }
            if (msg != null) {
              final String base64Frame = msg['frame'] ?? '';
              if (base64Frame.isNotEmpty) {
                final decoded = base64Decode(base64Frame);
                setState(() {
                  _frameBytes = decoded;
                  _errorMessage = null;
                });
              }
            }
          } catch (e) {
            // Silently ignore corrupt frames
          }
        },
        onError: (err) {
          setState(() {
            _errorMessage = err.toString();
          });
          _scheduleReconnect();
        },
        onDone: () {
          _scheduleReconnect();
        },
        cancelOnError: true,
      );
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    if (!_isStreaming || !mounted) return;
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _isStreaming) {
        _initStream();
      }
    });
  }

  void _cleanup() {
    _reconnectTimer?.cancel();
    _wsSubscription?.cancel();
    _wsChannel?.sink.close();
    _foxgloveReconnectTimer?.cancel();
    _foxgloveSubscription?.cancel();
    _foxgloveChannel?.sink.close();
  }

  @override
  void didUpdateWidget(CameraPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.baseUrl != widget.baseUrl) {
      setState(() {
        _frameBytes = null;
        _errorMessage = null;
      });
      _cleanup();
      _connectFoxglove();
      _initStream();
    }
  }

  @override
  void dispose() {
    _cleanup();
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

    // If we have no camera topics advertised, populate with standard common feeds
    final List<String> availableTopics = _cameraTopics.isNotEmpty
        ? _cameraTopics
        : [
            '/camera/image_raw',
            '/simulation/camera/image_raw',
            '/camera/color/image_raw',
            '/camera/image_raw/compressed',
            '/zed/zed_node/left/image_rect_color',
          ];

    final String activeTopic = _selectedTopic ?? (availableTopics.isNotEmpty ? availableTopics.first : '/camera/image_raw');

    return Column(
      children: [
        // Topic selection dropdown inside the panel
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
          decoration: BoxDecoration(
            color: headerBg,
            border: Border(bottom: BorderSide(color: borderCol)),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.camera, size: 14, color: Colors.grey),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: activeTopic,
                    dropdownColor: dropdownBg,
                    isExpanded: true,
                    style: TextStyle(color: textCol, fontSize: 12, fontWeight: FontWeight.bold),
                    hint: Text('Select active camera topic...', style: TextStyle(color: subtextColor, fontSize: 12)),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _selectedTopic = val;
                          _frameBytes = null;
                        });
                        _initStream();
                      }
                    },
                    items: availableTopics.map((topic) {
                      return DropdownMenuItem(
                        value: topic,
                        child: Text(topic, style: TextStyle(color: textCol, fontSize: 12)),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(
                  _isStreaming ? LucideIcons.pause : LucideIcons.play,
                  color: isDarkMode ? const Color(0xFFCDD6F4) : const Color(0xFF121212),
                  size: 16,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  setState(() {
                    _isStreaming = !_isStreaming;
                    if (_isStreaming) {
                      _initStream();
                    } else {
                      _reconnectTimer?.cancel();
                      _wsSubscription?.cancel();
                      _wsChannel?.sink.close();
                    }
                  });
                },
              ),
            ],
          ),
        ),
        // Live camera frame display
        Expanded(
          child: Container(
            color: Colors.black,
            width: double.infinity,
            height: double.infinity,
            child: !_isStreaming
                ? const Center(
                    child: Text(
                      'Camera stream paused',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                  )
                : _buildStreamDisplay(),
          ),
        ),
      ],
    );
  }

  Widget _buildStreamDisplay() {
    if (_errorMessage != null && _frameBytes == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(LucideIcons.wifiOff, color: Color(0xFFF38BA8), size: 36),
              const SizedBox(height: 12),
              const Text(
                'Camera Connection Lost',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              Text(
                'Attempting to reconnect to $_selectedTopic...\n${_errorMessage!}',
                style: const TextStyle(color: Colors.grey, fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_frameBytes == null) {
      final isDarkMode = ref.read(isDarkModeProvider);
      final indicatorCol = isDarkMode ? const Color(0xFFFAB387) : const Color(0xFFE28413);
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: indicatorCol),
            const SizedBox(height: 16),
            Text(
              'Subscribing to $_selectedTopic...',
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return Image.memory(
      _frameBytes!,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      width: double.infinity,
      height: double.infinity,
    );
  }
}
