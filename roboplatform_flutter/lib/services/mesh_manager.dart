// lib/services/mesh_manager.dart

import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class MeshManager {
  final Dio _dio;

  MeshManager({String baseUrl = 'http://10.26.83.57:8000'})
      : _dio = Dio(BaseOptions(baseUrl: baseUrl));

  /// Download a mesh from the backend static models folder and cache it in the app's document directory.
  /// If the mesh is already cached, returns the local file path directly.
  Future<String> getLocalModelPath({
    required String category,
    required String modelName,
    required String filename,
  }) async {
    final cleanModelName = modelName.replaceAll(RegExp(r'[^a-zA-Z0-9-_]'), '').toLowerCase();
    
    final Directory appDocDir = await getApplicationDocumentsDirectory();
    final String targetDirPath = p.join(appDocDir.path, 'models', category, cleanModelName);
    
    // Ensure nested folders exist
    final Directory targetDir = Directory(targetDirPath);
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final String localFilePath = p.join(targetDirPath, filename);
    final File localFile = File(localFilePath);

    // If the file already exists locally, skip downloading
    if (await localFile.exists()) {
      return localFilePath;
    }

    // Otherwise, stream it down from the FastAPI server
    final String remoteUrl = '/static/models/$category/$cleanModelName/$filename';
    try {
      await _dio.download(remoteUrl, localFilePath);
      return localFilePath;
    } catch (e) {
      throw Exception('Failed to download 3D model asset from $remoteUrl: $e');
    }
  }
}
