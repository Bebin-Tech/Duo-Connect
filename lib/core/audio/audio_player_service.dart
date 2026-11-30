import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import '../../services/storage_service.dart';

class AudioPlayerService {
  final AudioPlayer _player = AudioPlayer();
  String? _currentlyPlayingId;

  String? get currentlyPlayingId => _currentlyPlayingId;
  AudioPlayer get player => _player;

  Stream<PlayerState> get onPlayerStateChanged => _player.onPlayerStateChanged;
  Stream<Duration> get onDurationChanged => _player.onDurationChanged;
  Stream<Duration> get onPositionChanged => _player.onPositionChanged;
  Stream<void> get onPlayerComplete => _player.onPlayerComplete;

  Future<void> playVoiceNote({
    required String id,
    required String urlOrPath,
    bool isLocal = false,
  }) async {
    if (_currentlyPlayingId == id) {
      if (_player.state == PlayerState.playing) {
        await _player.pause();
      } else {
        await _player.resume();
      }
      return;
    }

    await _player.stop();
    _currentlyPlayingId = id;

    if (urlOrPath.startsWith('dcenc:')) {
      final file = await StorageService().downloadFile(
        fileUrl: urlOrPath,
        fileName: 'voice-note.m4a',
      );
      if (file == null) {
        throw StateError('Voice note could not be downloaded or decrypted.');
      }
      urlOrPath = file.path;
      isLocal = true;
    }
    final Source source = isLocal
        ? DeviceFileSource(urlOrPath)
        : UrlSource(urlOrPath);

    await _player.play(source);
  }

  Future<void> pause() async {
    await _player.pause();
  }

  Future<void> stop() async {
    await _player.stop();
    _currentlyPlayingId = null;
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  void dispose() {
    _player.dispose();
  }
}
