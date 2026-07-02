// lib/services/api_client.dart

import 'package:dio/dio.dart';
import '../models/project.dart';

class ApiClient {
  final Dio _dio;

  ApiClient({String baseUrl = 'http://10.26.83.57:8000'})
      : _dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 30),
        ));

  Future<List<ProjectSummary>> getProjects() async {
    try {
      final response = await _dio.get('/projects');
      return (response.data as List)
          .map((item) => ProjectSummary.fromJson(item))
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch projects: $e');
    }
  }

  Future<ProjectSummary> getProject(String id) async {
    try {
      final response = await _dio.get('/projects/$id');
      return ProjectSummary.fromJson(response.data);
    } catch (e) {
      throw Exception('Failed to fetch project details: $e');
    }
  }

  Future<Manifest> getManifest(String id) async {
    try {
      final response = await _dio.get('/projects/$id/manifest');
      return Manifest.fromJson(response.data);
    } catch (e) {
      throw Exception('Failed to fetch manifest: $e');
    }
  }

  Future<void> startProject(String id, String mode, {bool confirmedRealMode = false}) async {
    try {
      await _dio.post('/runtime/start', data: {
        'project_id': id,
        'mode': mode,
        'confirmed_real_mode': confirmedRealMode,
      });
    } catch (e) {
      throw Exception('Failed to start project: $e');
    }
  }

  Future<void> stopProject(String id) async {
    try {
      await _dio.post('/runtime/stop', data: {
        'project_id': id,
      });
    } catch (e) {
      throw Exception('Failed to stop project: $e');
    }
  }

  Future<void> haltProject(String id) async {
    try {
      await _dio.post('/runtime/command', data: {
        'command': 'emergency_halt',
        'project_id': id,
      });
    } catch (e) {
      throw Exception('Failed to halt project: $e');
    }
  }

  Future<void> executeWorkflow(String projectId, String label) async {
    try {
      final encodedLabel = Uri.encodeComponent(label);
      await _dio.post('/workflow/$encodedLabel/execute');
    } catch (e) {
      throw Exception('Failed to execute workflow action "$label": $e');
    }
  }
}
