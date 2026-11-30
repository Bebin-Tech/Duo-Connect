import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../config/app_config.dart';
import '../core/audio/ongoing_call_service.dart';
import '../models/call_model.dart';

class CallService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  String? _currentCallId;
  void Function(CallModel? call)? onCallChanged;
  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _hasRemoteDescription = false;
  bool _settingRemoteDescription = false;
  Future<void>? _disposingResources;
  Timer? _ringTimeout;
  Timer? _disconnectTimeout;
  void Function(String message)? onError;
  void Function(String state)? onConnectionChanged;

  void _monitorConnection() {
    _peerConnection?.onIceConnectionState = (state) {
      if (_currentCallId == null) return;
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _disconnectTimeout?.cancel();
        onConnectionChanged?.call('Connected');
      } else if (state ==
          RTCIceConnectionState.RTCIceConnectionStateDisconnected) {
        onConnectionChanged?.call('Reconnecting');
        _disconnectTimeout?.cancel();
        _disconnectTimeout = Timer(const Duration(seconds: 12), () {
          onError?.call('The call disconnected.');
          unawaited(endCall());
        });
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        onError?.call('The call connection failed.');
        unawaited(endCall());
      } else {
        onConnectionChanged?.call('Connecting');
      }
    };
  }

  Future<void> _setRemoteDescription(RTCSessionDescription description) async {
    final connection = _peerConnection;
    if (connection == null) return;
    await connection.setRemoteDescription(description);
    _hasRemoteDescription = true;
    for (final candidate in _pendingCandidates) {
      await _peerConnection!.addCandidate(candidate);
    }
    _pendingCandidates.clear();
  }

  Future<void> _addRemoteCandidate(RTCIceCandidate candidate) async {
    final connection = _peerConnection;
    if (connection == null) return;
    try {
      if (!_hasRemoteDescription) {
        _pendingCandidates.add(candidate);
      } else {
        await connection.addCandidate(candidate);
      }
    } catch (_) {
      onError?.call('A call connection candidate could not be applied.');
    }
  }

  StreamSubscription? _callDocSubscription;
  StreamSubscription? _candidatesSubscription;

  bool _isMuted = false;
  bool _isCameraOff = false;
  bool _isSpeakerOn = false;

  bool get isMuted => _isMuted;
  bool get isCameraOff => _isCameraOff;
  bool get isSpeakerOn => _isSpeakerOn;
  String? get currentCallId => _currentCallId;

  CollectionReference get _callsRef =>
      _firestore.collection(AppConfig.callsCollection);

  Future<void> initializeRenderers() async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();
  }

  /// Creates and starts an outgoing call (Audio or Video)
  Future<String> startCall({
    required String callerId,
    required String callerEmail,
    required String callerName,
    required String receiverId,
    required String receiverEmail,
    required CallType type,
  }) async {
    if (receiverEmail.endsWith('@duoconnect.private')) {
      throw StateError('The second account is not configured yet.');
    }
    final recipient = await _firestore
        .collection(AppConfig.allowedUsersCollection)
        .doc(receiverEmail.trim().toLowerCase())
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 6));
    final recipientId = recipient.data()?['uid'] as String?;
    if (recipientId == null || recipient.data()?['isAuthorized'] != true) {
      throw StateError('The partner account has not been configured.');
    }
    final callDoc = _callsRef.doc();
    _currentCallId = callDoc.id;

    // 1. Get user media (mic + camera)
    final Map<String, dynamic> mediaConstraints = {
      'audio': true,
      'video': type == CallType.video
          ? {
              'facingMode': 'user',
              'mandatory': {
                'minWidth': '640',
                'minHeight': '480',
                'minFrameRate': '30',
              },
            }
          : false,
    };

    _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
    await OngoingCallService.start(video: type == CallType.video);
    localRenderer.srcObject = _localStream;

    // 2. Create WebRTC PeerConnection
    _peerConnection = await createPeerConnection(AppConfig.rtcIceServers, {
      'mandatory': {},
      'optional': [],
    });

    _monitorConnection();
    // 3. Attach local media tracks
    for (final track in _localStream!.getTracks()) {
      await _peerConnection!.addTrack(track, _localStream!);
    }

    // 4. Handle incoming remote stream tracks
    _peerConnection?.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
        remoteRenderer.srcObject = _remoteStream;
      }
    };

    // 5. Gather ICE candidates and write to Firestore
    _peerConnection?.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null) {
        unawaited(
          callDoc
              .collection('callerCandidates')
              .add(candidate.toMap())
              .then<void>((_) {})
              .catchError((Object error) {
                onError?.call('Call signaling connection unavailable.');
              }),
        );
      }
    };

    // 6. Create SDP Offer
    final offer = await _peerConnection!.createOffer();

    // 7. Write Call document to Firestore
    final callData = CallModel(
      id: callDoc.id,
      callerId: callerId,
      callerEmail: callerEmail,
      callerName: callerName,
      receiverId: recipientId,
      receiverEmail: receiverEmail,
      type: type,
      status: CallStatus.offering,
      timestamp: DateTime.now(),
    );

    final map = callData.toMap();
    map['offer'] = {'sdp': offer.sdp, 'type': offer.type};
    await callDoc.set(map).timeout(const Duration(seconds: 8));
    _ringTimeout = Timer(const Duration(seconds: 45), () {
      onError?.call('No answer. Call ended.');
      unawaited(endCall());
    });
    await _peerConnection!.setLocalDescription(offer);

    // 8. Listen for SDP Answer from receiver
    _callDocSubscription = callDoc.snapshots().listen((snapshot) async {
      final data = snapshot.data() as Map<String, dynamic>?;
      if (data == null) return;

      if (data['status'] == CallStatus.rejected.name ||
          data['status'] == CallStatus.ended.name) {
        await disposeCallResources();
        return;
      }

      if (!_hasRemoteDescription &&
          !_settingRemoteDescription &&
          data.containsKey('answer')) {
        _settingRemoteDescription = true;
        _ringTimeout?.cancel();
        final answerMap = data['answer'] as Map<String, dynamic>;
        final answer = RTCSessionDescription(
          answerMap['sdp'],
          answerMap['type'],
        );
        try {
          await _setRemoteDescription(answer);
          onCallChanged?.call(CallModel.fromFirestore(snapshot));
        } catch (_) {
          onError?.call('Call negotiation failed.');
          unawaited(endCall());
        } finally {
          _settingRemoteDescription = false;
        }
      }
    });

    // 9. Listen for ICE candidates from receiver
    _candidatesSubscription = callDoc
        .collection('receiverCandidates')
        .snapshots()
        .listen((snapshot) {
          for (var change in snapshot.docChanges) {
            if (change.type == DocumentChangeType.added) {
              final data = change.doc.data();
              if (data != null) {
                _addRemoteCandidate(
                  RTCIceCandidate(
                    data['candidate'],
                    data['sdpMid'],
                    data['sdpMLineIndex'],
                  ),
                );
              }
            }
          }
        });

    return callDoc.id;
  }

  /// Answers an incoming call
  Future<void> answerCall({required CallModel call}) async {
    final offerSnapshot = await _callsRef
        .doc(call.id)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 6));
    final offerData = offerSnapshot.data() as Map<String, dynamic>?;
    if (offerData == null ||
        offerData['status'] != CallStatus.offering.name ||
        DateTime.now().difference(call.timestamp) >
            const Duration(seconds: 45)) {
      throw StateError('This call is no longer available.');
    }
    _currentCallId = call.id;
    final callDoc = _callsRef.doc(call.id);

    // 1. Get user media (mic + camera)
    final Map<String, dynamic> mediaConstraints = {
      'audio': true,
      'video': call.type == CallType.video
          ? {
              'facingMode': 'user',
              'mandatory': {
                'minWidth': '640',
                'minHeight': '480',
                'minFrameRate': '30',
              },
            }
          : false,
    };

    _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
    await OngoingCallService.start(video: call.type == CallType.video);
    localRenderer.srcObject = _localStream;

    // 2. Create WebRTC PeerConnection
    _peerConnection = await createPeerConnection(AppConfig.rtcIceServers, {
      'mandatory': {},
      'optional': [],
    });

    _monitorConnection();
    // 3. Attach local tracks
    for (final track in _localStream!.getTracks()) {
      await _peerConnection!.addTrack(track, _localStream!);
    }

    // 4. Handle incoming remote stream tracks
    _peerConnection?.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
        remoteRenderer.srcObject = _remoteStream;
      }
    };

    // 5. Gather ICE candidates and write to Firestore
    _peerConnection?.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null) {
        unawaited(
          callDoc
              .collection('receiverCandidates')
              .add(candidate.toMap())
              .then<void>((_) {})
              .catchError((Object error) {
                onError?.call('Call signaling connection unavailable.');
              }),
        );
      }
    };

    // 6. Set Remote Offer
    final data = offerData;
    if (data.containsKey('offer')) {
      final offerMap = data['offer'] as Map<String, dynamic>;
      await _setRemoteDescription(
        RTCSessionDescription(offerMap['sdp'], offerMap['type']),
      );
    }

    // 7. Create Answer
    final answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);

    // 8. Update call document with answer and answered status
    await callDoc
        .update({
          'answer': {'sdp': answer.sdp, 'type': answer.type},
          'status': CallStatus.answered.name,
          'answeredAt': FieldValue.serverTimestamp(),
        })
        .timeout(const Duration(seconds: 8));

    // 9. Listen for ICE candidates from caller
    _candidatesSubscription = callDoc
        .collection('callerCandidates')
        .snapshots()
        .listen((snapshot) {
          for (var change in snapshot.docChanges) {
            if (change.type == DocumentChangeType.added) {
              final candidateData = change.doc.data();
              if (candidateData != null) {
                _addRemoteCandidate(
                  RTCIceCandidate(
                    candidateData['candidate'],
                    candidateData['sdpMid'],
                    candidateData['sdpMLineIndex'],
                  ),
                );
              }
            }
          }
        });

    // 10. Listen for call termination
    _callDocSubscription = callDoc.snapshots().listen((event) {
      final updatedData = event.data() as Map<String, dynamic>?;
      if (updatedData?['status'] == CallStatus.ended.name) {
        disposeCallResources();
      }
    });
  }

  /// Rejects an incoming call
  Future<void> rejectCall(String callId) async {
    try {
      await _callsRef
          .doc(callId)
          .update({
            'status': CallStatus.rejected.name,
            'endedAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 5));
    } finally {
      if (_currentCallId == callId) await disposeCallResources();
    }
  }

  /// Release local capture immediately, even if signaling is offline.
  Future<void> endCall({int durationSeconds = 0}) async {
    final id = _currentCallId;
    await disposeCallResources();
    if (id != null) {
      try {
        await _callsRef
            .doc(id)
            .update({
              'status': CallStatus.ended.name,
              'durationSeconds': durationSeconds,
              'endedAt': FieldValue.serverTimestamp(),
            })
            .timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
  }

  /// Toggles microphone mute
  void toggleMute() {
    if (_localStream != null) {
      final audioTracks = _localStream!.getAudioTracks();
      if (audioTracks.isNotEmpty) {
        _isMuted = !_isMuted;
        audioTracks[0].enabled = !_isMuted;
      }
    }
  }

  /// Toggles camera on/off
  void toggleCamera() {
    if (_localStream != null) {
      final videoTracks = _localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        _isCameraOff = !_isCameraOff;
        videoTracks[0].enabled = !_isCameraOff;
      }
    }
  }

  /// Switches front/rear camera
  Future<void> switchCamera() async {
    if (_localStream != null) {
      final videoTracks = _localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        await Helper.switchCamera(videoTracks[0]);
      }
    }
  }

  /// Toggles speaker mode
  void toggleSpeaker() {
    _isSpeakerOn = !_isSpeakerOn;
    if (_localStream != null) {
      _localStream!.getAudioTracks().forEach((track) {
        track.enableSpeakerphone(_isSpeakerOn);
      });
    }
  }

  /// Streams incoming calls for current user
  Stream<CallModel?> listenForIncomingCalls(String currentUserEmail) {
    return _callsRef
        .where(
          'receiverEmail',
          isEqualTo: currentUserEmail.trim().toLowerCase(),
        )
        .where('status', isEqualTo: CallStatus.offering.name)
        .snapshots()
        .map((snapshot) {
          if (snapshot.docs.isEmpty) return null;
          return CallModel.fromFirestore(snapshot.docs.first);
        });
  }

  /// Streams call history for current user
  Stream<List<CallModel>> getCallHistoryStream(String currentUserEmail) {
    return _callsRef
        .orderBy('timestamp', descending: true)
        .limit(50)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => CallModel.fromFirestore(doc))
              .where(
                (call) =>
                    call.callerEmail.toLowerCase() ==
                        currentUserEmail.toLowerCase() ||
                    call.receiverEmail.toLowerCase() ==
                        currentUserEmail.toLowerCase(),
              )
              .toList();
        });
  }

  /// Cleans up RTC peer connection, media tracks, and listeners
  Future<void> disposeCallResources() {
    if (_disposingResources != null) return _disposingResources!;
    final task = _releaseResources();
    _disposingResources = task;
    return task.whenComplete(() => _disposingResources = null);
  }

  Future<void> _releaseResources() async {
    _ringTimeout?.cancel();
    _disconnectTimeout?.cancel();
    await OngoingCallService.stop();
    await _callDocSubscription?.cancel();
    await _candidatesSubscription?.cancel();
    _callDocSubscription = null;
    _candidatesSubscription = null;

    for (final track in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
      await track.stop();
    }
    await _localStream?.dispose();
    _localStream = null;

    await _remoteStream?.dispose();
    _remoteStream = null;

    localRenderer.srcObject = null;
    remoteRenderer.srcObject = null;

    await _peerConnection?.close();
    _peerConnection = null;
    _currentCallId = null;
    _disconnectTimeout?.cancel();
    _hasRemoteDescription = false;
    _pendingCandidates.clear();
    _isMuted = false;
    _isCameraOff = false;
    _isSpeakerOn = false;
    onCallChanged?.call(null);
  }

  void dispose() {
    disposeCallResources();
    localRenderer.dispose();
    remoteRenderer.dispose();
  }
}
