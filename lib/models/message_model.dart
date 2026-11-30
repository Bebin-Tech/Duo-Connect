import 'package:cloud_firestore/cloud_firestore.dart';

enum MessageType { text, image, video, audio, document }

enum MessageStatus { sending, sent, delivered, read }

class MessageModel {
  final String id;
  final String senderId;
  final String senderEmail;
  final String receiverId;
  final String receiverEmail;
  final String content; // Plaintext when decrypted in memory; encrypted on wire
  final DateTime timestamp;
  final MessageType type;
  final MessageStatus status;
  final String? fileUrl;
  final String? fileName;
  final int? fileSize;
  final String? fileMimeType;
  final int? audioDurationSeconds;
  final bool isEdited;
  final bool isDeleted;
  final String? replyToMessageId;
  final String? replyToContent;
  final String? replyToSender;

  MessageModel({
    required this.id,
    required this.senderId,
    required this.senderEmail,
    required this.receiverId,
    required this.receiverEmail,
    required this.content,
    required this.timestamp,
    this.type = MessageType.text,
    this.status = MessageStatus.sent,
    this.fileUrl,
    this.fileName,
    this.fileSize,
    this.fileMimeType,
    this.audioDurationSeconds,
    this.isEdited = false,
    this.isDeleted = false,
    this.replyToMessageId,
    this.replyToContent,
    this.replyToSender,
  });

  factory MessageModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};

    MessageType parseType(String? val) {
      switch (val) {
        case 'image':
          return MessageType.image;
        case 'video':
          return MessageType.video;
        case 'audio':
          return MessageType.audio;
        case 'document':
          return MessageType.document;
        default:
          return MessageType.text;
      }
    }

    MessageStatus parseStatus(String? val) {
      switch (val) {
        case 'delivered':
          return MessageStatus.delivered;
        case 'read':
          return MessageStatus.read;
        case 'sending':
          return MessageStatus.sending;
        case 'sent':
        default:
          return MessageStatus.sent;
      }
    }

    return MessageModel(
      id: doc.id,
      senderId: data['senderId'] ?? '',
      senderEmail: data['senderEmail'] ?? '',
      receiverId: data['receiverId'] ?? '',
      receiverEmail: data['receiverEmail'] ?? '',
      content: data['content'] ?? '',
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      type: parseType(data['type']),
      status: parseStatus(data['status']),
      fileUrl: data['fileUrl'],
      fileName: data['fileName'],
      fileSize: data['fileSize'],
      fileMimeType: data['fileMimeType'],
      audioDurationSeconds: data['audioDurationSeconds'],
      isEdited: data['isEdited'] ?? false,
      isDeleted: data['isDeleted'] ?? false,
      replyToMessageId: data['replyToMessageId'],
      replyToContent: data['replyToContent'],
      replyToSender: data['replyToSender'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'senderId': senderId,
      'senderEmail': senderEmail,
      'receiverId': receiverId,
      'receiverEmail': receiverEmail,
      'content': content,
      'timestamp': Timestamp.fromDate(timestamp),
      'type': type.name,
      'status': status.name,
      'fileUrl': fileUrl,
      'fileName': fileName,
      'fileSize': fileSize,
      'fileMimeType': fileMimeType,
      'audioDurationSeconds': audioDurationSeconds,
      'isEdited': isEdited,
      'isDeleted': isDeleted,
      'replyToMessageId': replyToMessageId,
      'replyToContent': replyToContent,
      'replyToSender': replyToSender,
    };
  }

  MessageModel copyWith({
    String? id,
    String? senderId,
    String? senderEmail,
    String? receiverId,
    String? receiverEmail,
    String? content,
    DateTime? timestamp,
    MessageType? type,
    MessageStatus? status,
    String? fileUrl,
    String? fileName,
    int? fileSize,
    String? fileMimeType,
    int? audioDurationSeconds,
    bool? isEdited,
    bool? isDeleted,
    String? replyToMessageId,
    String? replyToContent,
    String? replyToSender,
  }) {
    return MessageModel(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      senderEmail: senderEmail ?? this.senderEmail,
      receiverId: receiverId ?? this.receiverId,
      receiverEmail: receiverEmail ?? this.receiverEmail,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      type: type ?? this.type,
      status: status ?? this.status,
      fileUrl: fileUrl ?? this.fileUrl,
      fileName: fileName ?? this.fileName,
      fileSize: fileSize ?? this.fileSize,
      fileMimeType: fileMimeType ?? this.fileMimeType,
      audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
      isEdited: isEdited ?? this.isEdited,
      isDeleted: isDeleted ?? this.isDeleted,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      replyToContent: replyToContent ?? this.replyToContent,
      replyToSender: replyToSender ?? this.replyToSender,
    );
  }
}
