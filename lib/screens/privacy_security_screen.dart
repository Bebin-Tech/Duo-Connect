import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../providers/auth_provider.dart';
import '../core/crypto/encryption_service.dart';

class PrivacySecurityScreen extends StatelessWidget {
  const PrivacySecurityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final user = auth.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & Security')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          children: [
            // Security Shield Header
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.accentGreen.withValues(alpha: 0.15),
                ),
                child: const Icon(
                  Icons.verified_user_rounded,
                  color: AppTheme.accentGreen,
                  size: 40,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Private conversation',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Each phone generates its own encryption identity. Compare safety numbers before sharing private messages.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark
                    ? AppTheme.darkTextSecondary
                    : AppTheme.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 28),

            // Authorized Federation Matrix
            const Text(
              'Authorized Accounts Matrix',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _buildUserTile(
                      label: 'Account 1 (Owner)',
                      email: AppConfig.user1Email,
                      isCurrentUser:
                          user?.email?.toLowerCase() ==
                          AppConfig.user1Email.toLowerCase(),
                    ),
                    const Divider(height: 24),
                    _buildUserTile(
                      label: 'Account 2 (Partner)',
                      email: AppConfig.user2Email,
                      isCurrentUser:
                          user?.email?.toLowerCase() ==
                          AppConfig.user2Email.toLowerCase(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            StreamBuilder<void>(
              stream: EncryptionService().changes,
              builder: (context, snapshot) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Safety number',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        EncryptionService().safetyNumber ??
                            'Waiting for partner secure setup.',
                      ),
                      if (EncryptionService().error != null)
                        Text(EncryptionService().error!),
                      if (EncryptionService().hasPendingPartnerKey)
                        TextButton(
                          onPressed: () async {
                            final approved = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text(
                                  'Approve changed partner key?',
                                ),
                                content: const Text(
                                  'Compare the safety number with your partner on a trusted channel before approving.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Approve'),
                                  ),
                                ],
                              ),
                            );
                            if (approved == true) {
                              await EncryptionService().acceptPartnerKey();
                            }
                          },
                          child: const Text('Review changed partner key'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Cryptographic Specifications
            const Text(
              'Cryptographic Specifications',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),

            Card(
              child: Column(
                children: [
                  _buildSpecTile(
                    'Encryption Standard',
                    'AES-256-GCM Authenticated Encryption',
                  ),
                  const Divider(),
                  _buildSpecTile(
                    'Key Derivation',
                    'X25519 agreement with HKDF-SHA256',
                  ),
                  const Divider(),
                  _buildSpecTile(
                    'IV / Nonce Generation',
                    'Cryptographically Secure Random 96-bit Nonce',
                  ),
                  const Divider(),
                  _buildSpecTile(
                    'Data Integrity',
                    '128-bit Galois MAC Tag Verification',
                  ),
                  const Divider(),
                  _buildSpecTile(
                    'Signaling & Transport',
                    'TLS 1.3 / HTTPS / WebRTC SRTP-DTLS',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Immediate Lock Action
            ElevatedButton.icon(
              icon: const Icon(Icons.lock_rounded),
              label: const Text('Lock App Immediately'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryDark,
              ),
              onPressed: () {
                auth.lockApp();
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildUserTile({
    required String label,
    required String email,
    required bool isCurrentUser,
  }) {
    return Row(
      children: [
        Icon(
          isCurrentUser ? Icons.account_circle_rounded : Icons.person_rounded,
          color: isCurrentUser ? AppTheme.primaryColor : Colors.grey,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              Text(
                email,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppTheme.accentGreen.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text(
            'AUTHORIZED',
            style: TextStyle(
              color: AppTheme.accentGreen,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSpecTile(String title, String value) {
    return ListTile(
      title: Text(
        title,
        style: const TextStyle(fontSize: 13, color: Colors.grey),
      ),
      subtitle: Text(
        value,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    );
  }
}
