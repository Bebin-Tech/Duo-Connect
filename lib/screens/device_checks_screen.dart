import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart'
    show AudioPlayer, DeviceFileSource;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../config/app_config.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../core/audio/audio_recorder_service.dart';
import '../services/chat_service.dart';
import '../services/notification_service.dart';

class DeviceChecksScreen extends StatefulWidget {
  const DeviceChecksScreen({super.key});
  @override
  State<DeviceChecksScreen> createState() => _DeviceChecksScreenState();
}

class _DeviceChecksScreenState extends State<DeviceChecksScreen> {
  final _recorder = AudioRecorderService();
  final _player = AudioPlayer();
  final _renderer = RTCVideoRenderer();
  MediaStream? _camera;
  bool _rendererReady = false;
  bool _busy = false;
  bool _paused = false;
  String _status =
      'Choose a check below. Local checks do not prove two-phone calls or delivery.';
  String? _recording;
  String? _testMessageId;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _paused = prefs.getBool('dc_offline_test') ?? false;
        _testMessageId = prefs.getString('dc_last_offline_test_id');
      });
    }
  }

  Future<void> _run(Future<String> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final status = await action();
      if (mounted) setState(() => _status = status);
    } catch (error) {
      if (mounted) setState(() => _status = 'Check did not complete: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _cloud() async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return 'Sign in before checking cloud access.';
    try {
      final doc = await FirebaseFirestore.instance
          .collection(AppConfig.allowedUsersCollection)
          .doc(user.email)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 7));
      return doc.data()?['uid'] == user.uid &&
              doc.data()?['isAuthorized'] == true
          ? 'Connected and authorized. The cloud responded to this phone.'
          : 'Account authorization could not be verified.';
    } catch (_) {
      return 'Cloud unavailable. Saved messages stay on this phone.';
    }
  }

  Future<String> _toggleSync() async {
    final prefs = await SharedPreferences.getInstance();
    if (_paused) {
      await FirebaseFirestore.instance.enableNetwork();
      await prefs.setBool('dc_offline_test', false);
    } else {
      await prefs.setBool('dc_offline_test', true);
      await FirebaseFirestore.instance.disableNetwork();
    }
    if (mounted) setState(() => _paused = !_paused);
    if (!_paused) unawaited(ChatService().retryPending());
    return _paused
        ? 'Cloud sync paused for testing. This persists after restarting the app.'
        : 'Cloud sync resumed. Saved messages will retry; delivery also requires a configured recipient.';
  }

  Future<String> _saveTest() async {
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    final chat = context.read<ChatProvider>();
    if (user == null) return 'Sign in first.';
    final partner = auth.partnerEmail;
    if (partner == null || !partner.endsWith('@duoconnect.private')) {
      return 'Use the conversation to test sending to your configured partner.';
    }
    final text =
        'DuoConnect persistence check ${DateTime.now().toUtc().toIso8601String()}';
    final saved = await chat.sendTextMessage(
      senderId: user.uid,
      senderEmail: user.email!,
      receiverId: '',
      receiverEmail: partner,
      content: text,
    );
    if (!saved) return chat.errorMessage ?? 'Message was not saved.';
    _testMessageId = chat.messages.firstWhere((m) => m.content == text).id;
    await (await SharedPreferences.getInstance()).setString(
      'dc_last_offline_test_id',
      _testMessageId!,
    );
    return 'Test message saved in the encrypted outbox. Reopen the app and check the pending count.';
  }

  Future<String> _removeTest() async {
    final id = _testMessageId;
    if (id == null) return 'No persistence test message is recorded.';
    await ChatService().deleteMessage(messageId: id);
    await (await SharedPreferences.getInstance()).remove(
      'dc_last_offline_test_id',
    );
    _testMessageId = null;
    return 'Test message cancelled. Resume sync to finish clearing its queue record.';
  }

  Future<String> _microphone() async {
    final path = await _recorder.startRecording();
    if (path == null) {
      return 'Recording could not start. Check microphone permission on the phone.';
    }
    if (mounted) {
      setState(() => _status = 'Recording a five-second microphone test…');
    }
    await Future<void>.delayed(const Duration(seconds: 5));
    _recording = await _recorder.stopRecording();
    return _recording == null
        ? 'Recording did not complete.'
        : 'Recording saved locally. Tap Play recording to listen.';
  }

  Future<void> _stopCamera({bool notify = true}) async {
    final stream = _camera;
    _camera = null;
    for (final track in stream?.getTracks() ?? <MediaStreamTrack>[]) {
      await track.stop();
    }
    await stream?.dispose();
    if (_rendererReady) _renderer.srcObject = null;
    if (notify && mounted) setState(() {});
  }

  Future<String> _cameraCheck() async {
    if (_camera != null) {
      await _stopCamera();
      return 'Camera preview stopped.';
    }
    if (!_rendererReady) {
      await _renderer.initialize();
      _rendererReady = true;
    }
    _camera = await navigator.mediaDevices.getUserMedia({
      'video': {'facingMode': 'user'},
      'audio': false,
    });
    _renderer.srcObject = _camera;
    if (mounted) setState(() {});
    return 'Local camera preview is running. No call is being made.';
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    _recorder.dispose();
    unawaited(() async {
      await _stopCamera(notify: false);
      if (_rendererReady) await _renderer.dispose();
    }());
    super.dispose();
  }

  Widget _button(String label, String key, Future<String> Function() action) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: OutlinedButton(
          key: ValueKey(key),
          onPressed: _busy ? null : () => _run(action),
          child: Text(label),
        ),
      );
  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Device checks')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(_status, key: const ValueKey('checks.status')),
            const SizedBox(height: 12),
            Text(
              'Pending messages: ${chat.pendingCount}',
              key: const ValueKey('checks.pending'),
            ),
            if (chat.queueStatus != null) Text(chat.queueStatus!),
            const SizedBox(height: 20),
            _button('Check cloud connection', 'checks.cloud', _cloud),
            _button('Verify saved message storage', 'checks.storage', () async {
              final result = await ChatService().checkLocalStorage();
              return 'Saved messages readable: ${result['messages']}. Queued attachments available: ${result['attachments']}.';
            }),
            _button(
              _paused
                  ? 'Resume cloud sync'
                  : 'Pause cloud sync for offline test',
              'checks.toggleSync',
              _toggleSync,
            ),
            _button(
              'Save persistence test message',
              'checks.saveOfflineMessage',
              _saveTest,
            ),
            _button(
              'Remove persistence test message',
              'checks.removeOfflineMessage',
              _removeTest,
            ),
            _button('Retry saved messages', 'checks.retry', () async {
              await chat.retryPending();
              return 'Retry completed. Pending: ${chat.pendingCount}';
            }),
            _button(
              'Show local test notification',
              'checks.notification',
              () async => await NotificationService().showTestNotification()
                  ? 'Local notification requested. Check the notification shade.'
                  : 'Notifications are disabled or permission was denied.',
            ),
            const Divider(height: 32),
            _button(
              'Refresh cloud push registration',
              'checks.pushRegistration',
              () => NotificationService().refreshPushRegistration(),
            ),
            _button(
              'Record microphone test (5 seconds)',
              'checks.microphone',
              _microphone,
            ),
            if (_recording != null)
              _button('Play recording', 'checks.play', () async {
                await _player.play(DeviceFileSource(_recording!));
                return 'Playing the local microphone recording.';
              }),
            _button(
              _camera == null ? 'Start camera preview' : 'Stop camera preview',
              'checks.camera',
              _cameraCheck,
            ),
            if (_camera != null)
              SizedBox(
                height: 240,
                child: RTCVideoView(_renderer, mirror: true),
              ),
            const SizedBox(height: 20),
            const Text(
              'Background push delivery needs a deployed push backend. Voice/video calls and message exchange need the second authorized account and a separate endpoint.',
            ),
          ],
        ),
      ),
    );
  }
}
