// lib/services/providers.dart

import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/project.dart';
import '../models/runtime_status.dart';
import '../widgets/terminal_logs_widget.dart';
import 'api_client.dart';

// 1. Controller Server Address
final controllerUrlProvider = StateProvider<String>((ref) => 'http://localhost:8000');

// 2. HTTP ApiClient provider
final apiClientProvider = Provider<ApiClient>((ref) {
  final baseUrl = ref.watch(controllerUrlProvider);
  return ApiClient(baseUrl: baseUrl);
});

// 3. Current active selected project summary
final activeProjectProvider = StateProvider<ProjectSummary?>((ref) => null);

// 4. Manifest provider (auto-updates when active project changes)
final activeManifestProvider = FutureProvider<Manifest?>((ref) async {
  final project = ref.watch(activeProjectProvider);
  if (project == null) return null;
  final apiClient = ref.read(apiClientProvider);
  return apiClient.getManifest(project.id);
});

// 5. Operating mode: True for Real hardware, False for Simulator
final isRealModeProvider = StateProvider<bool>((ref) => false);

// 6. Real-time Status Stream Provider (Subscribes to websocket '/ws/status')
final runtimeStatusProvider = StreamProvider<RuntimeStatus?>((ref) async* {
  final baseUrl = ref.watch(controllerUrlProvider);
  final wsUrl = baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/status';
  
  while (true) {
    WebSocketChannel? channel;
    try {
      channel = WebSocketChannel.connect(Uri.parse(wsUrl));
      
      final controller = StreamController<RuntimeStatus?>();
      ref.onDispose(() {
        channel?.sink.close();
        controller.close();
      });

      final subscription = channel.stream.listen(
        (event) {
          try {
            final Map<String, dynamic> data = jsonDecode(event as String);
            controller.add(RuntimeStatus.fromJson(data));
          } catch (e) {
            // Parser error
          }
        },
        onError: (err) {
          controller.addError(err);
          controller.close();
        },
        onDone: () {
          controller.close();
        },
        cancelOnError: true,
      );

      await for (final status in controller.stream) {
        yield status;
      }
    } catch (e) {
      // Offline fallback
      yield null;
    }
    
    // Wait 3 seconds before reconnecting
    await Future.delayed(const Duration(seconds: 3));
  }
});

// 7. Global Safety E-Halt monitor
final isEmergencyHaltedProvider = Provider<bool>((ref) {
  final statusAsync = ref.watch(runtimeStatusProvider);
  return statusAsync.when(
    data: (status) => status?.safetyState == SafetyState.emergencyHalted,
    loading: () => false,
    error: (_, __) => false,
  );
});

// 8. Persistent Logs Provider (Accumulates logs in background)
final persistentLogsProvider = StateNotifierProvider<LogsNotifier, List<LogMessage>>((ref) {
  final baseUrl = ref.watch(controllerUrlProvider);
  return LogsNotifier(baseUrl);
});

class LogsNotifier extends StateNotifier<List<LogMessage>> {
  WebSocketChannel? _channel;
  final String _baseUrl;
  bool _isConnected = false;
  Timer? _reconnectTimer;
  StreamSubscription? _subscription;

  LogsNotifier(this._baseUrl) : super([]) {
    _connect();
  }

  void _connect() {
    if (_isConnected) return;
    final wsUrl = _baseUrl.replaceAll('http://', 'ws://').replaceAll('https://', 'wss://') + '/ws/logs';
    try {
      _channel = WebSocketChannel.connect(Uri.parse(wsUrl));
      _subscription = _channel!.stream.listen(
        (event) {
          _isConnected = true;
          try {
            final data = jsonDecode(event as String);
            final log = LogMessage.fromJson(data);
            
            // Add to buffer, limiting total logs to 500 lines to prevent OOM
            final newLogs = List<LogMessage>.from(state);
            newLogs.add(log);
            if (newLogs.length > 500) {
              newLogs.removeAt(0);
            }
            state = newLogs;
          } catch (e) {
            // Ignore parse errors
          }
        },
        onError: (_) {
          _handleDisconnect();
        },
        onDone: () {
          _handleDisconnect();
        },
        cancelOnError: true,
      );
    } catch (e) {
      _handleDisconnect();
    }
  }

  void _handleDisconnect() {
    _isConnected = false;
    _subscription?.cancel();
    _channel?.sink.close();
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        _connect();
      }
    });
  }

  void clearLogs() {
    state = [];
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _subscription?.cancel();
    _channel?.sink.close();
    super.dispose();
  }
}
