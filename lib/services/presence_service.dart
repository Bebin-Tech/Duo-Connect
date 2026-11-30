import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_config.dart';
import '../models/user_model.dart';

class PresenceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  Timer? _typingDebounce;

  /// Updates current user online status and last seen timestamp
  Future<void> setUserPresence({
    required String uid,
    required String email,
    required bool isOnline,
  }) async {
    try {
      await _firestore
          .collection(AppConfig.userPresenceCollection)
          .doc(email.trim().toLowerCase())
          .set({
            'uid': uid,
            'email': email.trim().toLowerCase(),
            'isOnline': isOnline,
            'lastSeen': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true))
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  /// Streams real-time presence data for the partner
  Stream<UserModel?> getPartnerPresenceStream(String partnerEmail) {
    return _firestore
        .collection(AppConfig.userPresenceCollection)
        .doc(partnerEmail.trim().toLowerCase())
        .snapshots()
        .map((doc) {
          if (!doc.exists) return null;
          return UserModel.fromFirestore(doc);
        });
  }

  /// Updates typing status for current user in the shared room
  Future<void> setTypingStatus({
    required String userEmail,
    required bool isTyping,
  }) async {
    try {
      final key = userEmail.replaceAll('.', '_').toLowerCase();
      await _firestore
          .collection(AppConfig.typingCollection)
          .doc(AppConfig.privateRoomId)
          .set({
            key: isTyping,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true))
          .timeout(const Duration(seconds: 4));

      // Reset typing automatically after 4 seconds
      if (isTyping) {
        _typingDebounce?.cancel();
        _typingDebounce = Timer(const Duration(seconds: 4), () {
          setTypingStatus(userEmail: userEmail, isTyping: false);
        });
      }
    } catch (_) {}
  }

  /// Streams typing status of the partner
  Stream<bool> getPartnerTypingStream(String partnerEmail) {
    final key = partnerEmail.replaceAll('.', '_').toLowerCase();
    return _firestore
        .collection(AppConfig.typingCollection)
        .doc(AppConfig.privateRoomId)
        .snapshots()
        .map((doc) {
          if (!doc.exists) return false;
          final data = doc.data() ?? {};
          return data[key] == true;
        });
  }
}
