import 'dart:async';
import 'dart:convert';
import '../crypto/key_manager.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../config/app_config.dart';

/// Authorization records are provisioned by an administrator, never the client.
class AccessControl {
  static bool verifyLocalEmail(String email) =>
      AppConfig.isAuthorizedEmail(email);

  static bool isAuthorizedRecord(
    Map<String, dynamic>? record, {
    required String uid,
    required String email,
  }) =>
      verifyLocalEmail(email) &&
      record?['isAuthorized'] == true &&
      record?['uid'] == uid &&
      record?['email'] == email.trim().toLowerCase();

  static Future<bool> verifyRemoteAuthorization({
    required String uid,
    required String email,
    bool allowCachedWhenOffline = false,
  }) async {
    if (!verifyLocalEmail(email)) return false;
    final cacheKey = 'dc_authorization_$uid';
    try {
      final doc = await FirebaseFirestore.instance
          .collection(AppConfig.allowedUsersCollection)
          .doc(email.trim().toLowerCase())
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 6));
      final allowed = isAuthorizedRecord(doc.data(), uid: uid, email: email);
      if (allowed) {
        await KeyManager.writeSecret(
          cacheKey,
          jsonEncode({
            'uid': uid,
            'email': email.trim().toLowerCase(),
            'isAuthorized': true,
            'verifiedAt': DateTime.now().toUtc().toIso8601String(),
          }),
        );
      } else {
        await KeyManager.removeSecret(cacheKey);
      }
      return allowed;
    } on TimeoutException {
      return allowCachedWhenOffline &&
          canUseCachedAuthorization(
            await KeyManager.readSecret(cacheKey),
            uid: uid,
            email: email,
          );
    } on FirebaseException catch (error) {
      if (allowCachedWhenOffline &&
          [
            'unavailable',
            'deadline-exceeded',
            'network-request-failed',
          ].contains(error.code)) {
        return canUseCachedAuthorization(
          await KeyManager.readSecret(cacheKey),
          uid: uid,
          email: email,
        );
      }
      if (['permission-denied', 'unauthenticated'].contains(error.code)) {
        await KeyManager.removeSecret(cacheKey);
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Only a previously server-approved, matching identity may open cached data.
  /// This does not grant cloud permissions; deployed rules still enforce revocation.
  static bool canUseCachedAuthorization(
    String? encoded, {
    required String uid,
    required String email,
    DateTime? now,
  }) {
    if (encoded == null) return false;
    try {
      final record = jsonDecode(encoded) as Map<String, dynamic>;
      final age = (now ?? DateTime.now()).difference(
        DateTime.parse(record['verifiedAt'] as String),
      );
      return isAuthorizedRecord(record, uid: uid, email: email) &&
          age >= const Duration(minutes: -5) &&
          age <= const Duration(days: 7);
    } catch (_) {
      return false;
    }
  }
}
