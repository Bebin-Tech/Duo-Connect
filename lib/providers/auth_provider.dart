import 'dart:async';
import '../services/chat_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../core/crypto/encryption_service.dart';
import '../core/crypto/key_manager.dart';
import '../core/security/biometric_service.dart';
import '../core/security/access_control.dart';
import '../services/auth_service.dart';
import '../services/presence_service.dart';
import '../services/notification_service.dart';

enum AuthStatus {
  uninitialized,
  authenticated,
  unauthenticated,
  biometricLocked,
}

class AuthProvider with ChangeNotifier {
  final AuthService _authService = AuthService();
  final PresenceService _presenceService = PresenceService();
  final NotificationService _notificationService = NotificationService();
  final EncryptionService _crypto = EncryptionService();

  User? _currentUser;
  AuthStatus _status = AuthStatus.uninitialized;
  bool _isLoading = false;
  String? _errorMessage;
  bool _isBiometricAvailable = false;
  bool _isBiometricEnabled = false;

  User? get currentUser => _currentUser;
  AuthStatus get status => _status;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isBiometricAvailable => _isBiometricAvailable;
  bool get isBiometricEnabled => _isBiometricEnabled;
  String? get partnerEmail => _currentUser?.email != null
      ? AppConfig.getPartnerEmail(_currentUser!.email!)
      : null;

  late final Future<void> ready;

  AuthProvider() {
    ready = _initAuth();
  }

  Future<void> _initAuth() async {
    try {
      try {
        _isBiometricAvailable = await BiometricService.isBiometricAvailable();
      } catch (_) {}
      _isBiometricEnabled = await KeyManager.isBiometricEnabled();
      _currentUser = _authService.currentUser;
      if (_currentUser != null &&
          await AccessControl.verifyRemoteAuthorization(
            uid: _currentUser!.uid,
            email: _currentUser!.email ?? '',
            allowCachedWhenOffline: true,
          )) {
        _status = _isBiometricEnabled
            ? AuthStatus.biometricLocked
            : AuthStatus.authenticated;
        if (!_isBiometricEnabled) await _onUserAuthenticated();
      } else {
        _currentUser = null;
        _status = AuthStatus.unauthenticated;
      }
    } catch (_) {
      _currentUser = null;
      _status = AuthStatus.unauthenticated;
      _errorMessage =
          'Could not restore your session. Connect to the internet and sign in.';
    }
    notifyListeners();
  }

  Future<void> _onUserAuthenticated() async {
    if (_currentUser == null) return;
    await _crypto.startSession(
      uid: _currentUser!.uid,
      email: _currentUser!.email!,
    );
    unawaited(updatePresence(true));
    unawaited(_notificationService.syncToken(_currentUser!.email!));
  }

  Future<void> updatePresence(bool online) async {
    final user = _currentUser;
    if (user == null) return;
    await _presenceService.setUserPresence(
      uid: user.uid,
      email: user.email!,
      isOnline: online,
    );
  }

  /// Authenticates using email and password
  Future<bool> signIn(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final credential = await _authService.signIn(
        email: email,
        password: password,
      );
      _currentUser = credential.user;
      _status = AuthStatus.authenticated;
      await _onUserAuthenticated();

      _isLoading = false;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = e.message ?? 'Authentication failed.';
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'An error occurred during authentication: $e';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Unlocks app using Biometrics (Fingerprint / Face Unlock)
  Future<bool> unlockWithBiometrics() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final authenticated = await BiometricService.authenticate(
      reason: 'Scan your biometric to access DuoConnect',
    );

    if (authenticated) {
      _currentUser = _authService.currentUser;
      final savedCreds = await KeyManager.getSavedCredentials();
      final email = savedCreds['email'];
      final password = savedCreds['password'];

      if (_currentUser == null && email != null && password != null) {
        try {
          await _authService.signIn(email: email, password: password);
          _currentUser = _authService.currentUser;
        } catch (_) {
          _currentUser = null;
        }
      }

      if (_currentUser == null ||
          !await AccessControl.verifyRemoteAuthorization(
            uid: _currentUser!.uid,
            email: _currentUser!.email ?? '',
            allowCachedWhenOffline: true,
          )) {
        await _authService.signOut();
        _currentUser = null;
        _status = AuthStatus.unauthenticated;
        _errorMessage = 'Please sign in with an authorized account.';
        _isLoading = false;
        notifyListeners();
        return false;
      }

      _status = AuthStatus.authenticated;
      await _onUserAuthenticated();
      _isLoading = false;
      notifyListeners();
      return true;
    } else {
      _errorMessage = 'Biometric verification cancelled or failed.';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Locks application requiring biometric authentication upon resume
  void lockApp() {
    if (_currentUser != null && _isBiometricEnabled) {
      _status = AuthStatus.biometricLocked;
      notifyListeners();
    }
  }

  /// Sends password reset
  Future<bool> resetPassword(String email) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authService.sendPasswordReset(email);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Toggles biometric setting
  Future<void> setBiometricEnabled(bool enabled) async {
    if (enabled &&
        !await BiometricService.authenticate(
          reason: 'Confirm biometric app lock',
        )) {
      _errorMessage = 'Biometric app lock was not enabled.';
      notifyListeners();
      return;
    }
    _isBiometricEnabled = enabled;
    await KeyManager.saveBiometricEnabled(enabled);
    notifyListeners();
  }

  /// Signs out
  Future<void> signOut() async {
    ChatService().stopSession();
    _crypto.stopSession();
    await _notificationService.stopTokenSync();
    if (_currentUser != null) {
      await _presenceService.setUserPresence(
        uid: _currentUser!.uid,
        email: _currentUser!.email!,
        isOnline: false,
      );
    }
    await _authService.signOut(clearSavedBiometrics: false);
    _currentUser = null;
    _status = AuthStatus.unauthenticated;
    notifyListeners();
  }
}
