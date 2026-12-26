// The device types have no stable twin in audio_session.
// ignore_for_file: experimental_member_use

import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/platform/platform_info.dart';
import 'package:flutter_pecha/core/services/audio/audio_handler.dart';
import 'package:flutter_pecha/core/services/service_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

/// The service an event's sound plays under. Android only: it stops an app
/// that plays in the background without one, while iOS keeps the video's sound
/// and shows its controls by itself.
final groupEventPlaybackHandlerProvider = Provider<AppAudioHandler?>(
  (ref) => PlatformInfo.isAndroid ? ref.watch(appAudioHandlerProvider) : null,
);

/// What plays the sound was unplugged or disconnected.
Stream<void> _headphonesGone() async* {
  final session = await AudioSession.instance;
  yield* session.devicesChangedEventStream.where(
    (event) => event.devicesRemoved.any(isHeadphones),
  );
}

/// Not Bluetooth's call channel, which goes away at the end of every call.
@visibleForTesting
bool isHeadphones(AudioDevice device) =>
    device.isOutput &&
    const {
      AudioDeviceType.wiredHeadset,
      AudioDeviceType.wiredHeadphones,
      AudioDeviceType.bluetoothA2dp,
      AudioDeviceType.bluetoothLe,
      AudioDeviceType.usbAudio,
      AudioDeviceType.hearingAid,
    }.contains(device.type);

/// Keeps an event's sound going while the app is in the background, with
/// controls in the notification and on the lock screen.
class GroupEventBackgroundPlayback with WidgetsBindingObserver {
  GroupEventBackgroundPlayback({
    required this.handler,
    required this.onPlay,
    required this.onPause,
    this.headphonesGone = _headphonesGone,
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  /// How long the controls outlast the sound, so a phone stops working for an
  /// event nobody came back to.
  static const silentLimit = Duration(minutes: 10);

  /// Null until the service is up, and where there is none.
  final AppAudioHandler? Function() handler;
  final VoidCallback onPlay;
  final VoidCallback onPause;
  final Stream<void> Function() headphonesGone;

  late final _source = ExternalPlayback(
    onPlay: _play,
    onPause: _pause,
    onStop: _stop,
  );

  AppAudioHandler? _shownOn;
  StreamSubscription<void>? _headphones;
  Timer? _silentTimer;
  MediaItem? _item;
  PlayerState _state = PlayerState.unknown;

  /// The listener paused it, rather than a phone call or another app.
  bool _pauseAsked = false;

  /// It fell silent in the background without being asked to: a phone call.
  bool _interrupted = false;

  /// Stopped from the controls, and the player has yet to say so.
  bool _stopped = false;

  void update({
    required String videoId,
    required String title,
    required String? spaceName,
    required PlayerState state,
    required bool muted,
  }) {
    final changed = state != _state;
    _state = state;
    // Someone in the hall watches without sound: nothing to keep going.
    if (muted || state == PlayerState.ended) return _hide();
    final playing = state == PlayerState.playing;
    // Only sound that has started gets controls, and once stopped from them,
    // only sound that has started again.
    if (_shownOn == null) {
      if (!playing) _stopped = false;
      if (!playing || _stopped) return;
    }
    _item = MediaItem(
      id: videoId,
      title: title,
      artist: spaceName,
      artUri: Uri.https('img.youtube.com', '/vi/$videoId/hqdefault.jpg'),
    );
    if (changed) {
      if (playing) _pauseAsked = false;
      _interrupted = state == PlayerState.paused && _inBackground;
    }
    _show();
  }

  void _show() {
    final item = _item;
    final handler = _shownOn ?? this.handler();
    if (item == null || handler == null) return;
    if (_shownOn == null) {
      _shownOn = handler;
      _headphones = headphonesGone().listen((_) => _pause());
    }
    final paused = _state == PlayerState.paused || _pauseAsked;
    // Paused by a phone call: hold the service, as Android would not let the
    // app start it again from the background when the call ends.
    final interrupted = paused && !_pauseAsked && _interrupted;
    handler.showExternal(
      _source,
      item: item,
      playing: !paused || interrupted,
      buffering: interrupted || (!paused && _state != PlayerState.playing),
    );
    if (!paused && _state == PlayerState.playing) {
      _silentTimer?.cancel();
      _silentTimer = null;
    } else {
      _silentTimer ??= Timer(silentLimit, _hide);
    }
  }

  bool get _inBackground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused;
  }

  void _play() {
    _pauseAsked = false;
    // Shown as loading at once: Android only lets the service start again
    // right after the tap, not when YouTube gets going.
    if (_state == PlayerState.paused) _state = PlayerState.buffering;
    _show();
    onPlay();
  }

  void _pause() {
    _pauseAsked = true;
    _show();
    onPause();
  }

  void _stop() {
    _stopped = true;
    _hide();
    onPause();
  }

  void _hide() {
    _silentTimer?.cancel();
    _silentTimer = null;
    unawaited(_headphones?.cancel());
    _headphones = null;
    _pauseAsked = false;
    _shownOn?.hideExternal(_source);
    _shownOn = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The screen is gone, and the player with it.
    if (state == AppLifecycleState.detached) _hide();
    // Back in the app, an interrupted player shows as what it is: paused.
    if (state == AppLifecycleState.resumed) {
      _interrupted = false;
      if (_shownOn != null) _show();
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hide();
  }
}
