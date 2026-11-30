import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../config/routes.dart';
import '../providers/auth_provider.dart';

class BiometricLockScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onPasswordSignIn;
  const BiometricLockScreen({
    super.key,
    this.embedded = false,
    this.onPasswordSignIn,
  });

  @override
  State<BiometricLockScreen> createState() => _BiometricLockScreenState();
}

class _BiometricLockScreenState extends State<BiometricLockScreen> {
  @override
  void initState() {
    super.initState();
    // Auto-prompt biometrics immediately on display
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _authenticate();
    });
  }

  Future<void> _authenticate() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.unlockWithBiometrics();
    if (success && mounted && !widget.embedded) {
      Navigator.pushReplacementNamed(context, AppRoutes.mainChat);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.primaryColor.withValues(alpha: 0.15),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.3),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.fingerprint_rounded,
                      size: 54,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'DuoConnect Locked',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Touch the fingerprint sensor or look at your camera to verify your identity.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 48),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: const Text('Unlock Application'),
                    onPressed: auth.isLoading ? null : _authenticate,
                  ),
                  const SizedBox(height: 16),
                  if (auth.errorMessage != null)
                    Text(
                      auth.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  TextButton(
                    onPressed: () {
                      if (widget.embedded) {
                        widget.onPasswordSignIn?.call();
                        return;
                      }
                      Navigator.pushReplacementNamed(context, AppRoutes.login);
                    },
                    child: const Text('Sign In with Password'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
