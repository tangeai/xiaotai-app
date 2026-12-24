import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

abstract interface class VoicePreviewPlayer {
  Future<void> play(Uri sampleUri);

  Future<void> stop();

  Future<void> dispose();
}

typedef VoicePreviewPlayerFactory = VoicePreviewPlayer Function();

class JustAudioVoicePreviewPlayer implements VoicePreviewPlayer {
  JustAudioVoicePreviewPlayer({AudioPlayer? player})
    : _player = player ?? AudioPlayer();

  final AudioPlayer _player;
  var _disposed = false;

  @override
  Future<void> play(Uri sampleUri) async {
    if (_disposed) {
      return;
    }
    await _player.setUrl(sampleUri.toString());
    if (_disposed) {
      return;
    }
    await _player.play();
  }

  @override
  Future<void> stop() async {
    if (_disposed) {
      return;
    }
    await _player.stop();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _player.stop();
    await _player.dispose();
  }
}

final voicePreviewPlayerFactoryProvider = Provider<VoicePreviewPlayerFactory>((
  ref,
) {
  return JustAudioVoicePreviewPlayer.new;
});
