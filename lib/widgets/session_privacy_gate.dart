import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/call_provider.dart';
import '../providers/settings_provider.dart';
import '../screens/biometric_lock_screen.dart';
import '../services/notification_service.dart';

/// Covers every route while backgrounded/locked without destroying its state.
class SessionPrivacyGate extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  const SessionPrivacyGate({
    super.key,
    required this.child,
    required this.navigatorKey,
  });
  @override
  State<SessionPrivacyGate> createState() => _SessionPrivacyGateState();
}

class _SessionPrivacyGateState extends State<SessionPrivacyGate>
    with WidgetsBindingObserver {
  bool _resumed = true;
  bool? _lastReadable;
  Timer? _lockTimer;
  bool _hadSession = false;
  bool _redirecting = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final auth = context.read<AuthProvider>();
    final resumed = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      context.read<ChatProvider>().setForeground(false);
      _lockTimer?.cancel();
      final minutes = context.read<SettingsProvider>().autoLockMinutes;
      if (minutes == 0) {
        auth.lockApp();
      } else {
        _lockTimer = Timer(Duration(minutes: minutes), () {
          if (mounted && !_resumed) auth.lockApp();
        });
      }
      unawaited(auth.updatePresence(false));
      setState(() => _resumed = false);
    } else if (resumed) {
      _lockTimer?.cancel();
      context.read<ChatProvider>().setForeground(
        auth.status == AuthStatus.authenticated,
      );
      unawaited(auth.updatePresence(true));
      setState(() => _resumed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = context.watch<AuthProvider>().status;
    final locked = status == AuthStatus.biometricLocked;
    if (status == AuthStatus.authenticated) _hadSession = true;
    if (status == AuthStatus.unauthenticated && _hadSession) {
      _hadSession = false;
      _redirecting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<ChatProvider>().clearSession();
        unawaited(context.read<CallProvider>().endCall());
        widget.navigatorKey.currentState?.pushNamedAndRemoveUntil(
          '/login',
          (_) => false,
        );
        setState(() => _redirecting = false);
      });
    }
    final readable =
        _resumed &&
        context.read<AuthProvider>().status == AuthStatus.authenticated;
    if (_lastReadable != readable) {
      _lastReadable = readable;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<ChatProvider>().setForeground(readable);
        if (readable) NotificationService().deliverPending();
      });
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: locked || !_resumed || _redirecting,
          child: widget.child,
        ),
        if (!_resumed || _redirecting)
          const Positioned.fill(child: ColoredBox(color: Color(0xFF0F172A)))
        else if (locked)
          Positioned.fill(
            child: BiometricLockScreen(
              embedded: true,
              onPasswordSignIn: () async {
                await context.read<AuthProvider>().signOut();
                widget.navigatorKey.currentState?.pushNamedAndRemoveUntil(
                  '/login',
                  (_) => false,
                );
              },
            ),
          ),
      ],
    );
  }
}
