import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../config/routes.dart';
import '../core/utils/date_formatter.dart';
import '../models/call_model.dart';
import '../providers/auth_provider.dart';
import '../providers/call_provider.dart';
import '../providers/chat_provider.dart';
import '../widgets/incoming_call_overlay.dart';
import '../services/notification_service.dart';
import '../core/crypto/encryption_service.dart';
import 'conversation_screen.dart';
import 'voice_call_screen.dart';
import 'video_call_screen.dart';

class MainChatScreen extends StatefulWidget {
  const MainChatScreen({super.key});

  @override
  State<MainChatScreen> createState() => _MainChatScreenState();
}

class _MainChatScreenState extends State<MainChatScreen>
    with WidgetsBindingObserver {
  String? _incomingDialogId;
  BuildContext? _incomingDialogContext;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Initialize Chat & Call Listeners
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      NotificationService().setNavigationReady(true);
      NotificationService().deliverPending();
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final user = auth.currentUser;
      final partnerEmail = auth.partnerEmail ?? AppConfig.user2Email;

      if (user != null) {
        Provider.of<ChatProvider>(context, listen: false).initializeChat(
          currentUserId: user.uid,
          currentUserEmail: user.email!,
          partnerEmail: partnerEmail,
        );

        Provider.of<CallProvider>(
          context,
          listen: false,
        ).listenForIncomingCalls(user.email!);
      }
    });
  }

  @override
  void dispose() {
    NotificationService().setNavigationReady(false);
    WidgetsBinding.instance.removeObserver(this);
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

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final chat = Provider.of<ChatProvider>(context);
    final callProvider = Provider.of<CallProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final partnerEmail = auth.partnerEmail ?? AppConfig.user2Email;
    final partnerName = partnerEmail.split('@').first.toUpperCase();

    final isOnline = chat.partnerUser?.isOnline ?? false;
    final isTyping = chat.isPartnerTyping;
    final lastSeen = chat.partnerUser?.lastSeen;

    // Incoming Call Modal Detection
    if (callProvider.incomingCall == null && _incomingDialogContext != null) {
      final dialog = _incomingDialogContext;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (dialog != null &&
            dialog.mounted &&
            ModalRoute.of(dialog)?.isCurrent == true) {
          Navigator.pop(dialog);
        }
      });
    }
    if (callProvider.incomingCall != null && _incomingDialogId == null) {
      final incoming = callProvider.incomingCall!;
      _incomingDialogId = incoming.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || callProvider.incomingCall?.id != incoming.id) {
          _incomingDialogId = null;
          return;
        }
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) {
            _incomingDialogContext = ctx;
            return IncomingCallDialog(
              call: incoming,
              onAccept: () async {
                Navigator.pop(ctx);
                final answered = await callProvider.answerCall(incoming);
                if (!answered) return;
                if (context.mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => incoming.type == CallType.video
                          ? const VideoCallScreen()
                          : const VoiceCallScreen(),
                    ),
                  );
                }
              },
              onReject: () async {
                Navigator.pop(ctx);
                await callProvider.rejectCall(incoming);
              },
            );
          },
        ).whenComplete(() {
          _incomingDialogId = null;
          _incomingDialogContext = null;
          if (mounted) setState(() {});
        });
      });
    }

    final lastMessage = chat.messages.isNotEmpty ? chat.messages.first : null;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [AppTheme.primaryColor, AppTheme.secondaryColor],
                ),
              ),
              child: const Icon(
                Icons.shield_rounded,
                size: 20,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'DuoConnect',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.phone_rounded),
            tooltip: 'Call History',
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.callHistory),
          ),
          IconButton(
            icon: const Icon(Icons.folder_shared_rounded),
            tooltip: 'Files & Media',
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.fileSharing),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (val) {
              if (val == 'profile') {
                Navigator.pushNamed(context, AppRoutes.profile);
              }
              if (val == 'settings') {
                Navigator.pushNamed(context, AppRoutes.settings);
              }
              if (val == 'privacy') {
                Navigator.pushNamed(context, AppRoutes.privacySecurity);
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'profile',
                child: Row(
                  children: [
                    Icon(Icons.person_outline_rounded, size: 20),
                    SizedBox(width: 12),
                    Text('My Profile'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'privacy',
                child: Row(
                  children: [
                    Icon(Icons.security_rounded, size: 20),
                    SizedBox(width: 12),
                    Text('Privacy & Security'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    Icon(Icons.settings_outlined, size: 20),
                    SizedBox(width: 12),
                    Text('Settings'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            if (callProvider.errorMessage != null)
              MaterialBanner(
                content: Text(callProvider.errorMessage!),
                actions: [
                  TextButton(
                    onPressed: callProvider.clearError,
                    child: const Text('Dismiss'),
                  ),
                ],
              ),
            if (chat.queueStatus != null)
              MaterialBanner(
                content: Text(chat.queueStatus!),
                actions: [
                  TextButton(
                    onPressed: chat.retryPending,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            // Security Status Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? AppTheme.darkSurface
                    : AppTheme.lightSurfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? AppTheme.darkCardBorder
                      : AppTheme.lightCardBorder,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lock_rounded,
                    size: 18,
                    color: AppTheme.accentGreen,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StreamBuilder<void>(
                      stream: EncryptionService().changes,
                      builder: (context, snapshot) => Text(
                        EncryptionService().isInitialized
                            ? 'Message encryption ready. Compare safety numbers.'
                            : 'Waiting for partner secure setup.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppTheme.darkTextSecondary
                              : AppTheme.lightTextSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Quick Call Actions
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.call_rounded, size: 20),
                    label: const Text('Voice Call'),
                    onPressed: () => _startCall(CallType.audio),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.secondaryColor,
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.videocam_rounded, size: 20),
                    label: const Text('Video Call'),
                    onPressed: () => _startCall(CallType.video),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Partner Chat Card
            const Text(
              'Exclusive Conversation',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),

            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ConversationScreen()),
                );
              },
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.darkSurface : AppTheme.lightSurface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark
                        ? AppTheme.darkCardBorder
                        : AppTheme.lightCardBorder,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // Avatar with Online Badge
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: AppTheme.primaryColor.withValues(
                            alpha: 0.2,
                          ),
                          child: Text(
                            partnerName.isNotEmpty ? partnerName[0] : 'P',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: isOnline
                                  ? AppTheme.accentGreen
                                  : Colors.grey,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark
                                    ? AppTheme.darkSurface
                                    : Colors.white,
                                width: 2.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),

                    // Info: Name & Last Message
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                partnerName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              if (lastMessage != null)
                                Text(
                                  DateFormatter.formatChatDate(
                                    lastMessage.timestamp,
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? AppTheme.darkTextSecondary
                                        : AppTheme.lightTextSecondary,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  isTyping
                                      ? 'typing...'
                                      : (lastMessage?.content.isNotEmpty == true
                                            ? lastMessage!.content
                                            : (isOnline
                                                  ? 'Online now'
                                                  : DateFormatter.formatLastSeen(
                                                      lastSeen,
                                                    ))),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isTyping
                                        ? AppTheme.primaryLight
                                        : (isDark
                                              ? AppTheme.darkTextSecondary
                                              : AppTheme.lightTextSecondary),
                                    fontStyle: isTyping
                                        ? FontStyle.italic
                                        : null,
                                  ),
                                ),
                              ),
                              if (chat.unreadCount > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: const BoxDecoration(
                                    color: AppTheme.primaryColor,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${chat.unreadCount}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
