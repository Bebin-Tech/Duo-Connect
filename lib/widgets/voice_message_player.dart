import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import '../core/audio/audio_player_service.dart';

class VoiceMessagePlayer extends StatefulWidget {
  final String messageId;
  final String audioUrl;
  final int durationSeconds;
  final bool isSender;

  const VoiceMessagePlayer({
    super.key,
    required this.messageId,
    required this.audioUrl,
    required this.durationSeconds,
    required this.isSender,
  });

  @override
  State<VoiceMessagePlayer> createState() => _VoiceMessagePlayerState();
}

class _VoiceMessagePlayerState extends State<VoiceMessagePlayer> {
  final AudioPlayerService _playerService = AudioPlayerService();
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _totalDuration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _totalDuration = Duration(seconds: widget.durationSeconds);

    _playerService.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _isPlaying =
              state == PlayerState.playing &&
              _playerService.currentlyPlayingId == widget.messageId;
        });
      }
    });

    _playerService.onPositionChanged.listen((pos) {
      if (mounted && _playerService.currentlyPlayingId == widget.messageId) {
        setState(() {
          _position = pos;
        });
      }
    });

    _playerService.onDurationChanged.listen((dur) {
      if (mounted && _playerService.currentlyPlayingId == widget.messageId) {
        setState(() {
          _totalDuration = dur;
        });
      }
    });

    _playerService.onPlayerComplete.listen((_) {
      if (mounted && _playerService.currentlyPlayingId == widget.messageId) {
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
        });
      }
    });
  }

  Future<void> _togglePlay() async {
    try {
      await _playerService.playVoiceNote(
        id: widget.messageId,
        urlOrPath: widget.audioUrl,
        isLocal: !widget.audioUrl.startsWith('http'),
      );
    } catch (_) {
      await _playerService.stop();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Voice note could not be played. Check your connection and retry.',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _playerService.dispose();
    super.dispose();
  }

  String _formatTime(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final progress = _totalDuration.inMilliseconds > 0
        ? (_position.inMilliseconds / _totalDuration.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : 0.0;

    final primaryColor = widget.isSender
        ? Colors.white
        : Theme.of(context).primaryColor;
    final secondaryColor = widget.isSender ? Colors.white70 : Colors.grey;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: widget.isSender
            ? Colors.white.withValues(alpha: 0.15)
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(
              _isPlaying
                  ? Icons.pause_circle_filled_rounded
                  : Icons.play_circle_fill_rounded,
              color: primaryColor,
              size: 38,
            ),
            onPressed: _togglePlay,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3.5,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
                    activeTrackColor: primaryColor,
                    inactiveTrackColor: secondaryColor.withValues(alpha: 0.3),
                    thumbColor: primaryColor,
                  ),
                  child: Slider(
                    value: progress,
                    onChanged: (val) {
                      final seekMs = (val * _totalDuration.inMilliseconds)
                          .toInt();
                      _playerService.seek(Duration(milliseconds: seekMs));
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatTime(_position),
                        style: TextStyle(color: secondaryColor, fontSize: 11),
                      ),
                      Text(
                        _formatTime(_totalDuration),
                        style: TextStyle(color: secondaryColor, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
