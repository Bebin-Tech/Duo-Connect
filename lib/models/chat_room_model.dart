import 'package:cloud_firestore/cloud_firestore.dart';

class ChatRoomModel {
  final String id;
  final String lastMessage;
  final DateTime lastMessageTimestamp;
  final Map<String, int> unreadCounts;
  final Map<String, bool> typingStatus;

  ChatRoomModel({
    required this.id,
    required this.lastMessage,
    required this.lastMessageTimestamp,
    required this.unreadCounts,
    required this.typingStatus,
  });

  factory ChatRoomModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ChatRoomModel(
      id: doc.id,
      lastMessage: data['lastMessage'] ?? '',
      lastMessageTimestamp:
          (data['lastMessageTimestamp'] as Timestamp?)?.toDate() ??
          DateTime.now(),
      unreadCounts: Map<String, int>.from(data['unreadCounts'] ?? {}),
      typingStatus: Map<String, bool>.from(data['typingStatus'] ?? {}),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'lastMessage': lastMessage,
      'lastMessageTimestamp': Timestamp.fromDate(lastMessageTimestamp),
      'unreadCounts': unreadCounts,
      'typingStatus': typingStatus,
    };
  }
}
