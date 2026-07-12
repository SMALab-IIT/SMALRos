// lib/widgets/voice_assistant_overlay.dart

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../services/voice_service.dart';

const List<Color> _kBlobPalette = [
  Color(0xFF4F7CFF), // blue
  Color(0xFF9B5DE5), // violet
  Color(0xFFF15BB5), // pink
  Color(0xFFFF8F5C), // warm orange
  Color(0xFF00C2A8), // teal
  Color(0xFF00B4D8), // cyan
];

const Color _kErrorColor = Color(0xFFE74C3C);
const double _kBlobBoxSize = 340.0;
const double _kButtonSize = 112.0;

/// Full-screen Gemini/OpenAI-style voice assistant overlay: a frosted-glass
/// backdrop with an animated rainbow blob cluster and a big glassmorphic
/// circular toggle in the center to start and stop listening.
class VoiceAssistantOverlay extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  const VoiceAssistantOverlay({super.key, required this.onClose});

  @override
  ConsumerState<VoiceAssistantOverlay> createState() => _VoiceAssistantOverlayState();
}

class _VoiceAssistantOverlayState extends ConsumerState<VoiceAssistantOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ambientController;
  Timer? _transientTimer;
  bool _showTransientResult = false;

  @override
  void initState() {
    super.initState();
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat();
  }

  @override
  void dispose() {
    _ambientController.dispose();
    _transientTimer?.cancel();
    super.dispose();
  }

  void _armTransientResult() {
    _showTransientResult = true;
    _transientTimer?.cancel();
    _transientTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _showTransientResult = false);
    });
  }

  void _handleToggle(VoiceStatus status) {
    final notifier = ref.read(voiceProvider.notifier);
    if (status == VoiceStatus.recording) {
      notifier.stopListening();
    } else if (status == VoiceStatus.idle || status == VoiceStatus.error) {
      notifier.startListening();
    }
  }

  void _handleClose(VoiceStatus status) {
    if (status == VoiceStatus.recording) {
      ref.read(voiceProvider.notifier).stopListening();
    }
    widget.onClose();
  }

  String _statusText(VoiceState voiceState) {
    switch (voiceState.status) {
      case VoiceStatus.recording:
        return 'Listening… tap to stop';
      case VoiceStatus.awaitingResult:
        return 'Thinking…';
      case VoiceStatus.error:
        return voiceState.errorMessage ?? 'Something went wrong';
      case VoiceStatus.idle:
        if (_showTransientResult && voiceState.lastResult != null) {
          final result = voiceState.lastResult!;
          if (result.matchedCommand != null) {
            return 'Heard "${result.transcript}" → ${result.matchedCommand}';
          }
          return result.transcript != null ? 'Heard "${result.transcript}"' : 'Tap to speak';
        }
        return 'Tap to speak';
    }
  }

  @override
  Widget build(BuildContext context) {
    final voiceState = ref.watch(voiceProvider);

    ref.listen<VoiceState>(voiceProvider, (previous, next) {
      final wasAwaiting = previous?.status == VoiceStatus.awaitingResult;
      final finishedWithResult = next.status != VoiceStatus.awaitingResult && next.lastResult != null;
      if (wasAwaiting && finishedWithResult) {
        _armTransientResult();
      }
      if (next.status == VoiceStatus.error) {
        _armTransientResult();
      }
    });

    final isRecording = voiceState.status == VoiceStatus.recording;
    final isBusy = voiceState.status == VoiceStatus.awaitingResult;
    final isError = voiceState.status == VoiceStatus.error;

    return Positioned.fill(
      child: Stack(
        children: [
          GestureDetector(
            onTap: () => _handleClose(voiceState.status),
            // Plain dim scrim, not BackdropFilter -- this app renders the 3D
            // robot viewport via a platform view (WebView/Hybrid Composition),
            // and BackdropFilter over a platform view corrupts the whole
            // frame to solid black on this device (confirmed on-device).
            child: Container(color: Colors.black.withOpacity(0.82)),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32.0),
                  child: Text(
                    _statusText(voiceState),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                      shadows: [
                        Shadow(color: Colors.black.withOpacity(0.4), blurRadius: 12),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 40),
                AnimatedBuilder(
                  animation: _ambientController,
                  builder: (context, _) {
                    final breathe = 1.0 + math.sin(_ambientController.value * 2 * math.pi) * 0.015;
                    return Transform.scale(
                      scale: breathe,
                      child: SizedBox(
                        width: _kBlobBoxSize,
                        height: _kBlobBoxSize,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: const Size(_kBlobBoxSize, _kBlobBoxSize),
                              painter: VoiceBlobPainter(
                                ambientT: _ambientController.value,
                                isRecording: isRecording,
                                isError: isError,
                              ),
                            ),
                            _VoiceToggleButton(
                              isRecording: isRecording,
                              isBusy: isBusy,
                              isError: isError,
                              onTap: isBusy ? null : () => _handleToggle(voiceState.status),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Positioned(
            top: 48,
            right: 24,
            child: IconButton(
              onPressed: () => _handleClose(voiceState.status),
              icon: const Icon(LucideIcons.x, color: Colors.white, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}

class _VoiceToggleButton extends StatelessWidget {
  final bool isRecording;
  final bool isBusy;
  final bool isError;
  final VoidCallback? onTap;

  const _VoiceToggleButton({
    required this.isRecording,
    required this.isBusy,
    required this.isError,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ringColors = isRecording
        ? const [_kErrorColor, Color(0xFFFF8A65), _kErrorColor]
        : [..._kBlobPalette, _kBlobPalette.first];

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: _kButtonSize,
        height: _kButtonSize,
        padding: const EdgeInsets.all(3.0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(colors: ringColors),
          boxShadow: [
            BoxShadow(
              color: (isRecording ? _kErrorColor : _kBlobPalette[1]).withOpacity(0.55),
              blurRadius: 28,
              spreadRadius: 2,
            ),
          ],
        ),
        child: ClipOval(
          // Plain translucent fill instead of BackdropFilter -- see the
          // scrim comment above for why blur-behind isn't safe here.
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isRecording
                  ? _kErrorColor.withOpacity(0.85)
                  : Colors.white.withOpacity(0.16),
            ),
            child: Center(
              child: isBusy
                  ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      isRecording ? LucideIcons.micOff : LucideIcons.mic,
                      color: Colors.white,
                      size: 36,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class VoiceBlobPainter extends CustomPainter {
  final double ambientT;
  final bool isRecording;
  final bool isError;

  const VoiceBlobPainter({
    required this.ambientT,
    required this.isRecording,
    required this.isError,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxRadius = size.shortestSide * 0.5;
    final paint = Paint()..blendMode = BlendMode.plus;

    final colors = isError
        ? const [_kErrorColor, Color(0xFFFF8A65), Color(0xFFC0392B)]
        : _kBlobPalette;
    final blobCount = colors.length;

    for (var i = 0; i < blobCount; i++) {
      final phase = i * (2 * math.pi / blobCount);
      final freqX = 1.0 + (i % 3) * 0.35;
      final freqY = 1.0 + ((i + 1) % 3) * 0.28;

      final angleX = ambientT * 2 * math.pi * freqX + phase;
      final angleY = ambientT * 2 * math.pi * freqY + phase * 1.3;
      final orbit = maxRadius * (0.16 + 0.05 * math.sin(i * 1.7));

      final dx = center.dx + math.cos(angleX) * orbit;
      final dy = center.dy + math.sin(angleY) * orbit;

      final breathing = 0.85 + 0.3 * math.sin(ambientT * 2 * math.pi * (1 + i * 0.18) + phase);
      final radius = maxRadius * 0.62 * breathing;
      const opacity = 0.5;

      final color = colors[i % colors.length];
      final rect = Rect.fromCircle(center: Offset(dx, dy), radius: radius);
      final gradient = RadialGradient(
        colors: [color.withOpacity(opacity), color.withOpacity(0.0)],
      );

      paint
        ..shader = gradient.createShader(rect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30.0);
      canvas.drawCircle(Offset(dx, dy), radius, paint);
      paint.shader = null;
      paint.maskFilter = null;
    }
  }

  @override
  bool shouldRepaint(covariant VoiceBlobPainter oldDelegate) =>
      oldDelegate.ambientT != ambientT ||
      oldDelegate.isRecording != isRecording ||
      oldDelegate.isError != isError;
}
