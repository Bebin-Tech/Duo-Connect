import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mime/mime.dart';
import '../models/message_model.dart';
import '../models/user_model.dart';
import '../services/chat_service.dart';
import '../services/presence_service.dart';
import '../services/notification_service.dart';
import '../core/audio/audio_recorder_service.dart';
import '../core/crypto/encryption_service.dart';

class ChatProvider with ChangeNotifier {
  final ChatService _chatService = ChatService();
  final PresenceService _presenceService = PresenceService();
  final AudioRecorderService _audioRecorder = AudioRecorderService();

  List<MessageModel> _messages = [];
  List<MessageModel> _filteredMessages = [];
  bool _isLoading = false;
  String _searchQuery = '';
  MessageModel? _replyingMessage;

  // Partner status
  UserModel? _partnerUser;
  bool _isPartnerTyping = false;
  int _unreadCount = 0;

  // Audio Recording State
  bool _isRecordingAudio = false;
  int _recordingDurationSeconds = 0;
  Timer? _recordingTimer;

  // File Upload State
  double _uploadProgress = 0.0;
  bool _isUploading = false;

  // Subscriptions
  StreamSubscription? _messagesSub;
  StreamSubscription? _presenceSub;
  StreamSubscription? _typingSub;
  StreamSubscription? _unreadSub;
  StreamSubscription? _outboxSub;
  StreamSubscription? _keySub;
  String? _currentUserId;
  String? _currentUserEmail;
  String? _errorMessage;
  bool _conversationVisible = false;
  bool _foreground = true;
  bool _acknowledging = false;
  bool _disposed = false;
  int _messageLimit = 100;

  String? get errorMessage => _errorMessage;
  int get pendingCount => _chatService.pendingCount;
  String? get queueStatus => _chatService.queueStatus;
  Future<void> retryPending() => _chatService.retryPending();

  List<MessageModel> get _allMessages {
    final map = {for (final m in _chatService.pendingMessages) m.id: m};
    for (final m in _messages) {
      map[m.id] = m;
    }
    final result = map.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void setConversationVisible(bool visible) {
    _conversationVisible = visible;
    NotificationService().setConversationVisible(visible && _foreground);
    if (visible) unawaited(_acknowledge());
  }

  void setForeground(bool value) {
    _foreground = value;
    NotificationService().setConversationVisible(_conversationVisible && value);
    if (value) {
      unawaited(retryPending());
      unawaited(_acknowledge());
    }
  }

  Future<void> _acknowledge() async {
    if (_acknowledging || !_foreground || _currentUserId == null) return;
    _acknowledging = true;
    try {
      if (_conversationVisible) {
        await _chatService.markMessagesAsRead(
          currentUserId: _currentUserId!,
          currentUserEmail: _currentUserEmail!,
        );
      } else {
        await _chatService.markMessagesAsDelivered(
          currentUserId: _currentUserId!,
        );
      }
    } finally {
      _acknowledging = false;
    }
  }

  void _listenMessages() {
    _messagesSub?.cancel();
    _messagesSub = _chatService
        .getMessagesStream(limit: _messageLimit)
        .listen(
          (msgs) {
            _messages = msgs;
            _filterMessages();
            _isLoading = false;
            _errorMessage = null;
            _notify();
            unawaited(_acknowledge());
          },
          onError: (Object error) {
            _isLoading = false;
            _errorMessage =
                'Chat connection unavailable. Saved messages remain on this phone.';
            _notify();
          },
        );
  }

  void loadEarlierMessages() {
    _messageLimit += 100;
    _listenMessages();
  }

  List<MessageModel> get messages =>
      _searchQuery.trim().isEmpty ? _allMessages : _filteredMessages;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;
  MessageModel? get replyingMessage => _replyingMessage;
  UserModel? get partnerUser => _partnerUser;
  bool get isPartnerTyping => _isPartnerTyping;
  int get unreadCount => _unreadCount;
  bool get isRecordingAudio => _isRecordingAudio;
  int get recordingDurationSeconds => _recordingDurationSeconds;
  double get uploadProgress =>
      _chatService.isUploading ? _chatService.uploadProgress : _uploadProgress;
  bool get isUploading => _isUploading || _chatService.isUploading;

  void clearSession() {
    _messagesSub?.cancel();
    _presenceSub?.cancel();
    _typingSub?.cancel();
    _unreadSub?.cancel();
    _outboxSub?.cancel();
    _keySub?.cancel();
    _messages = [];
    _filteredMessages = [];
    _replyingMessage = null;
    _partnerUser = null;
    _unreadCount = 0;
    _searchQuery = '';
    _currentUserId = null;
    _currentUserEmail = null;
    _conversationVisible = false;
    _chatService.stopSession();
    _notify();
  }

  void initializeChat({
    required String currentUserId,
    required String currentUserEmail,
    required String partnerEmail,
  }) {
    _messagesSub?.cancel();
    _presenceSub?.cancel();
    _typingSub?.cancel();
    _unreadSub?.cancel();

    _isLoading = true;
    _notify();

    _currentUserId = currentUserId;
    _currentUserEmail = currentUserEmail;
    _keySub?.cancel();
    _keySub = EncryptionService().changes.listen((_) {
      if (_currentUserId != null) _listenMessages();
    });
    _outboxSub?.cancel();
    _outboxSub = _chatService.changes.listen((_) {
      _filterMessages();
      _notify();
    });
    unawaited(
      _chatService.startSession(currentUserId).catchError((Object error) {
        _errorMessage = 'Could not open saved messages: $error';
        _notify();
      }),
    );
    _listenMessages();

    // 2. Partner Presence Stream
    _presenceSub = _presenceService
        .getPartnerPresenceStream(partnerEmail)
        .listen(
          (user) {
            _partnerUser = user;
            _notify();
          },
          onError: (Object error) {
            _partnerUser = null;
            _notify();
          },
        );

    // 3. Partner Typing Stream
    _typingSub = _presenceService
        .getPartnerTypingStream(partnerEmail)
        .listen(
          (typing) {
            _isPartnerTyping = typing;
            _notify();
          },
          onError: (Object error) {
            _isPartnerTyping = false;
            _notify();
          },
        );

    // 4. Unread Messages Counter
    _unreadSub = _chatService
        .getUnreadCountStream(currentUserEmail)
        .listen(
          (count) {
            _unreadCount = count;
            _notify();
          },
          onError: (Object error) {
            _errorMessage =
                'Unread count unavailable. Your saved messages are preserved.';
            _notify();
          },
        );
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    _filterMessages();
    _notify();
  }

  void _filterMessages() {
    if (_searchQuery.trim().isEmpty) {
      _filteredMessages = [];
    } else {
      final q = _searchQuery.toLowerCase();
      _filteredMessages = _allMessages.where((m) {
        return m.content.toLowerCase().contains(q) ||
            (m.fileName?.toLowerCase().contains(q) ?? false);
      }).toList();
    }
  }

  void setReplyingMessage(MessageModel? message) {
    _replyingMessage = message;
    _notify();
  }

  void updateTyping(String userEmail, bool isTyping) {
    _presenceService.setTypingStatus(userEmail: userEmail, isTyping: isTyping);
  }

  /// Sends text message
  Future<bool> sendTextMessage({
    required String senderId,
    required String senderEmail,
    required String receiverId,
    required String receiverEmail,
    required String content,
  }) async {
    if (content.trim().isEmpty) return false;
    final reply = _replyingMessage;
    try {
      await _chatService.sendMessage(
        senderId: senderId,
        senderEmail: senderEmail,
        receiverId: receiverId,
        receiverEmail: receiverEmail,
        content: content.trim(),
        type: MessageType.text,
        replyToMessageId: reply?.id,
        replyToContent: reply?.content,
        replyToSender: reply?.senderEmail,
      );
      _replyingMessage = null;
      _errorMessage = null;
      _notify();
      return true;
    } catch (error) {
      _errorMessage = 'Message was not saved: $error';
      _notify();
      return false;
    }
  }

  /// Sends media or document file
  Future<void> sendFileMessage({
    required String senderId,
    required String senderEmail,
    required String receiverId,
    required String receiverEmail,
    required File file,
    required MessageType type,
    String? caption,
  }) async {
    _isUploading = true;
    _uploadProgress = 0;
    _notify();
    try {
      final reply = _replyingMessage;
      await _chatService.sendMessage(
        senderId: senderId,
        senderEmail: senderEmail,
        receiverId: receiverId,
        receiverEmail: receiverEmail,
        content: caption?.trim().isNotEmpty == true
            ? caption!.trim()
            : file.path.split(Platform.pathSeparator).last,
        type: type,
        localFile: file,
        fileName: file.path.split(Platform.pathSeparator).last,
        fileSize: await file.length(),
        fileMimeType: lookupMimeType(file.path) ?? 'application/octet-stream',
        replyToMessageId: reply?.id,
        replyToContent: reply?.content,
        replyToSender: reply?.senderEmail,
      );
      _replyingMessage = null;
      _errorMessage = null;
    } catch (error) {
      _errorMessage = 'File was not saved: $error';
    } finally {
      _isUploading = false;
      _notify();
    }
  }

  /// Starts voice recording
  Future<bool> startVoiceRecording() async {
    final path = await _audioRecorder.startRecording();
    if (path != null) {
      _isRecordingAudio = true;
      _recordingDurationSeconds = 0;
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        _recordingDurationSeconds++;
        _notify();
      });
      _notify();
      return true;
    }
    return false;
  }

  /// Stops voice recording and sends the voice note
  Future<void> stopAndSendVoiceRecording({
    required String senderId,
    required String senderEmail,
    required String receiverId,
    required String receiverEmail,
  }) async {
    _recordingTimer?.cancel();
    final duration = _recordingDurationSeconds;
    final path = await _audioRecorder.stopRecording();
    _isRecordingAudio = false;
    _recordingDurationSeconds = 0;
    _notify();

    if (path != null) {
      final file = File(path);
      if (await file.exists()) {
        try {
          await _chatService.sendMessage(
            senderId: senderId,
            senderEmail: senderEmail,
            receiverId: receiverId,
            receiverEmail: receiverEmail,
            content: 'Voice message ($duration s)',
            type: MessageType.audio,
            localFile: file,
            fileName: 'Voice Note.m4a',
            fileSize: await file.length(),
            fileMimeType: 'audio/mp4',
            audioDurationSeconds: duration,
          );
        } catch (error) {
          _errorMessage = 'Recording was not saved: $error';
          _notify();
        }
      }
    }
  }

  /// Cancels voice recording
  Future<void> cancelVoiceRecording() async {
    _recordingTimer?.cancel();
    await _audioRecorder.cancelRecording();
    _isRecordingAudio = false;
    _recordingDurationSeconds = 0;
    _notify();
  }

  /// Edits message
  Future<void> editMessage(String messageId, String newText) async {
    await _chatService.editMessage(messageId: messageId, newContent: newText);
  }

  /// Deletes message
  Future<void> deleteMessage(String messageId) async {
    await _chatService.deleteMessage(messageId: messageId);
  }

  @override
  void dispose() {
    _disposed = true;
    _keySub?.cancel();
    _outboxSub?.cancel();
    _messagesSub?.cancel();
    _presenceSub?.cancel();
    _typingSub?.cancel();
    _unreadSub?.cancel();
    _recordingTimer?.cancel();
    _audioRecorder.dispose();
    super.dispose();
  }
}
