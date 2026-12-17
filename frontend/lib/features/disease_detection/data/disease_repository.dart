import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:krishi_smart/core/database/app_database.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/images/image_reference.dart';
import 'package:krishi_smart/core/network/api_client.dart';
import 'package:krishi_smart/core/security/permission_service.dart';
import 'package:krishi_smart/features/disease_detection/data/disease_guidance.dart';
import 'package:uuid/uuid.dart';

class DiseaseResult {
  const DiseaseResult({
    required this.id,
    required this.plantName,
    required this.diseaseLabel,
    required this.confidence,
    required this.description,
    required this.remedy,
    required this.cropId,
    required this.imagePath,
  });

  final String id;
  final String plantName;
  final String diseaseLabel;
  final double confidence;
  final String description;
  final String remedy;
  final String cropId;
  final String imagePath;
}

class DiseaseRepository {
  DiseaseRepository({
    required AppDatabase database,
    required PermissionService permissions,
    required ApiClient apiClient,
    ImagePicker? picker,
  }) : _database = database,
       _permissions = permissions,
       _apiClient = apiClient,
       _picker = picker ?? ImagePicker();

  final AppDatabase _database;
  final PermissionService _permissions;
  final ApiClient _apiClient;
  final ImagePicker _picker;

  Future<DiseaseResult> scanFromCamera() async {
    if (!kIsWeb) await _permissions.ensureCamera();
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (file == null) {
      throw const OperationCancelledException('Scan cancelled.');
    }
    return _analyze(image: file);
  }

  Future<DiseaseResult> scanFromGallery() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (file == null) {
      throw const OperationCancelledException('No image selected.');
    }
    return _analyze(image: file);
  }

  Future<DiseaseResult> _analyze({required XFile image}) async {
    final prediction = await _apiClient.uploadImage(
      '/api/v1/disease/scans/predict',
      image,
      authenticated: false,
    );
    final className = prediction['class_name'];
    if (className is! String) {
      throw const NetworkException('The server returned an invalid prediction.');
    }
    final confidence = prediction['confidence'];
    if (confidence is! num) {
      throw const NetworkException('The server returned an invalid confidence.');
    }
    final guidance = DiseaseGuidance.forClassName(className);
    final cropId = guidance.plantName
        .replaceAll(' (corn)', '')
        .toLowerCase()
        .replaceAll(' ', '_');
    final id = const Uuid().v4();
    final imagePath = await savePickedImage(
      image,
      directory: 'disease_scans',
      fileName: id,
    );

    final result = DiseaseResult(
      id: id,
      plantName: guidance.plantName,
      diseaseLabel: guidance.diseaseName,
      confidence: confidence.toDouble(),
      description: guidance.description,
      remedy: guidance.treatment,
      cropId: cropId,
      imagePath: imagePath,
    );

    await _database.insertDiseaseScan({
      'id': id,
      'crop_id': cropId,
      'disease_label': result.diseaseLabel,
      'confidence': result.confidence,
      'remedy': result.remedy,
      'image_path': result.imagePath,
      'scanned_at': DateTime.now().toIso8601String(),
      'synced': 0,
    });

    await _database.enqueueSync({
      'id': '${id}_sync',
      'entity_type': 'disease_scan',
      'entity_id': id,
      'action': 'create',
      'payload': jsonEncode({
        'plant': result.plantName,
        'disease': result.diseaseLabel,
        'confidence': result.confidence,
        'remedy': result.remedy,
      }),
      'created_at': DateTime.now().toIso8601String(),
      'attempts': 0,
    });

    try {
      await _apiClient.post(
        '/api/v1/disease/scans',
        body: {
          'id': id,
          'crop_id': cropId,
          'disease_label': result.diseaseLabel,
          'confidence': result.confidence,
          'remedy_summary': result.remedy,
          'scanned_at': DateTime.now().toIso8601String(),
        },
      );
      await _database.markSyncComplete('${id}_sync');
    } on NetworkException {
      // Keep the queued scan for a later sync when the API is reachable.
    } on AuthException {
      // Local inference and history remain available before sign-in.
    }

    return result;
  }

  Future<List<Map<String, Object?>>> history() => _database.getDiseaseScans();
}
