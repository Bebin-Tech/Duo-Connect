import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import '../../config/app_config.dart';
import 'key_manager.dart';
import 'pair_key_agreement.dart';

/// Device-generated X25519 agreement, HKDF-SHA256, and versioned AES-256-GCM.
/// Old keys are retained locally to read history after an approved key change.
class EncryptionService {
  static final EncryptionService _instance = EncryptionService._();
  factory EncryptionService() => _instance;
  EncryptionService._();
  final AesGcm _cipher = AesGcm.with256bits();
  final Map<String, SecretKey> _keys = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;
  StreamSubscription? _peerSub;
  Future<void> _keyUpdates = Future.value();
  SimpleKeyPair? _identity;
  String? _uid;
  String? _keyId;
  String? _safety;
  SecretKey? _legacyKey;
  String? _error;
  ({
    String owner,
    String peer,
    String id,
    SecretKey key,
    String remote,
    String safety,
  })?
  _pending;
  bool get isInitialized =>
      _keyId != null && _keys.containsKey(_keyId) && _pending == null;
  String? get safetyNumber => _pending?.safety ?? _safety;
  String? get error => _error;
  bool get hasPendingPartnerKey => _pending != null;

  /// Explicit passphrases are useful for primitive tests and old-data migration.
  /// Production sessions use startSession; a public/default key is never used to send.
  Future<void> initialize({String? customPassphrase}) async {
    if (customPassphrase == null) {
      throw StateError('An authorized device session is required.');
    }
    final key =
        await Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: 100000,
          bits: 256,
        ).deriveKey(
          secretKey: SecretKey(utf8.encode(customPassphrase)),
          nonce: utf8.encode(AppConfig.sharedSecretSalt),
        );
    _keyId = 'explicit-test-key';
    _keys[_keyId!] = key;
    _pending = null;
  }

  Future<void> startSession({
    required String uid,
    required String email,
  }) async {
    if (_uid == uid && _identity != null) return;
    stopSession();
    _uid = uid;
    final encoded = await KeyManager.readSecret('dc_identity_$uid');
    SimpleKeyPair identity;
    if (encoded == null) {
      identity = await X25519().newKeyPair();
      final extracted = await identity.extract();
      await KeyManager.writeSecret(
        'dc_identity_$uid',
        jsonEncode({
          'private': base64Encode(extracted.bytes),
          'public': base64Encode(extracted.publicKey.bytes),
        }),
      );
    } else {
      final data = jsonDecode(encoded) as Map<String, dynamic>;
      identity = SimpleKeyPairData(
        base64Decode(data['private'] as String),
        publicKey: SimplePublicKey(
          base64Decode(data['public'] as String),
          type: KeyPairType.x25519,
        ),
        type: KeyPairType.x25519,
      );
    }
    if (_uid != uid) return;
    _identity = identity;
    final ring = await KeyManager.readSecret('dc_message_keys_$uid');
    if (ring != null) {
      final data = jsonDecode(ring) as Map<String, dynamic>;
      for (final entry in (data['keys'] as Map<String, dynamic>).entries) {
        _keys[entry.key] = SecretKey(base64Decode(entry.value as String));
      }
      _keyId = data['current'] as String?;
      if (_keyId != null && _keys[_keyId] != null) {
        _safety = await _fingerprint(_keys[_keyId]!);
      }
    }
    final public = await identity.extractPublicKey();
    final firestore = FirebaseFirestore.instance;
    unawaited(
      firestore
          .collection('device_keys')
          .doc(email.trim().toLowerCase())
          .set({
            'uid': uid,
            'email': email.trim().toLowerCase(),
            'publicKey': base64Encode(public.bytes),
            'version': 1,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 5))
          .catchError((Object error) {
            if (_uid == uid) {
              _error = 'Secure setup is waiting for a cloud connection.';
              _changes.add(null);
            }
          }),
    );
    final peer = AppConfig.getPartnerEmail(email);
    if (peer == null) return;
    _peerSub = firestore
        .collection('device_keys')
        .doc(peer)
        .snapshots()
        .listen(
          (snapshot) {
            final remote = snapshot.data()?['publicKey'] as String?;
            if (remote == null) return;
            _keyUpdates = _keyUpdates
                .then((_) => _usePeer(uid, peer, remote, identity, public))
                .catchError((Object error) {
                  if (_uid == uid) {
                    _error = 'Partner secure setup could not be verified.';
                    _changes.add(null);
                  }
                });
          },
          onError: (Object error) {
            if (_uid == uid) {
              _error = 'Secure key exchange is unavailable.';
              _changes.add(null);
            }
          },
        );
    _changes.add(null);
  }

  Future<String> _fingerprint(SecretKey key) async {
    final digest = await Sha256().hash(await key.extractBytes());
    final hex = digest.bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return [
      for (var i = 0; i < hex.length; i += 4) hex.substring(i, i + 4),
    ].join(' ');
  }

  Future<void> _usePeer(
    String uid,
    String peer,
    String remote,
    SimpleKeyPair identity,
    SimplePublicKey public,
  ) async {
    if (_uid != uid) return;
    final remotePublic = SimplePublicKey(
      base64Decode(remote),
      type: KeyPairType.x25519,
    );
    final derived = await PairKeyAgreement.derive(
      identity: identity,
      localPublic: public,
      remotePublic: remotePublic,
      roomId: AppConfig.privateRoomId,
    );
    final safety = await _fingerprint(derived.key);
    final pin = await KeyManager.readSecret('dc_partner_pin_${uid}_$peer');
    if (_uid != uid) return;
    if (pin != null && pin != remote) {
      _pending = (
        owner: uid,
        peer: peer,
        id: derived.id,
        key: derived.key,
        remote: remote,
        safety: safety,
      );
      _error =
          'Partner security key changed. Compare safety numbers before approving it.';
      _changes.add(null);
      return;
    }
    await _install(uid, peer, derived.id, derived.key, remote, safety);
  }

  Future<void> _install(
    String uid,
    String peer,
    String id,
    SecretKey key,
    String remote,
    String safety,
  ) async {
    if (_uid != uid) return;
    final ring = <String, String>{};
    for (final entry in {..._keys, id: key}.entries) {
      ring[entry.key] = base64Encode(await entry.value.extractBytes());
    }
    await KeyManager.writeSecret(
      'dc_message_keys_$uid',
      jsonEncode({'current': id, 'keys': ring}),
    );
    await KeyManager.writeSecret('dc_partner_pin_${uid}_$peer', remote);
    if (_uid != uid) return;
    _keys[id] = key;
    _keyId = id;
    _safety = safety;
    _pending = null;
    _error = null;
    _changes.add(null);
  }

  Future<void> acceptPartnerKey() async {
    final pending = _pending;
    if (pending != null) {
      await _install(
        pending.owner,
        pending.peer,
        pending.id,
        pending.key,
        pending.remote,
        pending.safety,
      );
    }
  }

  void stopSession() {
    unawaited(_peerSub?.cancel() ?? Future.value());
    _peerSub = null;
    _uid = null;
    _identity = null;
    _keyId = null;
    _keys.clear();
    _pending = null;
    _legacyKey = null;
    _safety = null;
    _error = null;
    _changes.add(null);
  }

  SecretKey get _sendingKey {
    if (!isInitialized) throw StateError('Waiting for partner secure setup.');
    return _keys[_keyId]!;
  }

  Future<String> encryptText(String clear) async {
    final key = _sendingKey;
    final id = _keyId!;
    final box = await _cipher.encrypt(
      utf8.encode(clear),
      secretKey: key,
      aad: utf8.encode(id),
    );
    return 'v2:$id:${base64Encode(box.nonce)}:${base64Encode([...box.cipherText, ...box.mac.bytes])}';
  }

  Future<String> decryptText(String payload) async {
    try {
      final parts = payload.split(':');
      if (parts.length == 4 && parts[0] == 'v2') {
        final key = _keys[parts[1]];
        if (key == null) return '[Message key unavailable on this device]';
        final bytes = base64Decode(parts[3]);
        if (bytes.length < 16) {
          throw const FormatException('Invalid ciphertext');
        }
        final clear = await _cipher.decrypt(
          SecretBox(
            bytes.sublist(0, bytes.length - 16),
            nonce: base64Decode(parts[2]),
            mac: Mac(bytes.sublist(bytes.length - 16)),
          ),
          secretKey: key,
          aad: utf8.encode(parts[1]),
        );
        return utf8.decode(clear);
      }
      if (parts.length == 2) {
        final bytes = base64Decode(parts[1]);
        if (bytes.length < 16) {
          throw const FormatException('Invalid old ciphertext');
        }
        final key = await _oldKey();
        return utf8.decode(
          await _cipher.decrypt(
            SecretBox(
              bytes.sublist(0, bytes.length - 16),
              nonce: base64Decode(parts[0]),
              mac: Mac(bytes.sublist(bytes.length - 16)),
            ),
            secretKey: key,
          ),
        );
      }
      if (!payload.contains(':')) return payload;
      throw const FormatException('Unknown encrypted format');
    } catch (_) {
      return '[Encrypted Message - Verification Failed]';
    }
  }

  Future<SecretKey> _oldKey() async => _legacyKey ??=
      await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 100000,
        bits: 256,
      ).deriveKey(
        secretKey: SecretKey(
          utf8.encode(
            '${AppConfig.user1Email}_${AppConfig.user2Email}_DuoKey2026',
          ),
        ),
        nonce: utf8.encode(AppConfig.sharedSecretSalt),
      );

  Future<List<int>> encryptBytes(List<int> bytes) async {
    final key = _sendingKey;
    final keyId = _keyId!;
    final box = await _cipher.encrypt(
      bytes,
      secretKey: key,
      aad: utf8.encode(keyId),
    );
    final id = utf8.encode(keyId);
    return [
      2,
      id.length,
      ...id,
      ...box.nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ];
  }

  Future<List<int>> decryptBytes(List<int> data) async {
    if (data.length < 29) {
      throw const FormatException('Invalid encrypted file payload');
    }
    if (data[0] == 2) {
      final length = data[1];
      if (length < 1 || length > 80 || data.length < 2 + length + 28) {
        throw const FormatException('Invalid file header');
      }
      final id = utf8.decode(data.sublist(2, 2 + length));
      final key = _keys[id];
      if (key == null) throw StateError('File key unavailable on this device.');
      final start = 2 + length;
      return _cipher.decrypt(
        SecretBox(
          data.sublist(start + 12, data.length - 16),
          nonce: data.sublist(start, start + 12),
          mac: Mac(data.sublist(data.length - 16)),
        ),
        secretKey: key,
        aad: utf8.encode(id),
      );
    }
    if (data[0] != 12) {
      throw const FormatException('Invalid encrypted file payload');
    }
    return _cipher.decrypt(
      SecretBox(
        data.sublist(13, data.length - 16),
        nonce: data.sublist(1, 13),
        mac: Mac(data.sublist(data.length - 16)),
      ),
      secretKey: await _oldKey(),
    );
  }
}
