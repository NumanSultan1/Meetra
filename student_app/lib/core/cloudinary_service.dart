import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

/// Uploads files to Cloudinary using an *unsigned* upload preset.
///
/// The cloud name and preset are not secrets (unsigned presets are designed to
/// be used from client apps), but you should restrict the preset in the
/// Cloudinary console (allowed formats, max file size, no overwrite).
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

  /// Builds a collision-free public id so two users uploading "notes.pdf"
  /// never overwrite (or get blocked by) each other's files.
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

  /// Local file type validation (allowing PDFs, images, and audio only, preventing executables)
  static void validateFileType(String fileName) {
    final lowerName = fileName.toLowerCase();

    // Check if it's an executable
    final executables = ['.exe', '.msi', '.apk', '.bin', '.sh', '.bat', '.cmd', '.com', '.vbs', '.js', '.ts', '.jar', '.elf'];
    for (final ext in executables) {
      if (lowerName.endsWith(ext)) {
        throw Exception('Security violation: Executable files are not allowed.');
      }
    }

    // Must be PDF, image, or audio only
    final allowedExtensions = [
      // PDF
      '.pdf',
      // Images
      '.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp', '.heic', '.heif',
      // Audio
      '.mp3', '.wav', '.m4a', '.aac', '.ogg', '.flac', '.wma', '.amr', '.webm'
    ];

    bool isAllowed = false;
    for (final ext in allowedExtensions) {
      if (lowerName.endsWith(ext)) {
        isAllowed = true;
        break;
      }
    }

    if (!isAllowed) {
      throw Exception('Allowed file types: PDFs, Images, and Audio files only.');
    }
  }

  /// Unified chunked uploader — works on Web + Mobile, handles files up to 700MB, provides progress.
  static Future<String> uploadFileChunked({
    required dynamic file, // Uint8List (Web) or File (Mobile)
    required String fileName,
    required String folder,
    void Function(double progress)? onProgress,
  }) async {
    validateFileType(fileName);

    final String uploadUrl = 'https://api.cloudinary.com/v1_1/$cloudName/raw/upload';
    final int chunkSize = 6 * 1024 * 1024; // 6MB chunk size
    final String uniqueId = '${DateTime.now().millisecondsSinceEpoch}_${fileName.hashCode}';
    final String publicId = _uniquePublicId(fileName);

    int totalBytes = 0;
    List<int> fileBytes = [];
    RandomAccessFile? raf;

    if (file is Uint8List) {
      fileBytes = file;
      totalBytes = fileBytes.length;
    } else if (!kIsWeb && file is File) {
      totalBytes = await file.length();
    } else {
      throw ArgumentError('Unsupported file type: ${file.runtimeType}');
    }
    if (totalBytes == 0) {
      throw Exception('The selected file is empty.');
    }

    int start = 0;
    String secureUrl = '';

    try {
      if (file is! Uint8List) {
        raf = await (file as File).open(mode: FileMode.read);
      }

      while (start < totalBytes) {
        final int end = (start + chunkSize < totalBytes) ? start + chunkSize : totalBytes;
        final int currentChunkSize = end - start;

        List<int> chunkData;
        if (raf == null) {
          chunkData = fileBytes.sublist(start, end);
        } else {
          await raf.setPosition(start);
          chunkData = await raf.read(currentChunkSize);
        }

        // Prepare request
        final request = http.MultipartRequest('POST', Uri.parse(uploadUrl))
          ..headers['X-Unique-Upload-Id'] = uniqueId
          ..headers['Content-Range'] = 'bytes $start-${end - 1}/$totalBytes'
          ..fields['upload_preset'] = uploadPreset
          ..fields['folder'] = folder
          ..fields['public_id'] = publicId;

        request.files.add(http.MultipartFile.fromBytes(
          'file',
          chunkData,
          filename: fileName.split(RegExp(r'[/\\]')).last,
        ));

        final response = await request.send();
        final body = await response.stream.bytesToString();
        Map<String, dynamic> data;
        try {
          data = jsonDecode(body) as Map<String, dynamic>;
        } catch (_) {
          data = <String, dynamic>{};
        }

        if (response.statusCode == 200 || response.statusCode == 201) {
          if (end == totalBytes) {
            secureUrl = (data['secure_url'] as String?) ?? '';
          }
        } else {
          throw Exception('Upload chunk failed: ${(data['error'] is Map ? data['error']['message'] : null) ?? response.reasonPhrase}');
        }

        start = end;
        if (onProgress != null) {
          onProgress(start / totalBytes);
        }
      }
    } finally {
      if (raf != null) {
        await raf.close();
      }
    }

    if (secureUrl.isEmpty) {
      throw Exception('Upload failed to return secure URL.');
    }
    return secureUrl;
  }

  // Upload profile picture — works on Web + Mobile
  static Future<String> uploadImage(dynamic imageFile, [String? fileName]) async {
    final name = fileName ?? (imageFile is File ? imageFile.path.split(RegExp(r'[/\\]')).last : 'profile_picture.jpg');
    return uploadFileChunked(
      file: imageFile,
      fileName: name,
      folder: 'profile_pictures',
    );
  }

  // Upload PDF/file for notes — works on Web + Mobile
  static Future<String> uploadFile(dynamic file, String fileName, {void Function(double progress)? onProgress}) async {
    return uploadFileChunked(
      file: file,
      fileName: fileName,
      folder: 'notes',
      onProgress: onProgress,
    );
  }
}
