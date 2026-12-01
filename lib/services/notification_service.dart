import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../config/firebase_options.dart';

@pragma('vm:entry-point')
Future<void> duoBackgroundMessage(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Notification payloads are displayed by Android while backgrounded.
  if (message.notification == null) {
    await NotificationService().showRemote(message);
  }
}

class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  static const channelMessagesId = 'duo_messages_channel';
  static const channelCallsId = 'duo_calls_channel';
  Function(String? payload)? onNotificationTapped;
  bool _navigationReady = false;
  bool get navigationReady => _navigationReady;
  void setNavigationReady(bool ready) {
    _navigationReady = ready;
  }

  Future<void>? _localReady;
  StreamSubscription? _foregroundSub;
  StreamSubscription? _openedSub;
  StreamSubscription? _tokenSub;
  String? _email;
  String? _pending;
  bool _conversationVisible = false;

  void setConversationVisible(bool value) {
    _conversationVisible = value;
  }

  void retainPayload(String? payload) {
    _pending = payload;
  }

  void deliverPending() {
    if (!_navigationReady) return;
    final payload = _pending;
    if (payload != null) {
      _pending = null;
      onNotificationTapped?.call(payload);
    }
  }

  String _payload(RemoteMessage message) => jsonEncode(message.data);
  void _tapped(String? payload) {
    _pending = payload;
    onNotificationTapped?.call(payload);
  }

  Future<void> _initializeLocal() => _localReady ??= (() async {
    await _local.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (response) => _tapped(response.payload),
    );
    final android = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelMessagesId,
        'Messages & Files',
        description: 'Private message and file notifications',
        importance: Importance.high,
      ),
    );
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelCallsId,
        'Audio & Video Calls',
        description: 'Incoming and missed calls',
        importance: Importance.max,
      ),
    );
  })();

  Future<void> initialize({
    Function(String? payload)? onSelectNotification,
  }) async {
    onNotificationTapped = onSelectNotification;
    await _initializeLocal();
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
      unawaited(showRemote(message));
    });
    _openedSub = FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => _tapped(_payload(message)),
    );
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      _pending = launch?.notificationResponse?.payload;
    }
    try {
      final initial = await _fcm.getInitialMessage().timeout(
        const Duration(seconds: 5),
      );
      if (initial != null) _pending = _payload(initial);
    } catch (_) {}
    if (_pending != null) onNotificationTapped?.call(_pending);
  }

  Future<bool> requestPermission() async {
    final permission = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return permission.authorizationStatus == AuthorizationStatus.authorized ||
        permission.authorizationStatus == AuthorizationStatus.provisional;
  }

  Future<bool> get enabled async =>
      (await SharedPreferences.getInstance()).getBool(
        'dc_notifications_enabled',
      ) ??
      true;

  Future<void> syncToken(String userEmail) async {
    _email = userEmail.trim().toLowerCase();
    await _tokenSub?.cancel();
    _tokenSub = _fcm.onTokenRefresh.listen((token) {
      unawaited(_saveToken(token));
    });
    try {
      final token = await _fcm.getToken().timeout(const Duration(seconds: 8));
      if (token != null) await _saveToken(token);
    } catch (_) {}
  }

  Future<void> _saveToken(String token) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.email?.toLowerCase() != _email) return;
    try {
      await FirebaseFirestore.instance
          .collection(AppConfig.userPresenceCollection)
          .doc(_email)
          .set({
            'uid': user.uid,
            'email': _email,
            'fcmToken': token,
          }, SetOptions(merge: true))
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> stopTokenSync() async {
    await _tokenSub?.cancel();
    _tokenSub = null;
    final email = _email;
    _email = null;
    if (email == null) return;
    try {
      await FirebaseFirestore.instance
          .collection(AppConfig.userPresenceCollection)
          .doc(email)
          .update({'fcmToken': FieldValue.delete()})
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  /// Repair only this installation's push registration; never exposes its token.
  Future<String> refreshPushRegistration() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user?.email == null) return 'Sign in before registering this phone.';
    try {
      _email = user!.email!.trim().toLowerCase();
      await _fcm.deleteToken().timeout(const Duration(seconds: 10));
      final token = await _fcm.getToken().timeout(const Duration(seconds: 15));
      if (token == null) {
        return 'This phone did not receive a push registration.';
      }
      await _saveToken(token);
      final saved = await FirebaseFirestore.instance
          .collection(AppConfig.userPresenceCollection)
          .doc(_email)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 7));
      return saved.data()?['uid'] == user.uid &&
              saved.data()?['fcmToken'] == token
          ? 'This phone’s new push registration matches Firebase. A delivery test is still required.'
          : 'Push registration could not be verified in Firebase. Retry with a connection.';
    } on FirebaseException catch (error) {
      return 'Push registration failed (${error.code}). Check the connection and retry.';
    } catch (_) {
      return 'Push registration timed out or was unavailable. Retry with a connection.';
    }
  }

  Future<void> showRemote(RemoteMessage message) async {
    if (!await enabled) return;
    final isCall = message.data['type'] == 'call';
    if (_conversationVisible && !isCall && message.data['type'] != 'test') {
      return;
    }
    await _initializeLocal();
    final details = AndroidNotificationDetails(
      isCall ? channelCallsId : channelMessagesId,
      isCall ? 'Audio & Video Calls' : 'Messages & Files',
      importance: isCall ? Importance.max : Importance.high,
      priority: Priority.high,
      category: isCall
          ? AndroidNotificationCategory.call
          : AndroidNotificationCategory.message,
    );
    await _local.show(
      message.messageId?.hashCode ?? message.hashCode,
      message.data['type'] == 'test'
          ? 'DuoConnect notification test'
          : (isCall ? 'Incoming call' : 'New private message'),
      message.data['type'] == 'test'
          ? 'Cloud push reached this phone.'
          : (isCall
                ? 'Open DuoConnect to answer.'
                : 'Open DuoConnect to view it.'),
      NotificationDetails(android: details),
      payload: _payload(message),
    );
  }

  Future<bool> showTestNotification() async {
    if (!await enabled || !await requestPermission()) return false;
    await _initializeLocal();
    await _local.show(
      7171,
      'DuoConnect notification check',
      'Local notifications are enabled on this phone.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          channelMessagesId,
          'Messages & Files',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: jsonEncode({'type': 'test'}),
    );
    return true;
  }

  Future<void> showMissedCallNotification({
    required String callerName,
    required String callType,
  }) async {
    if (!await enabled) return;
    await _initializeLocal();
    await _local.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'Missed $callType call',
      'Open DuoConnect to view call history.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          channelCallsId,
          'Audio & Video Calls',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      payload: jsonEncode({'type': 'call_history'}),
    );
  }
}
