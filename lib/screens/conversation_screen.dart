import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../core/utils/date_formatter.dart';
import '../models/call_model.dart';
import '../models/message_model.dart';
import '../providers/auth_provider.dart';
import '../providers/call_provider.dart';
import '../providers/chat_provider.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/typing_indicator.dart';
import 'media_preview_screen.dart';
import 'voice_call_screen.dart';
import 'video_call_screen.dart';

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key});

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  ChatProvider? _chat;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _chat = context.read<ChatProvider>();
      _chat!.setConversationVisible(true);
    });
  }

  final ScrollController _scrollController = ScrollController();
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _chat?.setConversationVisible(false);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _startCall(CallType type) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    final partnerEmail = auth.partnerEmail ?? AppConfig.user2Email;

    if (user != null) {
      final callProvider = Provider.of<CallProvider>(context, listen: false);
      final started = await callProvider.startCall(
        callerId: user.uid,
        callerEmail: user.email!,
        callerName: user.email!.split('@').first,
        receiverId: 'partner_id',
        receiverEmail: partnerEmail,
        type: type,
      );
      if (!started) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(callProvider.errorMessage ?? 'Call could not start.'),
          ),
        );
        return;
      }

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => type == CallType.video
                ? const VideoCallScreen()
                : const VoiceCallScreen(),
          ),
        );
      }
    }
  }

  void _showEditDialog(MessageModel message) {
    final editController = TextEditingController(text: message.content);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Message'),
        content: TextField(
          controller: editController,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Updated message...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newText = editController.text.trim();
              try {
                if (newText.isNotEmpty && newText != message.content) {
                  await Provider.of<ChatProvider>(
                    context,
                    listen: false,
                  ).editMessage(message.id, newText);
                }
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (_) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Edit was not saved. The message may be synchronizing; retry shortly.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(MessageModel message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Message'),
        content: const Text(
          'Delete this message for everyone in the private conversation?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentRed,
            ),
            onPressed: () async {
              try {
                await Provider.of<ChatProvider>(
                  context,
                  listen: false,
                ).deleteMessage(message.id);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (_) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Message was not deleted. Retry after synchronization finishes.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final chat = Provider.of<ChatProvider>(context);
    final user = auth.currentUser;
    final partnerEmail = auth.partnerEmail ?? AppConfig.user2Email;
    final partnerName = partnerEmail.split('@').first.toUpperCase();
    final isOnline = chat.partnerUser?.isOnline ?? false;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search encrypted messages...',
                  border: InputBorder.none,
                ),
                onChanged: (val) => chat.setSearchQuery(val),
              )
            : Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: AppTheme.primaryColor.withValues(
                      alpha: 0.2,
                    ),
                    child: Text(
                      partnerName.isNotEmpty ? partnerName[0] : 'P',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          partnerName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          chat.isPartnerTyping
                              ? 'typing...'
                              : (isOnline
                                    ? 'Online'
                                    : DateFormatter.formatLastSeen(
                                        chat.partnerUser?.lastSeen,
                                      )),
                          style: TextStyle(
                            fontSize: 11,
                            color: chat.isPartnerTyping
                                ? AppTheme.primaryLight
                                : (isOnline
                                      ? AppTheme.accentGreen
                                      : (isDark
                                            ? AppTheme.darkTextSecondary
                                            : AppTheme.lightTextSecondary)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        actions: [
          if (_isSearching)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                setState(() {
                  _isSearching = false;
                  _searchController.clear();
                  chat.setSearchQuery('');
                });
              },
            )
          else ...[
            IconButton(
              icon: const Icon(Icons.search_rounded),
              tooltip: 'Search Messages',
              onPressed: () => setState(() => _isSearching = true),
            ),
            IconButton(
              icon: const Icon(Icons.call_rounded),
              tooltip: 'Voice Call',
              onPressed: () => _startCall(CallType.audio),
            ),
            IconButton(
              icon: const Icon(Icons.videocam_rounded),
              tooltip: 'Video Call',
              onPressed: () => _startCall(CallType.video),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (chat.errorMessage != null || chat.queueStatus != null)
              MaterialBanner(
                content: Text(chat.errorMessage ?? chat.queueStatus!),
                actions: [
                  TextButton(
                    onPressed: chat.retryPending,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            // Messages List View
            Expanded(
              child: chat.messages.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.lock_rounded,
                            size: 48,
                            color: isDark
                                ? AppTheme.darkTextSecondary
                                : AppTheme.lightTextSecondary,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'End-to-End Encrypted Conversation',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Messages are saved on this phone before sending.\nThe second account must be configured before delivery.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? AppTheme.darkTextSecondary
                                  : AppTheme.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      reverse: true,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: chat.messages.length + 1,
                      itemBuilder: (ctx, index) {
                        if (index == chat.messages.length) {
                          return TextButton(
                            onPressed: chat.loadEarlierMessages,
                            child: const Text('Load earlier messages'),
                          );
                        }
                        final message = chat.messages[index];
                        final isSender = message.senderId == user?.uid;

                        return ChatBubble(
                          message: message,
                          isSender: isSender,
                          onReply: (m) => chat.setReplyingMessage(m),
                          onEdit: (m) => _showEditDialog(m),
                          onDelete: (m) => _confirmDelete(m),
                          onImageTap: (url) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => MediaPreviewScreen(
                                  mediaUrl: url,
                                  title: message.fileName ?? 'Image Preview',
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),

            // Partner Typing Live Indicator
            if (chat.isPartnerTyping)
              Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 20, bottom: 4),
                child: const TypingIndicator(),
              ),

            // Modern Chat Input Bar
            ChatInputBar(
              replyingMessage: chat.replyingMessage,
              onCancelReply: () => chat.setReplyingMessage(null),
              isRecordingAudio: chat.isRecordingAudio,
              recordingDurationSeconds: chat.recordingDurationSeconds,
              isUploading: chat.isUploading,
              onTypingChanged: (typing) {
                if (user?.email != null) {
                  chat.updateTyping(user!.email!, typing);
                }
              },
              onSendText: (text) async {
                if (user != null) {
                  return chat.sendTextMessage(
                    senderId: user.uid,
                    senderEmail: user.email!,
                    receiverId: 'partner_id',
                    receiverEmail: partnerEmail,
                    content: text,
                  );
                }
                return false;
              },
              onSendFile: (File file, MessageType type) {
                if (user != null) {
                  chat.sendFileMessage(
                    senderId: user.uid,
                    senderEmail: user.email!,
                    receiverId: 'partner_id',
                    receiverEmail: partnerEmail,
                    file: file,
                    type: type,
                  );
                }
              },
              onStartAudioRecording: () => chat.startVoiceRecording(),
              onStopAndSendAudioRecording: () {
                if (user != null) {
                  chat.stopAndSendVoiceRecording(
                    senderId: user.uid,
                    senderEmail: user.email!,
                    receiverId: 'partner_id',
                    receiverEmail: partnerEmail,
                  );
                }
              },
              onCancelAudioRecording: () => chat.cancelVoiceRecording(),
            ),
          ],
        ),
      ),
    );
  }
}
