import '../../config/app_config.dart';
import 'outbox_store.dart';

/// Resolve only the original owner's historical, unprovisioned partner slot.
/// Real recipient addresses and other accounts are never redirected.
OutboxEntry migrateLegacyRecipient(
  OutboxEntry entry, {
  required String ownerId,
  required String ownerEmail,
}) {
  final email = ownerEmail.trim().toLowerCase();
  final peer = AppConfig.getPartnerEmail(email);
  if (email != AppConfig.user1Email ||
      entry.ownerId != ownerId ||
      entry.payload['senderEmail'] != email ||
      entry.payload['receiverEmail'] != 'user2@duoconnect.private' ||
      entry.payload['cancelled'] == true ||
      peer == null ||
      peer == email ||
      peer.endsWith('@duoconnect.private')) {
    return entry;
  }
  return entry.copyWith(
    payload: {
      ...entry.payload,
      'originalReceiverEmail': 'user2@duoconnect.private',
      'receiverEmail': peer,
      'receiverId':
          '', // Resolve the real UID from the server before publishing.
    },
  );
}
