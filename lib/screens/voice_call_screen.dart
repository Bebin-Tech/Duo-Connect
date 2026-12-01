import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../core/utils/date_formatter.dart';
import '../models/call_model.dart';
import '../providers/call_provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/call_action_button.dart';

class VoiceCallScreen extends StatelessWidget {
  const VoiceCallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final callProvider = Provider.of<CallProvider>(context);
    final activeCall = callProvider.activeCall;

    if (activeCall == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (Navigator.canPop(context)) Navigator.pop(context);
      });
    }

    final callerName =
        activeCall
            ?.peerDisplayName(
              context.read<AuthProvider>().currentUser?.uid ?? '',
            )
            .toUpperCase() ??
        'PARTNER';
    final isRinging =
        activeCall?.status == CallStatus.offering ||
        activeCall?.status == CallStatus.ringing;

    return Scaffold(
      backgroundColor: const Color(0xFF0B132B),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 40),
            // Header: E2EE Call status
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.lock_rounded,
                  size: 14,
                  color: AppTheme.accentGreen,
                ),
                const SizedBox(width: 6),
                Text(
                  'End-to-End Encrypted Audio Call',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 60),

            // Partner Avatar with animated pulse
            Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [AppTheme.primaryColor, AppTheme.secondaryColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryColor.withValues(alpha: 0.3),
                    blurRadius: 30,
                    spreadRadius: 8,
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  callerName.isNotEmpty ? callerName[0] : 'P',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Caller Name
            Text(
              callerName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),

            // Duration or Ringing indicator
            Text(
              isRinging
                  ? 'Connecting / Ringing...'
                  : DateFormatter.formatCallDuration(
                      callProvider.callDurationSeconds,
                    ),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),

            const Spacer(),

            // Call Controls: Mute, Speaker, End Call
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 40),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  CallActionButton(
                    icon: callProvider.isMuted
                        ? Icons.mic_off_rounded
                        : Icons.mic_rounded,
                    label: callProvider.isMuted ? 'Muted' : 'Mute',
                    isActive: callProvider.isMuted,
                    onPressed: () => callProvider.toggleMute(),
                  ),
                  CallActionButton(
                    icon: Icons.call_end_rounded,
                    label: 'End',
                    backgroundColor: AppTheme.accentRed,
                    iconColor: Colors.white,
                    size: 64,
                    onPressed: () async {
                      await callProvider.endCall();
                      if (context.mounted && Navigator.canPop(context)) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                  CallActionButton(
                    icon: callProvider.isSpeakerOn
                        ? Icons.volume_up_rounded
                        : Icons.volume_down_rounded,
                    label: callProvider.isSpeakerOn ? 'Speaker' : 'Earpiece',
                    isActive: callProvider.isSpeakerOn,
                    onPressed: () => callProvider.toggleSpeaker(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
