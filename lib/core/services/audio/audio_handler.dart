import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Sound made outside [AppAudioHandler]'s own player, such as an event's
/// video. The system's player controls work it through these.
class ExternalPlayback {
  const ExternalPlayback({
    required this.onPlay,
    required this.onPause,
    required this.onStop,
  });

  final VoidCallback onPlay;
  final VoidCallback onPause;

  /// The listener is done: stop the sound. The controls are already going.
  final VoidCallback onStop;
}

/// Generic audio handler for all audio playback with background support
class AppAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer _player;

  /// Holds the system's player controls while set; [_player] stays off them.
  ExternalPlayback? _external;

  AppAudioHandler({AudioPlayer? player}) : _player = player ?? AudioPlayer() {
    // Listen to player state changes and broadcast to the system
    _player.playbackEventStream.listen(_broadcastState);

    // Listen to player state to update playing status
    _player.playerStateStream.listen((state) {
      if (_external != null) return;
      final playing = state.playing;
      final processingState = _getProcessingState(state.processingState);

      playbackState.add(
        playbackState.value.copyWith(
          playing: playing,
          processingState: processingState,
        ),
      );
    });

    // Listen to position updates
    _player.positionStream.listen((position) {
      if (_external != null) return;
      playbackState.add(playbackState.value.copyWith(updatePosition: position));
    });

    // Listen to duration changes
    _player.durationStream.listen((duration) {
      if (_external != null) return;
      mediaItem.add(mediaItem.value?.copyWith(duration: duration));
    });
  }

  AudioProcessingState _getProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  /// Puts [source] on the system's player controls and, on Android, keeps the
  /// app running while [playing]. The last one shown has the controls.
  void showExternal(
    ExternalPlayback source, {
    required MediaItem item,
    required bool playing,
    required bool buffering,
  }) {
    _external = source;
    if (mediaItem.value != item) mediaItem.add(item);
    playbackState.add(
      PlaybackState(
        controls: [
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.stop,
        ],
        androidCompactActionIndices: const [0, 1],
        processingState: buffering
            ? AudioProcessingState.buffering
            : AudioProcessingState.ready,
        playing: playing,
      ),
    );
  }

  /// Takes [source] off the controls; nothing if another has them by now.
  void hideExternal(ExternalPlayback source) {
    if (!identical(_external, source)) return;
    _external = null;
    playbackState.add(PlaybackState());
  }

  void _broadcastState(PlaybackEvent event) {
    if (_external != null) return;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.rewind,
          if (_player.playing) MediaControl.pause else MediaControl.play,
          MediaControl.fastForward,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _getProcessingState(_player.processingState),
        playing: _player.playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
  }

  /// Initialize and load audio source
  Future<Duration?> setAudioSource({
    required String url,
    required MediaItem item,
    Map<String, String>? headers,
  }) async {
    _external = null;
    // Update the media item
    mediaItem.add(item);

    Duration? duration;
    if (url.startsWith('http://') || url.startsWith('https://')) {
      // Remote URL
      final source = AudioSource.uri(Uri.parse(url), headers: headers);
      duration = await _player.setAudioSource(source);
    } else {
      // Local asset
      duration = await _player.setAsset(url);
    }

    // Broadcast initial state
    _broadcastState(_player.playbackEvent);

    return duration;
  }

  @override
  Future<void> play() async {
    final external = _external;
    if (external != null) return external.onPlay();
    await _player.play();
  }

  @override
  Future<void> pause() async {
    final external = _external;
    if (external != null) return external.onPause();
    await _player.pause();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_external != null) return;
    await _player.seek(position);
  }

  @override
  Future<void> stop() async {
    final external = _external;
    if (external != null) {
      hideExternal(external);
      external.onStop();
      return;
    }
    await _player.stop();
    await super.stop();
  }

  /// The app was swiped away: the page making the sound is gone with it.
  @override
  Future<void> onTaskRemoved() async {
    if (_external != null) await stop();
  }

  Future<void> skipForward() async {
    if (_external != null) return;
    final newPosition = _player.position + const Duration(seconds: 10);
    final duration = _player.duration ?? Duration.zero;
    await _player.seek(newPosition < duration ? newPosition : duration);
  }

  Future<void> skipBackward() async {
    if (_external != null) return;
    final newPosition = _player.position - const Duration(seconds: 10);
    await _player.seek(
      newPosition > Duration.zero ? newPosition : Duration.zero,
    );
  }

  @override
  Future<void> fastForward() => skipForward();

  @override
  Future<void> rewind() => skipBackward();

  @override
  Future<void> setSpeed(double speed) async {
    await _player.setSpeed(speed);
    playbackState.add(playbackState.value.copyWith(speed: speed));
  }

  /// Get the audio player instance for direct access to streams
  AudioPlayer get player => _player;
}