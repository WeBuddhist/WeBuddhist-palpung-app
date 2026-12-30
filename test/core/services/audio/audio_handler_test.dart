import 'package:audio_service/audio_service.dart';
import 'package:flutter_pecha/core/services/audio/audio_handler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

import 'quiet_audio_player.dart';

void main() {
  const item = MediaItem(id: 'v1', title: 'Monlam');
  late QuietAudioPlayer player;
  late AppAudioHandler handler;
  late List<String> asked;
  late ExternalPlayback source;

  setUp(() {
    player = QuietAudioPlayer();
    handler = AppAudioHandler(player: player);
    asked = [];
    source = ExternalPlayback(
      onPlay: () => asked.add('play'),
      onPause: () => asked.add('pause'),
      onStop: () => asked.add('stop'),
    );
  });

  void show() =>
      handler.showExternal(source, item: item, playing: true, buffering: false);

  test(
    'the controls work the sound that is shown, not its own player',
    () async {
      show();
      await handler.play();
      await handler.pause();
      await handler.seek(Duration.zero);
      await handler.fastForward();
      await handler.rewind();
      await handler.stop();
      expect(asked, ['play', 'pause', 'stop']);
      expect(player.calls, isEmpty);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );
    },
  );

  test('its own player does not write over what is shown', () {
    show();
    player.events.add(PlaybackEvent());
    expect(handler.playbackState.value.playing, isTrue);
    expect(handler.playbackState.value.controls, hasLength(2));
  });

  test('its own player has the controls back afterwards', () async {
    show();
    handler.hideExternal(source);
    await handler.play();
    await handler.pause();
    await handler.seek(Duration.zero);
    expect(asked, isEmpty);
    expect(player.calls, ['play', 'pause', 'seek']);
    player.events.add(PlaybackEvent());
    expect(handler.playbackState.value.controls, hasLength(4));
  });

  test(
    'swiping the app away with nothing shown leaves its player be',
    () async {
      await handler.onTaskRemoved();
      expect(player.calls, isEmpty);
    },
  );
}
