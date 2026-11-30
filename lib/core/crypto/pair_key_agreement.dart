import 'dart:convert';
import 'package:cryptography/cryptography.dart';

class PairKeyAgreement {
  static Future<({String id, SecretKey key})> derive({
    required SimpleKeyPair identity,
    required SimplePublicKey localPublic,
    required SimplePublicKey remotePublic,
    required String roomId,
  }) async {
    if (remotePublic.bytes.length != 32) {
      throw const FormatException('Invalid public key');
    }
    final shared = await X25519().sharedSecretKey(
      keyPair: identity,
      remotePublicKey: remotePublic,
    );
    if ((await shared.extractBytes()).every((byte) => byte == 0)) {
      throw const FormatException('Invalid shared key');
    }
    final publicKeys = [
      base64Encode(localPublic.bytes),
      base64Encode(remotePublic.bytes),
    ]..sort();
    final context = utf8.encode('$roomId|${publicKeys.join('|')}');
    final digest = await Sha256().hash(context);
    final id = digest.bytes
        .take(8)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: shared,
      nonce: utf8.encode('DuoConnect key agreement v2'),
      info: context,
    );
    return (id: id, key: key);
  }
}
