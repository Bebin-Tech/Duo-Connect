import 'dart:typed_data';
import 'package:uuid/uuid.dart';
import '../core/crypto/encryption_service.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'dart:io';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

class UploadProgressInfo {
  final double progress;
  final int bytesTransferred;
  final int totalBytes;
  final bool isCompleted;
  final String? downloadUrl;
  final String? error;

  UploadProgressInfo({
    required this.progress,
    required this.bytesTransferred,
    required this.totalBytes,
    this.isCompleted = false,
    this.downloadUrl,
    this.error,
  });
}

class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  static const int maxFileSizeBytes = 100 * 1024 * 1024; // 100 MB Limit

  /// Validates file size before upload
  bool isFileSizeValid(int bytes) {
    return bytes <= maxFileSizeBytes;
  }

  /// Uploads any file with progress stream
  Stream<UploadProgressInfo> uploadFile({
    required File file,
    required String folder,
    required String fileName,
  }) async* {
    final fileLength = await file.length();
    if (!isFileSizeValid(fileLength)) {
      yield UploadProgressInfo(
        progress: 0.0,
        bytesTransferred: 0,
        totalBytes: fileLength,
        error: 'File size exceeds maximum permitted limit (100 MB).',
      );
      return;
    }

    final timestamp = const Uuid().v4();
    final sanitizedName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final storagePath =
        '${AppConfig.privateRoomId}/$folder/${timestamp}_$sanitizedName';
    final ref = _storage.ref().child(storagePath);

    final encrypted = await EncryptionService().encryptBytes(
      await file.readAsBytes(),
    );
    final uploadTask = ref.putData(
      Uint8List.fromList(encrypted),
      SettableMetadata(
        contentType: 'application/octet-stream',
        customMetadata: {'room': AppConfig.privateRoomId, 'encrypted': 'v2'},
      ),
    );

    await for (final snapshot in uploadTask.snapshotEvents) {
      final progress = snapshot.totalBytes > 0
          ? snapshot.bytesTransferred / snapshot.totalBytes
          : 0.0;

      if (snapshot.state == TaskState.success) {
        final downloadUrl = 'dcenc:${ref.fullPath}';
        yield UploadProgressInfo(
          progress: 1.0,
          bytesTransferred: snapshot.bytesTransferred,
          totalBytes: snapshot.totalBytes,
          isCompleted: true,
          downloadUrl: downloadUrl,
        );
      } else if (snapshot.state == TaskState.error) {
        yield UploadProgressInfo(
          progress: progress,
          bytesTransferred: snapshot.bytesTransferred,
          totalBytes: snapshot.totalBytes,
          error: 'Upload failed. Please check network connection.',
        );
      } else {
        yield UploadProgressInfo(
          progress: progress,
          bytesTransferred: snapshot.bytesTransferred,
          totalBytes: snapshot.totalBytes,
        );
      }
    }
  }

  /// Uses a URL-specific cache key so files with the same name cannot collide.
  static String cacheFileName(String fileUrl, String fileName) {
    var safeName = fileName
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    if (safeName.length > 120) {
      safeName = safeName.substring(safeName.length - 120);
    }
    final key = base64Url.encode(utf8.encode(fileUrl));
    // SHA-256 keeps filenames bounded even for long signed URLs.
    return '${sha256.convert(utf8.encode(key))}_${safeName.isEmpty ? 'file' : safeName}';
  }

  Future<File> _cachedFile(String fileUrl, String fileName) async {
    final appDir = await getApplicationDocumentsDirectory();
    final folder = Directory('${appDir.path}/DuoConnect_Files');
    await folder.create(recursive: true);
    return File('${folder.path}/${cacheFileName(fileUrl, fileName)}');
  }

  Future<File?> getCachedFile({
    required String fileUrl,
    required String fileName,
  }) async {
    final file = await _cachedFile(fileUrl, fileName);
    return await file.exists() ? file : null;
  }

  /// Only completed successful downloads become cache entries.
  Future<File?> downloadFile({
    required String fileUrl,
    required String fileName,
    Function(double progress)? onProgress,
  }) async {
    final client = http.Client();
    File? partial;
    IOSink? sink;
    try {
      final localFile = await _cachedFile(fileUrl, fileName);
      if (await localFile.exists()) return localFile;
      partial = File(
        '${localFile.path}.${DateTime.now().microsecondsSinceEpoch}.part',
      );
      if (fileUrl.startsWith('dcenc:')) {
        final storagePath = fileUrl.substring(6);
        if (!storagePath.startsWith('${AppConfig.privateRoomId}/')) {
          throw const FormatException('Invalid private file path');
        }
        final task = _storage.ref(storagePath).writeToFile(partial);
        final sub = task.snapshotEvents.listen((snapshot) {
          if (snapshot.totalBytes > 0) {
            onProgress?.call(snapshot.bytesTransferred / snapshot.totalBytes);
          }
        });
        try {
          await task;
        } finally {
          await sub.cancel();
        }
        final clear = await EncryptionService().decryptBytes(
          await partial.readAsBytes(),
        );
        if (clear.length > maxFileSizeBytes) {
          throw const FormatException('File too large');
        }
        await partial.writeAsBytes(clear, flush: true);
        final result = await partial.rename(localFile.path);
        onProgress?.call(1);
        return result;
      }
      final response = await client.send(
        http.Request('GET', Uri.parse(fileUrl)),
      );
      if (response.statusCode != 200 ||
          (response.contentLength ?? 0) > maxFileSizeBytes) {
        return null;
      }
      sink = partial.openWrite();
      var bytesReceived = 0;
      await for (final chunk in response.stream) {
        bytesReceived += chunk.length;
        if (bytesReceived > maxFileSizeBytes) {
          throw const FormatException('File too large');
        }
        sink.add(chunk);
        if ((response.contentLength ?? 0) > 0) {
          onProgress?.call(bytesReceived / response.contentLength!);
        }
      }
      if (response.contentLength != null &&
          bytesReceived != response.contentLength) {
        throw const FormatException('Incomplete download');
      }
      await sink.flush();
      await sink.close();
      sink = null;
      final result = await partial.rename(localFile.path);
      onProgress?.call(1);
      return result;
    } catch (_) {
      return null;
    } finally {
      await sink?.close();
      client.close();
      if (partial != null && await partial.exists()) await partial.delete();
    }
  }

  static Future<int> clearDownloadCache() async {
    final appDir = await getApplicationDocumentsDirectory();
    final folder = Directory('${appDir.path}/DuoConnect_Files');
    if (!await folder.exists()) return 0;
    var count = 0;
    await for (final entity in folder.list()) {
      if (entity is File) {
        await entity.delete();
        count++;
      }
    }
    return count;
  }

  /// Opens downloaded file using compatible system apps via open_filex
  static Future<OpenResult> openFile(String filePath) async {
    return await OpenFilex.open(filePath);
  }
}
