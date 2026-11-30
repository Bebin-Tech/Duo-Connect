import 'package:firebase_auth/firebase_auth.dart';
import '../config/app_config.dart';
import '../core/crypto/key_manager.dart';
import '../core/security/access_control.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  /// Signs in with Email and Password with Strict Two-User Verification
  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();

    // 1. Strict Local Whitelist Check
    if (!AppConfig.isAuthorizedEmail(cleanEmail)) {
      throw FirebaseAuthException(
        code: 'unauthorized-user',
        message:
            'Access Denied: This private application is restricted exclusively to authorized accounts.',
      );
    }

    // 2. Perform Firebase Authentication
    final credential = await _auth.signInWithEmailAndPassword(
      email: cleanEmail,
      password: password,
    );

    // 3. Strict Remote Backend Authorization Verification
    final isAuthorized = await AccessControl.verifyRemoteAuthorization(
      uid: credential.user!.uid,
      email: cleanEmail,
    );

    if (!isAuthorized) {
      await _auth.signOut();
      throw FirebaseAuthException(
        code: 'backend-unauthorized',
        message:
            'Backend Security Access Denied: User account is not enrolled in the authorized pair registry.',
      );
    }

    // Save credentials securely for biometric unlock
    await KeyManager.saveCredentials(cleanEmail, password);

    return credential;
  }

  /// Sends password reset email
  Future<void> sendPasswordReset(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!AppConfig.isAuthorizedEmail(cleanEmail)) {
      throw FirebaseAuthException(
        code: 'unauthorized-user',
        message:
            'Password reset is only allowed for the two authorized application accounts.',
      );
    }
    await _auth.sendPasswordResetEmail(email: cleanEmail);
  }

  /// Signs out and optionally preserves biometric credentials
  Future<void> signOut({bool clearSavedBiometrics = false}) async {
    if (clearSavedBiometrics) {
      await KeyManager.clearSavedCredentials();
      await KeyManager.saveBiometricEnabled(false);
    }
    await _auth.signOut();
  }
}
