import 'package:flutter_test/flutter_test.dart';
import 'package:duo_connect/config/app_config.dart';
import 'package:duo_connect/core/storage/outbox_store.dart';
import 'package:duo_connect/core/storage/outbox_recipient_migration.dart';

void main() {
  OutboxEntry entry({
    String owner = 'owner',
    Map<String, dynamic> changes = const {},
  }) => OutboxEntry(
    id: 'stable-id',
    ownerId: owner,
    createdAt: DateTime.utc(2026, 11, 30),
    payload: {
      'senderEmail': AppConfig.user1Email,
      'receiverEmail': 'user2@duoconnect.private',
      'receiverId': 'partner_id',
      'content': 'saved message',
      'localFile': '/private/queued.attachment',
      ...changes,
    },
  );
  OutboxEntry migrate(OutboxEntry value, {String? email}) =>
      migrateLegacyRecipient(
        value,
        ownerId: 'owner',
        ownerEmail: email ?? AppConfig.user1Email,
      );

  test(
    'Historical placeholder resolves to confirmed peer without losing saved data',
    () {
      final old = entry();
      final updated = migrate(old);
      expect(updated.id, old.id);
      expect(updated.createdAt, old.createdAt);
      expect(updated.payload['content'], old.payload['content']);
      expect(updated.payload['localFile'], old.payload['localFile']);
      expect(updated.payload['receiverEmail'], AppConfig.user2Email);
      expect(updated.payload['receiverId'], '');
      expect(
        updated.payload['originalReceiverEmail'],
        'user2@duoconnect.private',
      );
    },
  );
  test('Real recipients and foreign identities are not redirected', () {
    final real = entry(changes: {'receiverEmail': 'another@example.com'});
    expect(identical(migrate(real), real), isTrue);
    final foreign = entry(owner: 'other');
    expect(identical(migrate(foreign), foreign), isTrue);
    final wrongSender = entry(changes: {'senderEmail': AppConfig.user2Email});
    expect(identical(migrate(wrongSender), wrongSender), isTrue);
    final wrongSession = entry();
    expect(
      identical(
        migrate(wrongSession, email: AppConfig.user2Email),
        wrongSession,
      ),
      isTrue,
    );
  });
  test('Cancelled messages stay cancelled and migration is idempotent', () {
    final cancelled = entry(changes: {'cancelled': true});
    expect(identical(migrate(cancelled), cancelled), isTrue);
    final migrated = migrate(entry());
    expect(identical(migrate(migrated), migrated), isTrue);
  });
}
