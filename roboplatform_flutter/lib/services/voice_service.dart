// lib/services/voice_service.dart

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'providers.dart';

enum VoiceStatus { idle, recording, awaitingResult, error }

class VoiceResult {
  final String? transcript;
  final String? matchedCommand;
  final Map<String, dynamic>? result;
  final String? error;

  const VoiceResult({this.transcript, this.matchedCommand, this.result, this.error});

  factory VoiceResult.fromJson(Map<String, dynamic> json) {
    return VoiceResult(
      transcript: json['transcript'] as String?,
      matchedCommand: json['matched_command'] as String?,
      result: json['result'] as Map<String, dynamic>?,
      error: json['error'] as String?,
    );
  }
}

class VoiceState {
  final VoiceStatus status;
  final VoiceResult? lastResult;
  final String? errorMessage;

  const VoiceState({this.status = VoiceStatus.idle, this.lastResult, this.errorMessage});

  VoiceState copyWith({VoiceStatus? status, VoiceResult? lastResult, String? errorMessage}) {
    return VoiceState(
      status: status ?? this.status,
      lastResult: lastResult ?? this.lastResult,
      errorMessage: errorMessage,
    );
  }
}

/// Triggers voice-command capture on the backend's `/ws/voice` endpoint and
/// reports back the transcript, matched runtime command, and execution
/// result. Audio capture and TTS playback happen entirely on the backend
/// PC's own microphone/speaker hardware (mounted near the robot) -- this
/// notifier only ever sends 'START'/'STOP' control signals, never audio.
///
/// One websocket connection per voice command (request/response) -- unlike
/// the persistent `/ws/logs`/`/ws/status` connections, there's nothing to
/// reconnect between commands.
class VoiceNotifier extends StateNotifier<VoiceState> {
  VoiceNotifier(this._baseUrl) : super(const VoiceState());

  final String _baseUrl;
  WebSocketChannel? _channel;

  Future<void> startListening() async {
    if (state.status == VoiceStatus.recording) return;

    final wsUrl =
        _baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/voice';

    try {
      _channel = WebSocketChannel.connect(Uri.parse(wsUrl));
      _channel!.sink.add('START');
      state = state.copyWith(status: VoiceStatus.recording);
    } catch (e) {
      state = VoiceState(status: VoiceStatus.error, errorMessage: 'Failed to start: $e');
      await _cleanup();
    }
  }

  Future<void> stopListening() async {
    if (state.status != VoiceStatus.recording) return;

    final channel = _channel;
    if (channel == null) {
      state = const VoiceState(status: VoiceStatus.idle);
      await _cleanup();
      return;
    }

    state = state.copyWith(status: VoiceStatus.awaitingResult);
    channel.sink.add('STOP');

    try {
      final response = await channel.stream.first.timeout(const Duration(seconds: 15));
      final Map<String, dynamic> data =
          response is String ? jsonDecode(response) as Map<String, dynamic> : Map<String, dynamic>.from(response as Map);
      final result = VoiceResult.fromJson(data);
      state = VoiceState(
        status: result.error != null ? VoiceStatus.error : VoiceStatus.idle,
        lastResult: result,
        errorMessage: result.error,
      );
    } catch (e) {
      state = VoiceState(status: VoiceStatus.error, errorMessage: 'No response from server: $e');
    } finally {
      await _cleanup();
    }
  }

  Future<void> _cleanup() async {
    await _channel?.sink.close();
    _channel = null;
  }

  @override
  void dispose() {
    _channel?.sink.close();
    super.dispose();
  }
}

final voiceProvider = StateNotifierProvider<VoiceNotifier, VoiceState>((ref) {
  final baseUrl = ref.watch(controllerUrlProvider);
  return VoiceNotifier(baseUrl);
});
