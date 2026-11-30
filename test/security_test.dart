import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:duo_connect/config/app_config.dart';
import 'package:duo_connect/core/security/access_control.dart';
import 'package:duo_connect/core/crypto/encryption_service.dart';

void main() {
  test(
    'Offline authorization requires a recent matching server-approved identity',
    () {
      final now = DateTime.utc(2026, 11, 30);
      final record = {
        'uid': 'owner',
        'email': AppConfig.user1Email,
        'isAuthorized': true,
        'verifiedAt': now.toIso8601String(),
      };
      bool allowed(Map<String, dynamic> value, {String uid = 'owner'}) =>
          AccessControl.canUseCachedAuthorization(
            jsonEncode(value),
            uid: uid,
            email: AppConfig.user1Email,
            now: now,
          );
      expect(allowed(record), isTrue);
      expect(allowed(record, uid: 'other'), isFalse);
      expect(allowed({...record, 'isAuthorized': false}), isFalse);
      expect(
        allowed({
          ...record,
          'verifiedAt': now.subtract(const Duration(days: 8)).toIso8601String(),
        }),
        isFalse,
      );
      expect(
        AccessControl.canUseCachedAuthorization(
          null,
          uid: 'owner',
          email: AppConfig.user1Email,
          now: now,
        ),
        isFalse,
      );
    },
  );
  test(
    'Authorization rejects absent, revoked, mismatched and foreign identities',
    () {
      final record = {
        'uid': 'alice',
        'email': AppConfig.user1Email,
        'isAuthorized': true,
      };
      bool allowed(
        Map<String, dynamic>? data, {
        String uid = 'alice',
        String? email,
      }) => AccessControl.isAuthorizedRecord(
        data,
        uid: uid,
        email: email ?? AppConfig.user1Email,
      );
      expect(allowed(record), isTrue);
      expect(allowed(null), isFalse);
      expect(allowed({...record, 'isAuthorized': false}), isFalse);
      expect(allowed(record, uid: 'impostor'), isFalse);
      expect(allowed(record, email: 'intruder@example.com'), isFalse);
      expect(allowed({...record, 'email': AppConfig.user2Email}), isFalse);
    },
  );

  final crypto = EncryptionService();
  setUpAll(() => crypto.initialize(customPassphrase: 'test-only-secret'));

  test('Text round trips including Unicode and uses distinct nonces', () async {
    const clear = 'Hello 👋 வணக்கம்';
    final first = await crypto.encryptText(clear);
    final second = await crypto.encryptText(clear);
    expect(first, isNot(second));
    expect(await crypto.decryptText(first), clear);
    final parts = first.split(':');
    final bytes = base64Decode(parts[3]);
    bytes[0] ^= 1;
    expect(
      await crypto.decryptText(
        '${parts[0]}:${parts[1]}:${parts[2]}:${base64Encode(bytes)}',
      ),
      '[Encrypted Message - Verification Failed]',
    );
  });

  test(
    'Binary round trips and rejects corruption and malformed payloads',
    () async {
      final encrypted = await crypto.encryptBytes([0, 1, 255, 64]);
      expect(await crypto.decryptBytes(encrypted), [0, 1, 255, 64]);
      final corrupt = List<int>.from(encrypted)..[15] ^= 1;
      await expectLater(crypto.decryptBytes(corrupt), throwsA(anything));
      await expectLater(crypto.decryptBytes([1, 2]), throwsFormatException);
      await expectLater(
        crypto.decryptBytes([255, ...List.filled(30, 0)]),
        throwsFormatException,
      );
      expect(await crypto.decryptBytes(await crypto.encryptBytes([])), isEmpty);
    },
  );
}
