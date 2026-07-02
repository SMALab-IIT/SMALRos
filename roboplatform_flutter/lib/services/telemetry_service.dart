// lib/services/telemetry_service.dart

import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/telemetry.dart';

class TelemetryService {
  final String _wsUrl;
  WebSocketChannel? _channel;

  TelemetryService({String wsUrl = 'ws://10.26.83.57:8000/ws/telemetry'})
      : _wsUrl = wsUrl;

  Stream<RobotTelemetry> get telemetryStream {
    _channel = WebSocketChannel.connect(Uri.parse(_wsUrl));
    return _channel!.stream.map((event) {
      Map<String, dynamic> data;
      if (event is Map) {
        data = Map<String, dynamic>.from(event);
      } else if (event is String) {
        data = jsonDecode(event);
      } else {
        throw FormatException("Unsupported WebSocket event type: ${event.runtimeType}");
      }
      return RobotTelemetry.fromJson(data);
    });
  }

  void close() {
    _channel?.sink.close();
  }
}
