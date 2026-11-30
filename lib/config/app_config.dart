/// Application Configuration & Two-User Authorization Matrix
///
/// DuoConnect is strictly restricted to exactly two authorized users.
/// Any other account attempting authentication will be immediately rejected and signed out.
class AppConfig {
  static const String appName = 'DuoConnect';
  static const String appVersion = '1.0.0';

  // -------------------------------------------------------------
  // TWO AUTHORIZED ACCOUNTS DEFINITION
  // Replace these with the actual 2 emails agreed upon by you and your partner.
  // -------------------------------------------------------------
  static const String user1Email = 'bbebinr@gmail.com';
  static const String user2Email = 'user2@duoconnect.private';

  static const List<String> authorizedEmails = [user1Email, user2Email];

  // Fixed 2-person conversation & room identifier
  static const String privateRoomId = 'duo_primary_room';
  static const String allowedUsersCollection = 'allowed_users';
  static const String messagesCollection = 'messages';
  static const String callsCollection = 'calls';
  static const String typingCollection = 'typing_status';
  static const String userPresenceCollection = 'presence';

  // Security & Encryption
  static const String sharedSecretSalt = 'DuoConnect_ZeroTrust_2026_Salt';
  static const int encryptionKeyLength = 32; // 256 bits

  // WebRTC ICE / STUN Configuration
  static const Map<String, dynamic> rtcIceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
    ],
  };

  /// Validates whether an email address belongs to the two authorized users
  static bool isAuthorizedEmail(String? email) {
    if (email == null || email.trim().isEmpty) return false;
    final normalized = email.trim().toLowerCase();
    return authorizedEmails.any((e) => e.toLowerCase() == normalized);
  }

  /// Identifies the peer's email given the current user's email
  static String? getPartnerEmail(String currentEmail) {
    final normalized = currentEmail.trim().toLowerCase();
    if (normalized == user1Email.toLowerCase()) return user2Email;
    if (normalized == user2Email.toLowerCase()) return user1Email;
    return null;
  }
}
