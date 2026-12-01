import 'package:cloud_firestore/cloud_firestore.dart';

enum CallType { audio, video }

enum CallStatus { offering, ringing, answered, rejected, missed, ended }

class CallModel {
  final String id;
  final String callerId;
  final String callerEmail;
  final String callerName;
  final String receiverId;
  final String receiverEmail;
  final CallType type;
  final CallStatus status;
  final DateTime timestamp;
  final int durationSeconds;
  final DateTime? endedAt;

  String peerDisplayName(String currentUserId) {
    if (currentUserId == callerId) return receiverEmail.split('@').first;
    if (currentUserId == receiverId) {
      return callerName.isNotEmpty ? callerName : callerEmail.split('@').first;
    }
    return 'Partner';
  }

  CallModel({
    required this.id,
    required this.callerId,
    required this.callerEmail,
    required this.callerName,
    required this.receiverId,
    required this.receiverEmail,
    required this.type,
    this.status = CallStatus.offering,
    required this.timestamp,
    this.durationSeconds = 0,
    this.endedAt,
  });

  factory CallModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};

    CallType parseType(String? val) {
      return val == 'video' ? CallType.video : CallType.audio;
    }

    CallStatus parseStatus(String? val) {
      switch (val) {
        case 'ringing':
          return CallStatus.ringing;
        case 'answered':
          return CallStatus.answered;
        case 'rejected':
          return CallStatus.rejected;
        case 'missed':
          return CallStatus.missed;
        case 'ended':
          return CallStatus.ended;
        case 'offering':
        default:
          return CallStatus.offering;
      }
    }

    return CallModel(
      id: doc.id,
      callerId: data['callerId'] ?? '',
      callerEmail: data['callerEmail'] ?? '',
      callerName: data['callerName'] ?? 'Partner',
      receiverId: data['receiverId'] ?? '',
      receiverEmail: data['receiverEmail'] ?? '',
      type: parseType(data['type']),
      status: parseStatus(data['status']),
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      durationSeconds: data['durationSeconds'] ?? 0,
      endedAt: (data['endedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'callerId': callerId,
      'callerEmail': callerEmail,
      'callerName': callerName,
      'receiverId': receiverId,
      'receiverEmail': receiverEmail,
      'type': type.name,
      'status': status.name,
      'timestamp': Timestamp.fromDate(timestamp),
      'durationSeconds': durationSeconds,
      'endedAt': endedAt != null ? Timestamp.fromDate(endedAt!) : null,
    };
  }

  CallModel copyWith({
    String? id,
    String? callerId,
    String? callerEmail,
    String? callerName,
    String? receiverId,
    String? receiverEmail,
    CallType? type,
    CallStatus? status,
    DateTime? timestamp,
    int? durationSeconds,
    DateTime? endedAt,
  }) {
    return CallModel(
      id: id ?? this.id,
      callerId: callerId ?? this.callerId,
      callerEmail: callerEmail ?? this.callerEmail,
      callerName: callerName ?? this.callerName,
      receiverId: receiverId ?? this.receiverId,
      receiverEmail: receiverEmail ?? this.receiverEmail,
      type: type ?? this.type,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      endedAt: endedAt ?? this.endedAt,
    );
  }
}
