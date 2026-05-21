// lib/services/telemetry_service.dart

import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/telemetry.dart';

class TelemetryService {
  final String _wsUrl;
  WebSocketChannel? _channel;

  TelemetryService({String wsUrl = 'ws://localhost:8000/ws/telemetry'})
      : _wsUrl = wsUrl;

  Stream<RobotTelemetry> get telemetryStream {
    _channel = WebSocketChannel.connect(Uri.parse(_wsUrl));
    return _channel!.stream.map((event) {
      final Map<String, dynamic> data = jsonDecode(event as String);
      return RobotTelemetry.fromJson(data);
    });
  }

  void close() {
    _channel?.sink.close();
  }
}
