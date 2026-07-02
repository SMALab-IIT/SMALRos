// lib/widgets/camera_feed_widget.dart

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_vlc_player/flutter_vlc_player.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../services/providers.dart';

class CameraFeedWidget extends ConsumerStatefulWidget {
  final String streamUrl; // Either rtsp://... or ws://...
  final bool useWebSocketProxy;

  const CameraFeedWidget({
    super.key,
    required this.streamUrl,
    this.useWebSocketProxy = false,
  });

  @override
  ConsumerState<CameraFeedWidget> createState() => _CameraFeedWidgetState();
}

class _CameraFeedWidgetState extends ConsumerState<CameraFeedWidget> {
  VlcPlayerController? _vlcViewController;
  WebSocketChannel? _wsChannel;
  StreamSubscription? _wsSubscription;
  Timer? _reconnectTimer;
  
  Uint8List? _frameBytes;
  String? _errorMessage;
  bool _isStreaming = true;
  late bool _webSocketMode;

  @override
  void initState() {
    super.initState();
    _webSocketMode = kIsWeb || widget.useWebSocketProxy;
    if (_webSocketMode) {
      _initWebSocket();
    } else {
      _initVlc();
    }
  }

  void _initVlc() {
    _vlcViewController = VlcPlayerController.network(
      widget.streamUrl,
      hwAcc: HwAcc.full,
      autoPlay: true,
      options: VlcPlayerOptions(
        advanced: VlcAdvancedOptions([
          '--rtsp-tcp', // Force TCP for stability over Wi-Fi
          '--network-caching=150', // Low latency cache (150ms)
        ]),
      ),
    );
  }

  void _initWebSocket() {
    _reconnectTimer?.cancel();
    _wsSubscription?.cancel();
    _wsChannel?.sink.close();

    if (!_isStreaming) return;

    try {
      _wsChannel = WebSocketChannel.connect(Uri.parse(widget.streamUrl));
      _wsSubscription = _wsChannel!.stream.listen(
        (data) {
          try {
            final Map<String, dynamic> msg = jsonDecode(data as String);
            final String base64Frame = msg['frame'] ?? '';
            if (base64Frame.isNotEmpty) {
              final decoded = base64Decode(base64Frame);
              setState(() {
                _frameBytes = decoded;
                _errorMessage = null;
              });
            }
          } catch (e) {
            // Silently ignore single corrupt frames to maintain smooth feed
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
        _initWebSocket();
      }
    });
  }

  void _cleanup() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _wsSubscription?.cancel();
    _wsSubscription = null;
    _wsChannel?.sink.close();
    _wsChannel = null;
    _vlcViewController?.dispose();
    _vlcViewController = null;
  }

  @override
  void didUpdateWidget(CameraFeedWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamUrl != widget.streamUrl || oldWidget.useWebSocketProxy != widget.useWebSocketProxy) {
      setState(() {
        _webSocketMode = kIsWeb || widget.useWebSocketProxy;
        _frameBytes = null;
        _errorMessage = null;
      });
      _cleanup();
      if (_isStreaming) {
        if (_webSocketMode) {
          _initWebSocket();
        } else {
          _initVlc();
        }
      }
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
    final cardBg = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
    final borderCol = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);
    final textCol = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextCol = isDarkMode ? Colors.grey : const Color(0xFF555555);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDarkMode ? 0.3 : 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            key: const ValueKey('camera_header'),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.camera, color: isDarkMode ? const Color(0xFFF38BA8) : const Color(0xFFD92B2B)),
                    const SizedBox(width: 8),
                    Text(
                      'Live Camera Feed',
                      style: TextStyle(
                        color: textCol,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      icon: Icon(
                        _isStreaming ? LucideIcons.pause : LucideIcons.play,
                        color: isDarkMode ? const Color(0xFFCDD6F4) : const Color(0xFF121212),
                        size: 18,
                      ),
                      onPressed: () {
                        setState(() {
                          _isStreaming = !_isStreaming;
                          if (_isStreaming) {
                            if (_webSocketMode) {
                              _initWebSocket();
                            } else {
                              _initVlc();
                            }
                          } else {
                            _cleanup();
                          }
                        });
                      },
                    ),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _isStreaming ? (isDarkMode ? const Color(0xFFA6E3A1) : const Color(0xFF2EA85C)) : Colors.grey,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                )
              ],
            ),
          ),
          // Viewport
          Expanded(
            child: Container(
              color: Colors.black,
              child: _isStreaming
                  ? (_webSocketMode ? _buildWebSocketFeed() : _buildVlcFeed())
                  : Center(
                      child: Text(
                        'Camera stream paused',
                        style: TextStyle(color: subtextCol),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVlcFeed() {
    if (_vlcViewController == null) return const SizedBox();
    final isDarkMode = ref.read(isDarkModeProvider);
    final indicatorCol = isDarkMode ? const Color(0xFFF38BA8) : const Color(0xFFD92B2B);
    return VlcPlayer(
      controller: _vlcViewController!,
      aspectRatio: 16 / 9,
      placeholder: Center(
        child: CircularProgressIndicator(color: indicatorCol),
      ),
    );
  }

  Widget _buildWebSocketFeed() {
    final isDarkMode = ref.read(isDarkModeProvider);
    final indicatorCol = isDarkMode ? const Color(0xFFF38BA8) : const Color(0xFFD92B2B);
    if (_errorMessage != null && _frameBytes == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(LucideIcons.wifiOff, color: indicatorCol, size: 40),
              const SizedBox(height: 12),
              const Text(
                'Camera Connection Lost',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              Text(
                'Attempting auto-reconnect...\n${_errorMessage!}',
                style: const TextStyle(color: Colors.grey, fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_frameBytes == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: indicatorCol),
            const SizedBox(height: 12),
            const Text(
              'Connecting to live feed...',
              style: TextStyle(color: Colors.grey, fontSize: 13),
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
