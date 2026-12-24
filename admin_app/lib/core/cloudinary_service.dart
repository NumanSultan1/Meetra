import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Admin uploads to Cloudinary with the same unsigned preset as the student
/// app. The file picker gives us bytes on every platform, so this works from
/// bytes only (the old version cast to `File` off the web and crashed).
class CloudinaryService {
  static const String cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: 'dbysov7of',
  );
  static const String uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: 'studysync_upload',
  );

  static final Random _random = Random.secure();

  static String _uniquePublicId(String fileName) {
    final base = fileName.split(RegExp(r'[/\\]')).last;
    final dot = base.lastIndexOf('.');
    final stem = (dot > 0 ? base.substring(0, dot) : base)
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
    final ext = dot > 0 ? base.substring(dot) : '';
    final token = List.generate(6, (_) => _random.nextInt(36).toRadixString(36)).join();
    final safeStem = stem.isEmpty ? 'file' : (stem.length > 60 ? stem.substring(0, 60) : stem);
    return '${safeStem}_${DateTime.now().millisecondsSinceEpoch}_$token$ext';
  }

  static Future<String> _upload({
    required Uint8List bytes,
    required String fileName,
    required String resourceType,
    required String folder,
  }) async {
    if (bytes.isEmpty) throw Exception('The selected file is empty.');
    final url = Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/$resourceType/upload');
    final request = http.MultipartRequest('POST', url)
      ..fields['upload_preset'] = uploadPreset
      ..fields['folder'] = folder
      ..fields['public_id'] = _uniquePublicId(fileName)
      ..files.add(http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName.split(RegExp(r'[/\\]')).last,
      ));

    final response = await request.send().timeout(const Duration(minutes: 5));
    final body = await response.stream.bytesToString();
    Map<String, dynamic> data = const {};
    try {
      data = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {}

    if (response.statusCode == 200 || response.statusCode == 201) {
      final secureUrl = data['secure_url'] as String?;
      if (secureUrl != null && secureUrl.isNotEmpty) return secureUrl;
      throw Exception('Upload finished but no file link came back.');
    }
    final error = data['error'];
    throw Exception('Upload failed: ${error is Map ? error['message'] : response.reasonPhrase}');
  }

  static Future<String> uploadImage(Uint8List bytes, [String fileName = 'image.jpg']) =>
      _upload(bytes: bytes, fileName: fileName, resourceType: 'image', folder: 'profile_pictures');

  static Future<String> uploadEvidence(Uint8List bytes, String fileName) =>
      _upload(bytes: bytes, fileName: fileName, resourceType: 'image', folder: 'report_evidence');

  static Future<String> uploadFile(Uint8List bytes, String fileName) =>
      _upload(bytes: bytes, fileName: fileName, resourceType: 'raw', folder: 'notes');
}
