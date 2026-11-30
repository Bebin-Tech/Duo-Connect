import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';

class OutboxEntry {
  final String id;
  final String ownerId;
  final DateTime createdAt;
  final Map<String, dynamic> payload;
  final int attempts;
  final String? error;

  const OutboxEntry({
    required this.id,
    required this.ownerId,
    required this.createdAt,
    required this.payload,
    this.attempts = 0,
    this.error,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerId': ownerId,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'payload': payload,
    'attempts': attempts,
    'error': error,
  };

  factory OutboxEntry.fromJson(Map<String, dynamic> value) => OutboxEntry(
    id: value['id'] as String,
    ownerId: value['ownerId'] as String,
    createdAt: DateTime.parse(value['createdAt'] as String),
    payload: Map<String, dynamic>.from(value['payload'] as Map),
    attempts: value['attempts'] as int? ?? 0,
    error: value['error'] as String?,
  );

  OutboxEntry copyWith({
    Map<String, dynamic>? payload,
    int? attempts,
    String? error,
  }) => OutboxEntry(
    id: id,
    ownerId: ownerId,
    createdAt: createdAt,
    payload: payload ?? this.payload,
    attempts: attempts ?? this.attempts,
    error: error,
  );
}

/// Each entry is authenticated ciphertext, flushed before an atomic rename.
/// Temporary/incomplete writes never replace a committed queue entry.
class OutboxStore {
  final Directory directory;
  final SecretKey key;
  final AesGcm _cipher = AesGcm.with256bits();
  Future<void> _tail = Future.value();

  OutboxStore({required this.directory, required this.key});

  Future<T> _serial<T>(Future<T> Function() operation) {
    final next = _tail.then((_) => operation());
    _tail = next.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return next;
  }

  File _file(String id) {
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(id)) {
      throw const FormatException('Invalid outbox identifier');
    }
    return File('${directory.path}/$id.enc');
  }

  Future<void> put(OutboxEntry entry) => _serial(() async {
    await directory.create(recursive: true);
    final target = _file(entry.id);
    final box = await _cipher.encrypt(
      utf8.encode(jsonEncode(entry.toJson())),
      secretKey: key,
    );
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsBytes([
      1,
      ...box.nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ], flush: true);
    await temporary.rename(target.path);
  });

  Future<List<OutboxEntry>> readAll() => _serial(() async {
    if (!await directory.exists()) return [];
    final entries = <OutboxEntry>[];
    await for (final file in directory.list()) {
      if (file is! File || !file.path.endsWith('.enc')) continue;
      final data = await file.readAsBytes();
      if (data.length < 29 || data.first != 1) {
        throw const FormatException(
          'Unreadable outbox entry; original file preserved',
        );
      }
      final clear = await _cipher.decrypt(
        SecretBox(
          data.sublist(13, data.length - 16),
          nonce: data.sublist(1, 13),
          mac: Mac(data.sublist(data.length - 16)),
        ),
        secretKey: key,
      );
      final entry = OutboxEntry.fromJson(
        jsonDecode(utf8.decode(clear)) as Map<String, dynamic>,
      );
      _file(entry.id); // Validate identifiers before allowing any later delete.
      entries.add(entry);
    }
    entries.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return entries;
  });

  Future<void> remove(String id) => _serial(() async {
    final file = _file(id);
    if (await file.exists()) await file.delete();
  });
}
