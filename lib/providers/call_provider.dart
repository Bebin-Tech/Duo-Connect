import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../models/call_model.dart';
import '../services/call_service.dart';
import '../services/notification_service.dart';

class CallProvider with ChangeNotifier {
  final CallService _callService = CallService();

  CallModel? _activeCall;
  CallModel? _incomingCall;
  int _callDurationSeconds = 0;
  Timer? _durationTimer;
  StreamSubscription? _incomingCallSub;
  Timer? _incomingExpiry;
  late final Future<void> _renderersReady;
  bool _busy = false;
  bool _disposed = false;
  bool _rendererFailed = false;
  String? _errorMessage;
  String _connectionLabel = 'Connecting';
  String? get errorMessage => _errorMessage;
  String get connectionLabel => _connectionLabel;
  bool get isBusy => _busy;
  void clearError() {
    _errorMessage = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  String _describe(Object error) => error is StateError
      ? error.message.toString()
      : (error is TimeoutException
            ? 'The network did not respond. Try again when connected.'
            : 'Could not start the call. Check your connection and microphone/camera permissions.');

  CallModel? get activeCall => _activeCall;
  CallModel? get incomingCall => _incomingCall;
  int get callDurationSeconds => _callDurationSeconds;

  bool get isMuted => _callService.isMuted;
  bool get isCameraOff => _callService.isCameraOff;
  bool get isSpeakerOn => _callService.isSpeakerOn;

  RTCVideoRenderer get localRenderer => _callService.localRenderer;
  RTCVideoRenderer get remoteRenderer => _callService.remoteRenderer;

  CallProvider() {
    _callService.onCallChanged = (call) {
      _activeCall = call;
      if (call == null) {
        _durationTimer?.cancel();
        _callDurationSeconds = 0;
      } else if (call.status == CallStatus.answered &&
          _connectionLabel == 'Connected') {
        _startDurationTimer();
      }
      _notify();
    };
    _callService.onError = (message) {
      _errorMessage = message;
      _notify();
    };
    _callService.onConnectionChanged = (state) {
      _connectionLabel = state;
      if (state == 'Connected' && _activeCall?.status == CallStatus.answered) {
        _startDurationTimer();
      }
      _notify();
    };
    _renderersReady = _callService.initializeRenderers().catchError((
      Object error,
    ) {
      _rendererFailed = true;
    });
  }

  void listenForIncomingCalls(String userEmail) {
    _incomingCallSub?.cancel();
    _incomingCallSub = _callService
        .listenForIncomingCalls(userEmail)
        .listen(
          (call) {
            if (_activeCall != null) return;
            if (_incomingCall?.id == call?.id) return;
            _incomingExpiry?.cancel();
            _incomingCall = call;
            if (call != null) {
              final remaining =
                  const Duration(seconds: 45) -
                  DateTime.now().difference(call.timestamp);
              _incomingExpiry = Timer(
                remaining.isNegative ? Duration.zero : remaining,
                () {
                  if (_incomingCall?.id == call.id) {
                    _incomingCall = null;
                    _notify();
                    unawaited(
                      NotificationService().showMissedCallNotification(
                        callerName: call.callerName,
                        callType: call.type.name,
                      ),
                    );
                  }
                },
              );
            }
            _notify();
          },
          onError: (Object error) {
            _errorMessage = 'Incoming call connection unavailable.';
            _notify();
          },
        );
  }

  /// Starts an outgoing audio or video call
  Future<bool> startCall({
    required String callerId,
    required String callerEmail,
    required String callerName,
    required String receiverId,
    required String receiverEmail,
    required CallType type,
  }) async {
    if (_busy || _activeCall != null) return false;
    _busy = true;
    _errorMessage = null;
    _callDurationSeconds = 0;
    _connectionLabel = 'Connecting';
    _notify();
    try {
      await _renderersReady;
      if (_rendererFailed) {
        throw StateError('Call media initialization failed. Reopen the app.');
      }
      final id = await _callService.startCall(
        callerId: callerId,
        callerEmail: callerEmail,
        callerName: callerName,
        receiverId: receiverId,
        receiverEmail: receiverEmail,
        type: type,
      );
      if (_callService.currentCallId != id) {
        throw StateError('The call ended during setup.');
      }
      _activeCall = _activeCall?.id == id
          ? _activeCall
          : CallModel(
              id: id,
              callerId: callerId,
              callerEmail: callerEmail,
              callerName: callerName,
              receiverId: receiverId,
              receiverEmail: receiverEmail,
              type: type,
              status: CallStatus.offering,
              timestamp: DateTime.now(),
            );
      return true;
    } catch (error) {
      await _callService.endCall();
      _errorMessage = _describe(error);
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Answers incoming call
  Future<bool> answerCall(CallModel call) async {
    if (_busy || _activeCall != null) return false;
    _busy = true;
    _incomingExpiry?.cancel();
    _incomingCall = null;
    _activeCall = call.copyWith(status: CallStatus.answered);
    _callDurationSeconds = 0;
    _errorMessage = null;
    _connectionLabel = 'Connecting';
    _notify();
    try {
      await _renderersReady;
      await _callService.answerCall(call: call);
      return true;
    } catch (error) {
      await _callService.endCall();
      _activeCall = null;
      _errorMessage = _describe(error);
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Rejects incoming call
  Future<void> rejectCall(CallModel call) async {
    _incomingCall = null;
    _notify();
    _incomingExpiry?.cancel();
    try {
      await _callService.rejectCall(call.id);
    } catch (_) {
      _errorMessage = 'Could not signal call rejection. The offer will expire.';
      _notify();
    }
  }

  /// Ends current call
  Future<void> endCall() async {
    _durationTimer?.cancel();
    final duration = _callDurationSeconds;
    _activeCall = null;
    _incomingCall = null;
    _callDurationSeconds = 0;
    _notify();

    await _callService.endCall(durationSeconds: duration);
  }

  void _startDurationTimer() {
    if (_durationTimer?.isActive == true) return;
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _callDurationSeconds++;
      _notify();
    });
  }

  void toggleMute() {
    _callService.toggleMute();
    _notify();
  }

  void toggleCamera() {
    _callService.toggleCamera();
    _notify();
  }

  Future<void> switchCamera() async {
    await _callService.switchCamera();
    _notify();
  }

  void toggleSpeaker() {
    _callService.toggleSpeaker();
    _notify();
  }

  Stream<List<CallModel>> getCallHistory(String userEmail) {
    return _callService.getCallHistoryStream(userEmail);
  }

  @override
  void dispose() {
    _disposed = true;
    _incomingExpiry?.cancel();
    _callService.onError = null;
    _callService.onConnectionChanged = null;
    _callService.onCallChanged = null;
    _durationTimer?.cancel();
    _incomingCallSub?.cancel();
    _callService.dispose();
    super.dispose();
  }
}
