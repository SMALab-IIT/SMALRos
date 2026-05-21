// lib/widgets/camera_feed_widget.dart

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_vlc_player/flutter_vlc_player.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class CameraFeedWidget extends StatefulWidget {
  final String streamUrl; // Either rtsp://... or ws://...
  final bool useWebSocketProxy;

  const CameraFeedWidget({
    super.key,
    required this.streamUrl,
    this.useWebSocketProxy = false,
  });

  @override
  State<CameraFeedWidget> createState() => _CameraFeedWidgetState();
}

class _CameraFeedWidgetState extends State<CameraFeedWidget> {
  VlcPlayerController? _vlcViewController;
  WebSocketChannel? _wsChannel;
  Stream<dynamic>? _wsStream;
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
    _wsChannel = WebSocketChannel.connect(Uri.parse(widget.streamUrl));
    _wsStream = _wsChannel!.stream.asBroadcastStream();
  }

  @override
  void dispose() {
    _vlcViewController?.dispose();
    _wsChannel?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E2E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF313244)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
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
                    Icon(LucideIcons.camera, color: const Color(0xFFF38BA8)),
                    const SizedBox(width: 8),
                    const Text(
                      'Live Camera Feed',
                      style: TextStyle(
                        color: Colors.white,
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
                        color: const Color(0xFFCDD6F4),
                        size: 18,
                      ),
                      onPressed: () {
                        setState(() {
                          _isStreaming = !_isStreaming;
                          if (_isStreaming) {
                            if (_webSocketMode) {
                              _initWebSocket();
                            } else {
                              _vlcViewController?.play();
                            }
                          } else {
                            if (_webSocketMode) {
                              _wsChannel?.sink.close();
                            } else {
                              _vlcViewController?.pause();
                            }
                          }
                        });
                      },
                    ),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _isStreaming ? const Color(0xFFA6E3A1) : Colors.grey,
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
                  : const Center(
                      child: Text(
                        'Camera stream paused',
                        style: TextStyle(color: Colors.grey),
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
    return VlcPlayer(
      controller: _vlcViewController!,
      aspectRatio: 16 / 9,
      placeholder: const Center(
        child: CircularProgressIndicator(color: Color(0xFFF38BA8)),
      ),
    );
  }

  Widget _buildWebSocketFeed() {
    if (_wsStream == null) return const SizedBox();
    return StreamBuilder(
      stream: _wsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Stream error: ${snapshot.error}',
              style: const TextStyle(color: Color(0xFFF38BA8)),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: Color(0xFFF38BA8)),
          );
        }

        try {
          final Map<String, dynamic> msg = jsonDecode(snapshot.data as String);
          final String base64Frame = msg['frame'] ?? '';
          if (base64Frame.isEmpty) {
            return const Center(
              child: Text('Frame empty', style: TextStyle(color: Colors.grey)),
            );
          }
          final imageBytes = base64Decode(base64Frame);
          return Image.memory(
            imageBytes,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          );
        } catch (e) {
          return Center(
            child: Text(
              'Error decoding frame: $e',
              style: const TextStyle(color: Color(0xFFF38BA8), fontSize: 12),
            ),
          );
        }
      },
    );
  }
}
