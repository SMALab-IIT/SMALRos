// lib/widgets/roboglove/chat_panel.dart
//
// Live chat + RULA panel for the Julie/ErgoBot voice assistant. Purely a
// viewer + sender against the backend's /ws/chat relay — does not launch or
// manage the ErgoBot ROS 2 stack (that stays run_ergobot.sh's job in the
// Julie-inspectionfinal repo).

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../services/api_client.dart';
import '../../services/providers.dart';

class ChatMessage {
  final int id;
  final String role; // 'user' | 'julie'
  final String text;
  final String ts;

  ChatMessage({required this.id, required this.role, required this.text, required this.ts});

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as int,
        role: json['role'] as String? ?? 'julie',
        text: json['text'] as String? ?? '',
        ts: json['ts'] as String? ?? '',
      );
}

class ChatPanel extends ConsumerStatefulWidget {
  final String baseUrl;
  final ApiClient apiClient;
  final String projectId;
  final VoidCallback? onDeactivate;

  const ChatPanel({
    super.key,
    required this.baseUrl,
    required this.apiClient,
    required this.projectId,
    this.onDeactivate,
  });

  @override
  ConsumerState<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends ConsumerState<ChatPanel> {
  final List<ChatMessage> _messages = [];
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _textController = TextEditingController();

  WebSocketChannel? _wsChannel;
  StreamSubscription? _subscription;
  bool _connected = false;

  bool _speaking = false;
  int _personCount = 0;
  Map<String, dynamic>? _rula;

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _speechAvailable = false;
  bool _listening = false;

  bool _cameraOn = false;
  bool _cameraBusy = false;
  String? _cameraError;
  bool _deactivating = false;

  bool _waitingForReply = false;
  Timer? _waitingTimeout;

  @override
  void initState() {
    super.initState();
    _initWebSocket();
    _speech.initialize().then((available) {
      if (mounted) setState(() => _speechAvailable = available);
    });
  }

  String get _wsUrl => widget.baseUrl
      .replaceAll('http://', 'ws://')
      .replaceAll('https://', 'wss://') +
      '/ws/chat';

  void _initWebSocket() {
    _subscription?.cancel();
    _wsChannel?.sink.close();
    try {
      _wsChannel = WebSocketChannel.connect(Uri.parse(_wsUrl));
      _subscription = _wsChannel!.stream.listen(
        (event) {
          if (!mounted) return;
          try {
            final raw = event as String;
            // Guard against obviously truncated/corrupt frames
            if (!raw.startsWith('{') || !raw.endsWith('}')) return;
            final data = jsonDecode(raw) as Map<String, dynamic>;
            final newMessages = (data['messages'] as List<dynamic>? ?? [])
                .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
                .toList();
            setState(() {
              _connected = true;
              _messages.addAll(newMessages);
              if (_messages.length > 200) {
                _messages.removeRange(0, _messages.length - 200);
              }
              _speaking = data['speaking'] as bool? ?? false;
              _personCount = data['person_count'] as int? ?? 0;
              _rula = data['rula'] as Map<String, dynamic>?;
            });
            if (newMessages.any((m) => m.role == 'user')) {
              _startWaitingForReply();
            }
            if (newMessages.any((m) => m.role == 'julie')) {
              _stopWaitingForReply();
            }
            if (newMessages.isNotEmpty) _scrollToBottom();
          } catch (e) {
            // Malformed/corrupt frame — mark connected (link is alive) but skip
            debugPrint('[ChatPanel] Frame parse error: $e');
            if (mounted) setState(() => _connected = true);
          }
        },
        onError: (error) {
          debugPrint('[ChatPanel] WebSocket error: $error');
          if (!mounted) return;
          setState(() => _connected = false);
          _scheduleReconnect();
        },
        onDone: () {
          if (!mounted) return;
          setState(() => _connected = false);
          _scheduleReconnect();
        },
      );
    } catch (e) {
      debugPrint('[ChatPanel] WebSocket connect error: $e');
      setState(() => _connected = false);
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) _initWebSocket();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  void _send() {
    final text = _textController.text.trim();
    if (text.isEmpty || _wsChannel == null) return;
    _wsChannel!.sink.add(jsonEncode({'type': 'send', 'text': text}));
    _textController.clear();
    _startWaitingForReply();
  }

  void _startWaitingForReply() {
    setState(() => _waitingForReply = true);
    _scrollToBottom();
    _waitingTimeout?.cancel();
    _waitingTimeout = Timer(const Duration(seconds: 25), () {
      if (mounted) setState(() => _waitingForReply = false);
    });
  }

  void _stopWaitingForReply() {
    _waitingTimeout?.cancel();
    if (_waitingForReply) setState(() => _waitingForReply = false);
  }

  void _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    if (!_speechAvailable) return;
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (result) {
        setState(() => _textController.text = result.recognizedWords);
        if (result.finalResult) {
          setState(() => _listening = false);
          _send();
        }
      },
    );
  }

  Future<void> _toggleCamera() async {
    setState(() {
      _cameraBusy = true;
      _cameraError = null;
    });
    try {
      if (_cameraOn) {
        await widget.apiClient.executeWorkflow(widget.projectId, 'Stop Camera');
      } else {
        await widget.apiClient.executeWorkflow(widget.projectId, 'Launch Camera');
        await widget.apiClient.executeWorkflow(widget.projectId, 'Launch Safety Zone');
      }
      if (mounted) setState(() => _cameraOn = !_cameraOn);
    } catch (e) {
      if (mounted) setState(() => _cameraError = e.toString());
    } finally {
      if (mounted) setState(() => _cameraBusy = false);
    }
  }

  Color _riskColor(String? risk, bool isDark) {
    switch (risk) {
      case 'Acceptable':
        return isDark ? const Color(0xFFA6E3A1) : const Color(0xFF2EA85C);
      case 'Investigate_Further':
        return isDark ? const Color(0xFFF9E2AF) : const Color(0xFFCA8A04);
      case 'Investigate_Soon':
        return isDark ? const Color(0xFFFAB387) : const Color(0xFFE28413);
      case 'Implement_Now':
        return isDark ? const Color(0xFFF38BA8) : const Color(0xFFD92B2B);
      default:
        return isDark ? Colors.grey : const Color(0xFF555555);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _textController.dispose();
    _subscription?.cancel();
    _wsChannel?.sink.close();
    _speech.stop();
    _waitingTimeout?.cancel();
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
    final userBubbleBg = isDarkMode ? const Color(0xFF313244) : const Color(0xFFECECEF);
    final julieBubbleBg = isDarkMode ? const Color(0xFF1E3A2F) : const Color(0xFFE8F5E9);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderCol),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: headerBg,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.messageCircle, size: 16, color: greenCol),
                    const SizedBox(width: 6),
                    Text('AI Chat',
                        style: TextStyle(color: textCol, fontWeight: FontWeight.bold, fontSize: 12)),
                    const SizedBox(width: 8),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _connected ? greenCol : redCol,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Icon(LucideIcons.users, size: 13, color: subtextCol),
                    const SizedBox(width: 3),
                    Text('$_personCount', style: TextStyle(color: subtextCol, fontSize: 11)),
                    const SizedBox(width: 8),
                    // Clear chat button
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: Icon(LucideIcons.eraser, size: 14, color: subtextCol),
                        tooltip: 'Clear chat',
                        onPressed: _messages.isEmpty ? null : () {
                          setState(() => _messages.clear());
                        },
                      ),
                    ),
                    // Deactivate Julie button
                    if (widget.onDeactivate != null)
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          icon: _deactivating
                              ? SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(color: redCol, strokeWidth: 2),
                                )
                              : Icon(LucideIcons.powerOff, size: 14, color: redCol),
                          tooltip: 'Deactivate Julie',
                          onPressed: _deactivating ? null : () async {
                            setState(() => _deactivating = true);
                            try {
                              widget.onDeactivate!();
                            } finally {
                              if (mounted) setState(() => _deactivating = false);
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // RULA card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderCol))),
            child: _rula == null
                ? Text('RULA unavailable', style: TextStyle(color: subtextCol, fontSize: 11))
                : Row(
                    children: [
                      Text('RULA', style: TextStyle(color: subtextCol, fontSize: 11, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      _rulaScore('Max', _rula!['max'], textCol, subtextCol),
                      const SizedBox(width: 10),
                      _rulaScore('L', _rula!['left'], textCol, subtextCol),
                      const SizedBox(width: 10),
                      _rulaScore('R', _rula!['right'], textCol, subtextCol),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: _riskColor(_rula!['risk_level'] as String?, isDarkMode).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          (_rula!['risk_level'] as String? ?? '').replaceAll('_', ' '),
                          style: TextStyle(
                            color: _riskColor(_rula!['risk_level'] as String?, isDarkMode),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),

          // Camera launch row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderCol))),
            child: Row(
              children: [
                Icon(LucideIcons.camera, size: 14, color: subtextCol),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _cameraError ??
                        (_cameraOn ? 'Camera + safety zone running' : 'Want to launch the camera?'),
                    style: TextStyle(
                      color: _cameraError != null ? redCol : subtextCol,
                      fontSize: 11,
                    ),
                  ),
                ),
                SizedBox(
                  height: 28,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _cameraOn ? redCol : greenCol,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    onPressed: _cameraBusy ? null : _toggleCamera,
                    child: _cameraBusy
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : Text(
                            _cameraOn ? 'Stop Camera' : 'Launch Camera',
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
              ],
            ),
          ),

          // Chat log
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: ListView.builder(
                controller: _scrollController,
                itemCount: _messages.length + (_waitingForReply ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _messages.length) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: julieBubbleBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: _TypingDots(color: greenCol),
                      ),
                    );
                  }
                  final msg = _messages[index];
                  final isUser = msg.role == 'user';
                  final isLastJulie = !isUser && index == _messages.length - 1;
                  return Align(
                    alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
                      decoration: BoxDecoration(
                        color: isUser ? userBubbleBg : julieBubbleBg,
                        borderRadius: BorderRadius.circular(10),
                        border: (isLastJulie && _speaking) ? Border.all(color: greenCol, width: 1.5) : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isUser ? 'YOU' : 'JULIE',
                            style: TextStyle(color: subtextCol, fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(msg.text, style: TextStyle(color: textCol, fontSize: 13)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // Input row
          Container(
            padding: const EdgeInsets.all(8.0),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: borderCol))),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(
                    _listening ? LucideIcons.micOff : LucideIcons.mic,
                    size: 18,
                    color: _listening ? redCol : (_speechAvailable ? greenCol : subtextCol),
                  ),
                  tooltip: _speechAvailable ? 'Hold to talk' : 'Voice input unavailable',
                  onPressed: _speechAvailable ? _toggleMic : null,
                ),
                Expanded(
                  child: TextField(
                    controller: _textController,
                    style: TextStyle(color: textCol, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Type a command for Julie…',
                      hintStyle: TextStyle(color: subtextCol, fontSize: 13),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: borderCol),
                      ),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  icon: Icon(LucideIcons.send, size: 18, color: greenCol),
                  onPressed: _send,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rulaScore(String label, dynamic value, Color textCol, Color subtextCol) {
    return Row(
      children: [
        Text('$label ', style: TextStyle(color: subtextCol, fontSize: 10)),
        Text('${value ?? '–'}', style: TextStyle(color: textCol, fontSize: 12, fontWeight: FontWeight.bold)),
      ],
    );
  }
}

// "Julie is thinking…" — three dots pulsing in sequence, shown while waiting
// for a reply after a message goes out (typed, spoken, or hotword-triggered).
class _TypingDots extends StatefulWidget {
  final Color color;

  const _TypingDots({required this.color});

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 12,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(3, (i) {
              final t = (_controller.value - (i * 0.2)) % 1.0;
              final opacity = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(t * 2 * math.pi));
              return Opacity(
                opacity: opacity.clamp(0.3, 1.0),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
