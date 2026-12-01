import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../core/utils/date_formatter.dart';
import '../models/call_model.dart';
import '../providers/call_provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/call_action_button.dart';

class VideoCallScreen extends StatelessWidget {
  const VideoCallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final callProvider = Provider.of<CallProvider>(context);
    final activeCall = callProvider.activeCall;

    if (activeCall == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (Navigator.canPop(context)) Navigator.pop(context);
      });
    }

    final isConnecting =
        activeCall?.status == CallStatus.offering ||
        activeCall?.status == CallStatus.ringing;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 1. Remote Video Stream (Fullscreen)
          Positioned.fill(
            child: activeCall?.status == CallStatus.answered
                ? RTCVideoView(
                    callProvider.remoteRenderer,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  )
                : Container(
                    color: const Color(0xFF0F172A),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 100,
                            height: 100,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  AppTheme.primaryColor,
                                  AppTheme.secondaryColor,
                                ],
                              ),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.videocam_rounded,
                                size: 48,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            activeCall
                                    ?.peerDisplayName(
                                      context
                                              .read<AuthProvider>()
                                              .currentUser
                                              ?.uid ??
                                          '',
                                    )
                                    .toUpperCase() ??
                                'PARTNER',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Connecting Video Stream...',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),

          // 2. Floating Local Video Preview (Picture in Picture)
          Positioned(
            top: 50,
            right: 18,
            child: Container(
              width: 110,
              height: 160,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white30, width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black54,
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: callProvider.isCameraOff
                  ? Container(
                      color: Colors.black87,
                      child: const Center(
                        child: Icon(
                          Icons.videocam_off_rounded,
                          color: Colors.white,
                        ),
                      ),
                    )
                  : RTCVideoView(
                      callProvider.localRenderer,
                      mirror: true,
                      objectFit:
                          RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                    ),
            ),
          ),

          // 3. Top Call Info Header
          Positioned(
            top: 50,
            left: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lock_rounded,
                    size: 14,
                    color: AppTheme.accentGreen,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isConnecting
                        ? 'Connecting...'
                        : DateFormatter.formatCallDuration(
                            callProvider.callDurationSeconds,
                          ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 4. Bottom Controls Overlay
          Positioned(
            bottom: 36,
            left: 0,
            right: 0,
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
                  icon: Icons.flip_camera_ios_rounded,
                  label: 'Flip',
                  onPressed: () => callProvider.switchCamera(),
                ),
                CallActionButton(
                  icon: callProvider.isCameraOff
                      ? Icons.videocam_off_rounded
                      : Icons.videocam_rounded,
                  label: callProvider.isCameraOff ? 'Camera Off' : 'Camera',
                  isActive: callProvider.isCameraOff,
                  onPressed: () => callProvider.toggleCamera(),
                ),
                CallActionButton(
                  icon: Icons.call_end_rounded,
                  label: 'End',
                  backgroundColor: AppTheme.accentRed,
                  iconColor: Colors.white,
                  size: 60,
                  onPressed: () async {
                    await callProvider.endCall();
                    if (context.mounted && Navigator.canPop(context)) {
                      Navigator.pop(context);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
