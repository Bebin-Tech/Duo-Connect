import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';

import 'config/firebase_options.dart';
import 'config/app_theme.dart';
import 'config/routes.dart';
import 'providers/auth_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/call_provider.dart';
import 'providers/settings_provider.dart';
import 'services/notification_service.dart';
import 'screens/splash_screen.dart';
import 'screens/login_screen.dart';
import 'screens/biometric_lock_screen.dart';
import 'screens/main_chat_screen.dart';
import 'screens/conversation_screen.dart';
import 'screens/media_preview_screen.dart';
import 'screens/file_sharing_screen.dart';
import 'screens/voice_call_screen.dart';
import 'screens/video_call_screen.dart';
import 'screens/call_history_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/privacy_security_screen.dart';
import 'screens/setup_required_screen.dart';
import 'widgets/session_privacy_gate.dart';
import 'screens/device_checks_screen.dart';

final appNavigatorKey = GlobalKey<NavigatorState>();

void handleNotification(String? payload) {
  if (payload == null) return;
  final context = appNavigatorKey.currentContext;
  if (context == null ||
      !NotificationService().navigationReady ||
      context.read<AuthProvider>().status != AuthStatus.authenticated) {
    NotificationService().retainPayload(payload);
    return;
  }
  NotificationService().retainPayload(null);
  String type = payload;
  try {
    type =
        (jsonDecode(payload) as Map<String, dynamic>)['type'] as String? ??
        'message';
  } catch (_) {}
  final route = type == 'test'
      ? AppRoutes.deviceChecks
      : (type == 'call' || type == 'call_history'
            ? AppRoutes.callHistory
            : AppRoutes.conversation);
  appNavigatorKey.currentState?.pushNamed(route);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!DefaultFirebaseOptions.isConfigured) {
    runApp(const SetupRequiredApp());
    return;
  }

  // Lock orientation to portrait
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Initialize Firebase
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  // Message encryption is initialized after restoring the authorized session.

  final preferences = await SharedPreferences.getInstance();
  if (preferences.getBool('dc_offline_test') == true) {
    await FirebaseFirestore.instance.disableNetwork();
  }
  FirebaseMessaging.onBackgroundMessage(duoBackgroundMessage);
  runApp(const DuoConnectApp());
  unawaited(
    NotificationService()
        .initialize(onSelectNotification: handleNotification)
        .catchError((Object error) {
          debugPrint('Notification initialization unavailable.');
        }),
  );
}

class DuoConnectApp extends StatelessWidget {
  const DuoConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
        ChangeNotifierProvider(create: (_) => CallProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) {
          return MaterialApp(
            navigatorKey: appNavigatorKey,
            builder: (context, child) => SessionPrivacyGate(
              navigatorKey: appNavigatorKey,
              child: child!,
            ),
            title: 'DuoConnect',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: settings.themeMode,

            // Initial Route
            initialRoute: AppRoutes.splash,

            // Named Route Map
            routes: {
              AppRoutes.splash: (ctx) => const SplashScreen(),
              AppRoutes.login: (ctx) => const LoginScreen(),
              AppRoutes.biometricLock: (ctx) => const BiometricLockScreen(),
              AppRoutes.mainChat: (ctx) => const MainChatScreen(),
              AppRoutes.conversation: (ctx) => const ConversationScreen(),
              AppRoutes.fileSharing: (ctx) => const FileSharingScreen(),
              AppRoutes.voiceCall: (ctx) => const VoiceCallScreen(),
              AppRoutes.videoCall: (ctx) => const VideoCallScreen(),
              AppRoutes.callHistory: (ctx) => const CallHistoryScreen(),
              AppRoutes.profile: (ctx) => const ProfileScreen(),
              AppRoutes.settings: (ctx) => const SettingsScreen(),
              AppRoutes.deviceChecks: (ctx) => const DeviceChecksScreen(),
              AppRoutes.privacySecurity: (ctx) => const PrivacySecurityScreen(),
            },

            // Handle MediaPreview with arguments
            onGenerateRoute: (routeSettings) {
              if (routeSettings.name == AppRoutes.mediaPreview) {
                final args = routeSettings.arguments as Map<String, dynamic>?;
                return MaterialPageRoute(
                  builder: (ctx) => MediaPreviewScreen(
                    mediaUrl: args?['url'] ?? '',
                    title: args?['title'] ?? 'Media Preview',
                  ),
                );
              }
              return null;
            },
          );
        },
      ),
    );
  }
}
