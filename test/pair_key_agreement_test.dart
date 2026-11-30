import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:duo_connect/core/crypto/pair_key_agreement.dart';

void main() {
  test(
    'Both device identities derive the same key, but a third identity cannot',
    () async {
      final alice = await X25519().newKeyPair();
      final bob = await X25519().newKeyPair();
      final third = await X25519().newKeyPair();
      final a = await alice.extractPublicKey();
      final b = await bob.extractPublicKey();
      final ab = await PairKeyAgreement.derive(
        identity: alice,
        localPublic: a,
        remotePublic: b,
        roomId: 'private-room',
      );
      final ba = await PairKeyAgreement.derive(
        identity: bob,
        localPublic: b,
        remotePublic: a,
        roomId: 'private-room',
      );
      final attacker = await PairKeyAgreement.derive(
        identity: third,
        localPublic: await third.extractPublicKey(),
        remotePublic: b,
        roomId: 'private-room',
      );
      expect(ab.id, ba.id);
      expect(await ab.key.extractBytes(), await ba.key.extractBytes());
      expect(
        await attacker.key.extractBytes(),
        isNot(await ab.key.extractBytes()),
      );
    },
  );
  test('Agreement rejects an invalid/low-order peer key', () async {
    final identity = await X25519().newKeyPair();
    await expectLater(
      PairKeyAgreement.derive(
        identity: identity,
        localPublic: await identity.extractPublicKey(),
        remotePublic: SimplePublicKey(
          List.filled(32, 0),
          type: KeyPairType.x25519,
        ),
        roomId: 'private-room',
      ),
      throwsA(anything),
    );
  });
}
