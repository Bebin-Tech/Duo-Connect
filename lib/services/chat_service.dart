import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:crypto/crypto.dart' as hashes;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../core/crypto/key_manager.dart';
import '../core/storage/outbox_store.dart';
import '../core/storage/outbox_recipient_migration.dart';
import 'durable_outbox.dart';
import 'storage_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_config.dart';
import '../core/crypto/encryption_service.dart';
import '../models/message_model.dart';

class ChatService {
  static final ChatService _instance = ChatService._();
  factory ChatService() => _instance;
  ChatService._() {
    _crypto.changes.listen((_) {
      _changes.add(null);
      unawaited(retryPending());
    });
  }
  final StreamController<void> _changes = StreamController<void>.broadcast();
  DurableOutbox? _outbox;
  Future<void>? _starting;
  String? _owner;
  bool _uploading = false;
  double _progress = 0;

  Stream<void> get changes => _changes.stream;
  bool get isUploading => _uploading;
  double get uploadProgress => _progress;
  int get pendingCount =>
      _outbox?.entries.where((e) => e.payload['cancelled'] != true).length ?? 0;
  String? get queueStatus => pendingCount == 0
      ? null
      : (_outbox!.entries.any((e) => e.error?.contains('partner') == true)
            ? 'Saved on this phone. Waiting for partner setup.'
            : 'Saved on this phone. Waiting to synchronize.');

  List<MessageModel> get pendingMessages =>
      (_outbox?.entries ?? <OutboxEntry>[])
          .where((e) => e.payload['cancelled'] != true)
          .map((e) {
            final p = e.payload;
            return MessageModel(
              id: e.id,
              senderId: e.ownerId,
              senderEmail: p['senderEmail'] as String,
              receiverId: p['receiverId'] as String? ?? '',
              receiverEmail: p['receiverEmail'] as String,
              content: p['content'] as String,
              timestamp: e.createdAt,
              status: MessageStatus.sending,
              type: MessageType.values.byName(p['type'] as String),
              fileUrl: p['fileUrl'] as String?,
              fileName: p['fileName'] as String?,
              fileSize: p['fileSize'] as int?,
              fileMimeType: p['fileMimeType'] as String?,
              audioDurationSeconds: p['audioDurationSeconds'] as int?,
              replyToMessageId: p['replyToMessageId'] as String?,
              replyToContent: p['replyToContent'] as String?,
              replyToSender: p['replyToSender'] as String?,
            );
          })
          .toList();

  Future<void> startSession(String uid) {
    if (_owner == uid && _starting != null) return _starting!;
    _outbox?.dispose();
    _outbox = null;
    _owner = uid;
    _starting = _openOutbox(uid);
    return _starting!;
  }

  Future<void> _openOutbox(String uid) async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(
      '${support.path}/outbox/${hashes.sha256.convert(utf8.encode(uid))}',
    );
    final keyName = 'dc_outbox_key_$uid';
    var encoded = await KeyManager.readSecret(keyName);
    if (encoded == null) {
      if (await directory.exists() &&
          await directory.list().any((f) => f.path.endsWith('.enc'))) {
        throw StateError(
          'Local message key is unavailable. Existing messages were preserved.',
        );
      }
      encoded = base64Encode(
        await (await AesGcm.with256bits().newSecretKey()).extractBytes(),
      );
      await KeyManager.writeSecret(keyName, encoded);
    }
    if (_owner != uid) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user?.uid != uid) return;
    final store = OutboxStore(
      directory: directory,
      key: SecretKey(base64Decode(encoded)),
    );
    for (final entry in await store.readAll()) {
      if (_owner != uid || FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }
      final migrated = migrateLegacyRecipient(
        entry,
        ownerId: uid,
        ownerEmail: user!.email ?? '',
      );
      if (!identical(entry, migrated)) await store.put(migrated);
    }
    if (_owner != uid) return;
    _outbox = DurableOutbox(
      ownerId: uid,
      store: store,
      publish: _publishQueued,
      onChanged: () => _changes.add(null),
    );
    await _outbox!.start();
  }

  Future<Map<String, int>> checkLocalStorage() async {
    final box = _outbox;
    if (box == null) {
      throw StateError('Open the conversation before checking saved messages.');
    }
    final records = await box.store.readAll();
    var attachments = 0;
    for (final entry in records) {
      final path = entry.payload['localFile'] as String?;
      if (path != null && entry.payload['fileUrl'] == null) {
        if (!await File(path).exists()) {
          throw StateError('A queued attachment is missing.');
        }
        attachments++;
      }
    }
    return {'messages': records.length, 'attachments': attachments};
  }

  Future<void> retryPending() async => _outbox?.flush();
  void stopSession() {
    _outbox?.dispose();
    _outbox = null;
    _owner = null;
    _starting = null;
    _changes.add(null);
  }

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final EncryptionService _crypto = EncryptionService();

  CollectionReference get _messagesRef => _firestore
      .collection('rooms')
      .doc(AppConfig.privateRoomId)
      .collection(AppConfig.messagesCollection);

  DocumentReference get _roomRef =>
      _firestore.collection('rooms').doc(AppConfig.privateRoomId);

  /// Streams real-time messages with automatic client-side decryption
  Stream<List<MessageModel>> getMessagesStream({int limit = 100}) {
    return _messagesRef
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .asyncMap((snapshot) async {
          final List<MessageModel> messages = [];

          for (var doc in snapshot.docs) {
            final rawMsg = MessageModel.fromFirestore(doc);

            if (rawMsg.isDeleted) {
              messages.add(
                rawMsg.copyWith(content: 'This message was deleted'),
              );
              continue;
            }

            // Decrypt message content on the fly
            final decryptedContent = await _crypto.decryptText(rawMsg.content);

            // Decrypt reply quote if present
            String? decryptedReply;
            if (rawMsg.replyToContent != null &&
                rawMsg.replyToContent!.isNotEmpty) {
              decryptedReply = await _crypto.decryptText(
                rawMsg.replyToContent!,
              );
            }

            messages.add(
              rawMsg.copyWith(
                content: decryptedContent,
                replyToContent: decryptedReply,
              ),
            );
          }

          return messages;
        });
  }

  /// Persist first, then try the network. This returns after durable local save.
  Future<void> sendMessage({
    required String senderId,
    required String senderEmail,
    required String receiverId,
    required String receiverEmail,
    required String content,
    MessageType type = MessageType.text,
    String? fileUrl,
    String? fileName,
    int? fileSize,
    String? fileMimeType,
    int? audioDurationSeconds,
    String? replyToMessageId,
    String? replyToContent,
    String? replyToSender,
    File? localFile,
  }) async {
    await startSession(senderId);
    if (_owner != senderId ||
        FirebaseAuth.instance.currentUser?.uid != senderId) {
      throw StateError('Session changed before saving.');
    }
    final id = const Uuid().v4();
    String? savedFile;
    if (localFile != null) {
      final size = await localFile.length();
      if (size > StorageService.maxFileSizeBytes) {
        throw StateError('File exceeds 100 MB.');
      }
      final support = await getApplicationSupportDirectory();
      final folder = Directory('${support.path}/outbox_files/$senderId');
      await folder.create(recursive: true);
      final target = File('${folder.path}/$id.attachment');
      final sink = target.openWrite();
      try {
        await for (final bytes in localFile.openRead()) {
          sink.add(bytes);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      savedFile = target.path;
    }
    await _outbox!.enqueue(
      OutboxEntry(
        id: id,
        ownerId: senderId,
        createdAt: DateTime.now(),
        payload: {
          'senderEmail': senderEmail.trim().toLowerCase(),
          'receiverId': receiverId,
          'receiverEmail': receiverEmail.trim().toLowerCase(),
          'content': content,
          'type': type.name,
          'fileUrl': fileUrl,
          'fileName': fileName,
          'fileSize': fileSize,
          'fileMimeType': fileMimeType,
          'audioDurationSeconds': audioDurationSeconds,
          'replyToMessageId': replyToMessageId,
          'replyToContent': replyToContent,
          'replyToSender': replyToSender,
          'localFile': savedFile,
        },
      ),
    );
  }

  Future<void> _publishQueued(OutboxEntry entry) async {
    if (FirebaseAuth.instance.currentUser?.uid != entry.ownerId ||
        _owner != entry.ownerId) {
      throw StateError('Sign in to synchronize your saved messages.');
    }
    final data = Map<String, dynamic>.from(entry.payload);
    final messageRef = _messagesRef.doc(entry.id);
    if (data['cancelled'] == true) {
      final existing = await messageRef
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      if (existing.exists) {
        await messageRef.update({
          'content': '',
          'isDeleted': true,
          'deletedAt': FieldValue.serverTimestamp(),
        });
      }
      return;
    }
    final receiverEmail = data['receiverEmail'] as String;
    if (receiverEmail.endsWith('@duoconnect.private')) {
      throw StateError('Waiting for partner setup.');
    }
    final recipient = await _firestore
        .collection(AppConfig.allowedUsersCollection)
        .doc(receiverEmail)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 8));
    final recipientId = recipient.data()?['uid'] as String?;
    if (recipientId == null || recipient.data()?['isAuthorized'] != true) {
      throw StateError('Waiting for partner setup.');
    }
    if (!_crypto.isInitialized) {
      throw StateError('Waiting for partner secure setup.');
    }
    if (data['localFile'] != null && data['fileUrl'] == null) {
      _uploading = true;
      _progress = 0;
      _changes.add(null);
      try {
        await for (final progress in StorageService().uploadFile(
          file: File(data['localFile'] as String),
          folder: data['type'] as String,
          fileName: data['fileName'] as String? ?? 'attachment',
        )) {
          _progress = progress.progress;
          _changes.add(null);
          if (progress.error != null) throw StateError(progress.error!);
          if (progress.downloadUrl != null) {
            data['fileUrl'] = progress.downloadUrl;
          }
        }
        if (data['fileUrl'] == null) {
          throw StateError(
            'Upload incomplete. File remains saved on this phone.',
          );
        }
        await _outbox!.updatePayload(entry.id, data, fromPublisher: true);
      } finally {
        _uploading = false;
        _changes.add(null);
      }
    }
    final encrypted = await _crypto.encryptText(data['content'] as String);
    final reply = data['replyToContent'] as String?;
    final encryptedReply = reply == null
        ? null
        : await _crypto.encryptText(reply);
    await _firestore
        .runTransaction((transaction) async {
          final existing = await transaction.get(messageRef);
          if (existing.exists) {
            return; // Stable ID prevents duplicate sends/unread increments.
          }
          if (_owner != entry.ownerId) {
            throw StateError('Session changed. Message retained.');
          }
          final current = _outbox!.entries
              .where((e) => e.id == entry.id)
              .firstOrNull;
          if (current?.payload['cancelled'] == true) return;
          final message = MessageModel(
            id: entry.id,
            senderId: entry.ownerId,
            senderEmail: data['senderEmail'] as String,
            receiverId: recipientId,
            receiverEmail: receiverEmail,
            content: encrypted,
            timestamp: entry.createdAt,
            type: MessageType.values.byName(data['type'] as String),
            status: MessageStatus.sent,
            fileUrl: data['fileUrl'] as String?,
            fileName: data['fileName'] as String?,
            fileSize: data['fileSize'] as int?,
            fileMimeType: data['fileMimeType'] as String?,
            audioDurationSeconds: data['audioDurationSeconds'] as int?,
            replyToMessageId: data['replyToMessageId'] as String?,
            replyToContent: encryptedReply,
            replyToSender: data['replyToSender'] as String?,
          );
          transaction.set(messageRef, {
            ...message.toMap(),
            'serverTimestamp': FieldValue.serverTimestamp(),
          });
          transaction.set(_roomRef, {
            'lastMessage': encrypted,
            'lastMessageTimestamp': FieldValue.serverTimestamp(),
            'lastSenderEmail': data['senderEmail'],
            'unreadCounts': {
              receiverEmail.replaceAll('.', '_'): FieldValue.increment(1),
            },
          }, SetOptions(merge: true));
        })
        .timeout(const Duration(seconds: 12));
    final savedFile = data['localFile'] as String?;
    if (savedFile != null) {
      final file = File(savedFile);
      if (await file.exists()) await file.delete();
    }
  }

  /// Marks unread messages as read when the conversation is opened
  Future<void> markMessagesAsRead({
    required String currentUserId,
    required String currentUserEmail,
  }) async {
    try {
      // Clear room unread count for current user
      final cleanKey = currentUserEmail.replaceAll('.', '_');
      await _roomRef.set({
        'unreadCounts': {cleanKey: 0},
      }, SetOptions(merge: true));

      // Batch update message status for unread incoming messages
      final query = await _messagesRef
          .where(
            'receiverEmail',
            isEqualTo: currentUserEmail.trim().toLowerCase(),
          )
          .where('status', isNotEqualTo: MessageStatus.read.name)
          .limit(50)
          .get();

      if (query.docs.isEmpty) return;

      final batch = _firestore.batch();
      for (var doc in query.docs) {
        batch.update(doc.reference, {'status': MessageStatus.read.name});
      }
      await batch.commit();
    } catch (_) {}
  }

  /// Updates message delivery status to 'delivered'
  Future<void> markMessagesAsDelivered({required String currentUserId}) async {
    try {
      final query = await _messagesRef
          .where('receiverId', isEqualTo: currentUserId)
          .where('status', isEqualTo: MessageStatus.sent.name)
          .limit(50)
          .get();

      if (query.docs.isEmpty) return;

      final batch = _firestore.batch();
      for (var doc in query.docs) {
        batch.update(doc.reference, {'status': MessageStatus.delivered.name});
      }
      await batch.commit();
    } catch (_) {}
  }

  /// Edits an existing message (only author can edit)
  Future<void> editMessage({
    required String messageId,
    required String newContent,
  }) async {
    final pending = _outbox?.entries
        .where((e) => e.id == messageId)
        .firstOrNull;
    if (pending != null) {
      await _outbox!.updatePayload(messageId, {
        ...pending.payload,
        'content': newContent,
      });
      unawaited(retryPending());
      return;
    }
    final encryptedContent = await _crypto.encryptText(newContent);
    await _messagesRef.doc(messageId).update({
      'content': encryptedContent,
      'isEdited': true,
      'editedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Deletes a message (soft delete so partner sees "This message was deleted")
  Future<void> deleteMessage({required String messageId}) async {
    final pending = _outbox?.entries
        .where((e) => e.id == messageId)
        .firstOrNull;
    if (pending != null) {
      await _outbox!.updatePayload(messageId, {
        ...pending.payload,
        'cancelled': true,
      });
      unawaited(retryPending());
      return;
    }
    await _messagesRef.doc(messageId).update({
      'content': '',
      'isDeleted': true,
      'deletedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Streams unread count for the current user
  Stream<int> getUnreadCountStream(String currentUserEmail) {
    final cleanKey = currentUserEmail.replaceAll('.', '_');
    return _roomRef.snapshots().map((doc) {
      if (!doc.exists) return 0;
      final data = doc.data() as Map<String, dynamic>? ?? {};
      final unreadMap = data['unreadCounts'] as Map<String, dynamic>? ?? {};
      return (unreadMap[cleanKey] as num?)?.toInt() ?? 0;
    });
  }
}
