// lib/screens/ai_chat_screen.dart
//
// Full-screen "AI Chat" tab — a direct dock entry point to the Julie/ErgoBot
// chat + RULA panel, so it doesn't have to be dug out of the Studio sidebar's
// panel catalog. Also owns starting the Julie project itself (via the
// julie_ergobot manifest, which just runs run_ergobot.sh under RoboPlatform's
// own process orchestration) so nothing needs to be launched from a terminal.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/runtime_status.dart';
import '../services/providers.dart';
import '../widgets/roboglove/chat_panel.dart';

const julieProjectId = 'julie_ergobot';

class AiChatScreen extends ConsumerStatefulWidget {
  const AiChatScreen({super.key});

  @override
  ConsumerState<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends ConsumerState<AiChatScreen> {
  bool _starting = false;
  String? _startError;

  Future<void> _startJulie() async {
    setState(() {
      _starting = true;
      _startError = null;
    });
    try {
      final apiClient = ref.read(apiClientProvider);
      await apiClient.startProject(julieProjectId, 'real', confirmedRealMode: true);
    } catch (e) {
      if (mounted) setState(() => _startError = e.toString());
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _stopJulie() async {
    try {
      final apiClient = ref.read(apiClientProvider);
      await apiClient.stopProject(julieProjectId);
    } catch (e) {
      // Swallow — the status stream will reflect the new state
    }
  }

  @override
  Widget build(BuildContext context) {
    final baseUrl = ref.watch(controllerUrlProvider);
    final apiClient = ref.watch(apiClientProvider);
    final isDarkMode = ref.watch(isDarkModeProvider);
    final bgColor = isDarkMode ? const Color(0xFF1E1E1F) : Colors.white;
    // Julie has her own backend session slot (see runtime_service.py), so
    // whatever else is running elsewhere in RoboPlatform has no bearing on
    // her state here — no more "another project is running" gate.
    final statusAsync = ref.watch(julieRuntimeStatusProvider);
    final status = statusAsync.value;

    final isJulieRunning = status?.state == RuntimeState.running;
    final isJulieStarting = status?.state == RuntimeState.starting;

    if (isJulieRunning) {
      return Container(
        color: bgColor,
        padding: const EdgeInsets.all(12.0),
        child: ChatPanel(
          baseUrl: baseUrl,
          apiClient: apiClient,
          projectId: julieProjectId,
          onDeactivate: _stopJulie,
        ),
      );
    }

    return Container(
      color: bgColor,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFD92B2B).withOpacity(0.1),
                  ),
                  child: const Icon(LucideIcons.messageCircle, color: Color(0xFFD92B2B), size: 32),
                ),
                const SizedBox(height: 24),
                Text(
                  'START JULIE AI?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDarkMode ? Colors.white : const Color(0xFF121212),
                    fontFamily: 'Outfit',
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Julie isn\'t running yet. Starting her brings up voice, vision and live RULA scoring (same as run_ergobot.sh) — she can run alongside any other project.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDarkMode ? Colors.grey[400] : const Color(0xFF555555),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                if (_startError != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _startError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFD92B2B), fontSize: 12),
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD92B2B),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: (_starting || isJulieStarting) ? null : _startJulie,
                    child: (_starting || isJulieStarting)
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                          )
                        : const Text(
                            'START JULIE',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.0),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
