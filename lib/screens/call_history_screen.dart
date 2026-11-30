import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../config/app_theme.dart';
import '../core/utils/date_formatter.dart';
import '../models/call_model.dart';
import '../providers/auth_provider.dart';
import '../providers/call_provider.dart';
import 'voice_call_screen.dart';
import 'video_call_screen.dart';

class CallHistoryScreen extends StatelessWidget {
  const CallHistoryScreen({super.key});

  void _callBack(BuildContext context, CallType type) async {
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
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(callProvider.errorMessage ?? 'Call could not start.'),
          ),
        );
        return;
      }

      if (context.mounted) {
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
    final callProvider = Provider.of<CallProvider>(context);
    final userEmail = auth.currentUser?.email ?? '';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Call History')),
      body: StreamBuilder<List<CallModel>>(
        stream: callProvider.getCallHistory(userEmail),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final calls = snapshot.data ?? [];

          if (calls.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.phone_missed_rounded,
                    size: 48,
                    color: isDark
                        ? AppTheme.darkTextSecondary
                        : AppTheme.lightTextSecondary,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No calls yet',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Your private voice and video call logs will appear here.',
                    style: TextStyle(
                      color: isDark
                          ? AppTheme.darkTextSecondary
                          : AppTheme.lightTextSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: calls.length,
            separatorBuilder: (ctx, i) => const Divider(),
            itemBuilder: (ctx, index) {
              final call = calls[index];
              final isOutgoing =
                  call.callerEmail.toLowerCase() == userEmail.toLowerCase();
              final isMissed =
                  call.status == CallStatus.missed ||
                  call.status == CallStatus.rejected;
              final isVideo = call.type == CallType.video;

              IconData directionIcon;
              Color directionColor;

              if (isOutgoing) {
                directionIcon = Icons.call_made_rounded;
                directionColor = AppTheme.primaryColor;
              } else if (isMissed) {
                directionIcon = Icons.call_missed_rounded;
                directionColor = AppTheme.accentRed;
              } else {
                directionIcon = Icons.call_received_rounded;
                directionColor = AppTheme.accentGreen;
              }

              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                leading: CircleAvatar(
                  backgroundColor: directionColor.withValues(alpha: 0.15),
                  child: Icon(
                    isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                    color: directionColor,
                  ),
                ),
                title: Text(
                  call.callerName.toUpperCase(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isMissed && !isOutgoing ? AppTheme.accentRed : null,
                  ),
                ),
                subtitle: Row(
                  children: [
                    Icon(directionIcon, size: 14, color: directionColor),
                    const SizedBox(width: 4),
                    Text(
                      DateFormatter.formatChatDate(call.timestamp),
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (call.durationSeconds > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        '(${DateFormatter.formatCallDuration(call.durationSeconds)})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ],
                ),
                trailing: IconButton(
                  icon: Icon(
                    isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                    color: AppTheme.primaryColor,
                  ),
                  onPressed: () => _callBack(context, call.type),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
