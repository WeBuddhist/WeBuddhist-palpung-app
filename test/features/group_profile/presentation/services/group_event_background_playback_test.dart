// The device types have no stable twin in audio_session.
// ignore_for_file: experimental_member_use

import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/services/audio/audio_handler.dart';
import 'package:flutter_pecha/features/group_profile/presentation/services/group_event_background_playback.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../../core/services/audio/quiet_audio_player.dart';

void main() {
  late AppAudioHandler handler;
  late StreamController<void> headphonesGone;
  late List<String> asked;
  late GroupEventBackgroundPlayback playback;

  GroupEventBackgroundPlayback create() => GroupEventBackgroundPlayback(
    handler: () => handler,
    onPlay: () => asked.add('play'),
    onPause: () => asked.add('pause'),
    headphonesGone: () => headphonesGone.stream,
  );

  void update(
    PlayerState state, {
    bool muted = false,
    String videoId = 'v1',
    GroupEventBackgroundPlayback? on,
  }) => (on ?? playback).update(
    videoId: videoId,
    title: 'Monlam',
    spaceName: 'Sakya',
    state: state,
    muted: muted,
  );

  PlaybackState shown() => handler.playbackState.value;
  bool isShown() => shown().processingState != AudioProcessingState.idle;

  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
    for (final state in states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  const toBackground = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const toForeground = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  // A widget test, for its fake clock and app lifecycle.
  void test(String name, FutureOr<void> Function(WidgetTester tester) body) {
    testWidgets(name, (tester) async {
      handler = AppAudioHandler(player: QuietAudioPlayer());
      headphonesGone = StreamController.broadcast();
      asked = [];
      playback = create();
      lifecycle(tester, const [AppLifecycleState.resumed]);
      await body(tester);
      playback.dispose();
      lifecycle(tester, const [AppLifecycleState.resumed]);
    });
  }

  test('shows the event once its sound starts, not before', (tester) {
    update(PlayerState.unStarted);
    update(PlayerState.buffering);
    expect(isShown(), isFalse);

    update(PlayerState.playing);
    expect(shown().playing, isTrue);
    expect(shown().processingState, AudioProcessingState.ready);
    expect(shown().controls, [MediaControl.pause, MediaControl.stop]);
    final item = handler.mediaItem.value!;
    expect(item.title, 'Monlam');
    expect(item.artist, 'Sakya');
    expect('${item.artUri}', 'https://img.youtube.com/vi/v1/hqdefault.jpg');
  });

  test('pauses and plays from the controls', (tester) async {
    update(PlayerState.playing);
    await handler.pause();
    expect(asked, ['pause']);
    expect(shown().playing, isFalse);
    update(PlayerState.paused);
    expect(shown().controls, [MediaControl.play, MediaControl.stop]);

    await handler.play();
    expect(asked, ['pause', 'play']);
    // At once, as Android only allows it right after the tap.
    expect(shown().playing, isTrue);
    expect(shown().processingState, AudioProcessingState.buffering);
    update(PlayerState.playing);
    expect(shown().processingState, AudioProcessingState.ready);
  });

  test('a rebuild before the player answers does not undo a pause', (
    tester,
  ) async {
    update(PlayerState.playing);
    await handler.pause();
    update(PlayerState.playing);
    expect(shown().playing, isFalse);
  });

  test('stop ends it, until it is played again in the app', (tester) async {
    update(PlayerState.playing);
    await handler.stop();
    expect(asked, ['pause']);
    expect(isShown(), isFalse);
    update(PlayerState.playing);
    update(PlayerState.paused);
    expect(isShown(), isFalse);
    update(PlayerState.playing);
    expect(isShown(), isTrue);
  });

  test('a phone call in the background keeps the service', (tester) {
    update(PlayerState.playing);
    lifecycle(tester, toBackground);
    update(PlayerState.paused);
    expect(shown().playing, isTrue);
    expect(shown().processingState, AudioProcessingState.buffering);

    update(PlayerState.playing);
    expect(shown().processingState, AudioProcessingState.ready);
    expect(asked, isEmpty);
  });

  test('still interrupted on return, it shows as paused', (tester) {
    update(PlayerState.playing);
    lifecycle(tester, toBackground);
    update(PlayerState.paused);
    lifecycle(tester, toForeground);
    expect(shown().playing, isFalse);
  });

  test('paused in the app, it stays so in the background', (tester) {
    update(PlayerState.playing);
    update(PlayerState.paused);
    lifecycle(tester, toBackground);
    // The page refreshes the event every so often.
    update(PlayerState.paused);
    expect(shown().playing, isFalse);
    expect(shown().controls, [MediaControl.play, MediaControl.stop]);
  });

  test('the listener can pause during an interruption', (tester) async {
    update(PlayerState.playing);
    lifecycle(tester, toBackground);
    update(PlayerState.paused);
    await handler.pause();
    expect(shown().playing, isFalse);
  });

  test('paused for long, the controls go away', (tester) async {
    update(PlayerState.playing);
    lifecycle(tester, toBackground);
    update(PlayerState.paused);
    await tester.pump(const Duration(minutes: 9));
    expect(isShown(), isTrue);
    await tester.pump(const Duration(minutes: 2));
    expect(isShown(), isFalse);
  });

  test('playing for hours keeps them', (tester) async {
    update(PlayerState.playing);
    update(PlayerState.paused);
    update(PlayerState.playing);
    await tester.pump(const Duration(hours: 3));
    expect(isShown(), isTrue);
  });

  test('a stream that never comes back lets the phone rest', (tester) async {
    update(PlayerState.playing);
    update(PlayerState.buffering);
    expect(shown().playing, isTrue);
    await tester.pump(const Duration(minutes: 11));
    expect(isShown(), isFalse);
  });

  test('unplugging the headphones pauses', (tester) async {
    update(PlayerState.playing);
    headphonesGone.add(null);
    await tester.pump();
    expect(asked, ['pause']);
    expect(shown().playing, isFalse);
  });

  test('the end of the stream ends it', (tester) {
    update(PlayerState.playing);
    update(PlayerState.ended);
    expect(isShown(), isFalse);
  });

  test('silent in the hall, it has no controls until unmuted', (tester) {
    update(PlayerState.playing, muted: true);
    expect(isShown(), isFalse);
    update(PlayerState.playing);
    expect(isShown(), isTrue);
    update(PlayerState.playing, muted: true);
    expect(isShown(), isFalse);
  });

  test('another language keeps the controls while it loads', (tester) {
    update(PlayerState.playing);
    update(PlayerState.unStarted, videoId: 'v2');
    expect(shown().playing, isTrue);
    expect(handler.mediaItem.value!.id, 'v2');
  });

  test('leaving the event, or the app going, ends it', (tester) async {
    update(PlayerState.playing);
    playback.dispose();
    expect(isShown(), isFalse);

    playback = create();
    update(PlayerState.playing);
    await handler.onTaskRemoved();
    expect(isShown(), isFalse);
    expect(asked, ['pause']);

    playback.dispose();
    playback = create();
    update(PlayerState.playing);
    lifecycle(tester, [...toBackground, AppLifecycleState.detached]);
    expect(isShown(), isFalse);
  });

  test('an event left behind does not take the next one down', (tester) {
    final next = create();
    update(PlayerState.playing);
    update(PlayerState.playing, videoId: 'v2', on: next);
    playback.dispose();
    expect(isShown(), isTrue);
    expect(handler.mediaItem.value!.id, 'v2');
    next.dispose();
    expect(isShown(), isFalse);
    playback = create();
  });

  test('without the service, the player just plays', (tester) {
    final bare = GroupEventBackgroundPlayback(
      handler: () => null,
      onPlay: () {},
      onPause: () {},
      headphonesGone: () => headphonesGone.stream,
    );
    update(PlayerState.playing, on: bare);
    update(PlayerState.paused, on: bare);
    bare.dispose();
  });

  testWidgets('knows headphones from the rest', (tester) async {
    AudioDevice device(AudioDeviceType type, {bool isOutput = true}) =>
        AudioDevice(
          id: '1',
          name: '',
          isInput: !isOutput,
          isOutput: isOutput,
          type: type,
        );
    expect(isHeadphones(device(AudioDeviceType.wiredHeadphones)), isTrue);
    expect(isHeadphones(device(AudioDeviceType.bluetoothA2dp)), isTrue);
    expect(isHeadphones(device(AudioDeviceType.bluetoothSco)), isFalse);
    expect(isHeadphones(device(AudioDeviceType.builtInSpeaker)), isFalse);
    expect(
      isHeadphones(device(AudioDeviceType.wiredHeadset, isOutput: false)),
      isFalse,
    );
  });
}
