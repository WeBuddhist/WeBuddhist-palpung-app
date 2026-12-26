import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
// Transitive through the vendored youtube_player_flutter.
// ignore: depend_on_referenced_packages
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/analytics/analytics_service.dart';
import 'package:flutter_pecha/core/analytics/app_open_analytics.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/services/audio/audio_handler.dart';
import 'package:flutter_pecha/features/group_profile/presentation/services/group_event_background_playback.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_watch_store.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_player.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../../core/services/audio/quiet_audio_player.dart';
import 'fake_in_app_webview_platform.dart';

class _Analytics extends Fake implements AnalyticsService {
  @override
  Future<void> track(String event, {Map<String, Object?>? properties}) async {}
}

class _WatchStore extends Fake implements AppOpenStore {
  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> remove(String key) async {}
}

class _Page extends Fake implements InAppWebViewController {
  final scripts = <String>[];

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    scripts.add(source);
    return null;
  }

  int count(String script) => scripts.where((s) => s == script).length;
}

void main() {
  final serviceReady = StateProvider((ref) => true);
  late AppAudioHandler handler;
  late _Page page;

  setUp(() {
    FakeInAppWebViewPlatform.install();
    handler = AppAudioHandler(player: QuietAudioPlayer());
    page = _Page();
  });

  Future<void> pump(WidgetTester tester, {bool shown = true}) =>
      tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsServiceProvider.overrideWithValue(_Analytics()),
            groupEventLiveWatchStoreProvider.overrideWithValue(
              GroupEventLiveWatchStore(_WatchStore()),
            ),
            groupEventPlaybackHandlerProvider.overrideWith(
              (ref) => ref.watch(serviceReady) ? handler : null,
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body:
                  shown
                      ? const GroupEventLivePlayer(
                        videoId: 'v1',
                        eventId: 'e1',
                        groupId: 'g1',
                        audioOnly: true,
                        isLive: true,
                        subtitle: 'Monlam',
                        spaceName: 'Sakya',
                      )
                      : const SizedBox.shrink(),
            ),
          ),
        ),
      );

  Future<void> report(WidgetTester tester, PlayerState state) async {
    final controller =
        tester.widget<YoutubePlayer>(find.byType(YoutubePlayer)).controller;
    controller.updateValue(
      controller.value.copyWith(
        isReady: true,
        playerState: state,
        webViewController: page,
      ),
    );
    await tester.pump();
  }

  /// Plays, with the player's own autoplay left out of the count.
  Future<void> start(WidgetTester tester) async {
    await report(tester, PlayerState.playing);
    page.scripts.clear();
  }

  Future<void> background(WidgetTester tester) async {
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    // Past the last nudge that keeps an iPhone's sound going.
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> foreground(WidgetTester tester) async {
    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
  }

  testWidgets('its sound may go on in the background', (tester) async {
    await pump(tester);
    final view = tester.widget<InAppWebView>(find.byType(InAppWebView));
    expect(
      view.platform.params.initialSettings!.allowBackgroundAudioPlaying,
      isTrue,
    );
    await pump(tester, shown: false);
  });

  testWidgets('the controls show the event and work its player', (
    tester,
  ) async {
    await pump(tester);
    await start(tester);
    expect(handler.mediaItem.value!.title, 'Monlam');
    expect(handler.mediaItem.value!.artist, 'Sakya');

    await handler.pause();
    expect(page.count('pause()'), 1);
    await report(tester, PlayerState.paused);
    expect(handler.playbackState.value.playing, isFalse);
    await handler.play();
    expect(page.count('play()'), 1);

    await pump(tester, shown: false);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
  });

  testWidgets('a video that starts before the service gets its controls', (
    tester,
  ) async {
    await pump(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GroupEventLivePlayer)),
    );
    container.read(serviceReady.notifier).state = false;
    await start(tester);
    expect(handler.playbackState.value.playing, isFalse);

    container.read(serviceReady.notifier).state = true;
    await tester.pump();
    expect(handler.playbackState.value.playing, isTrue);
    await pump(tester, shown: false);
  });

  testWidgets(
    'Android: a pause from the notification stays',
    (tester) async {
      await pump(tester);
      await start(tester);
      await background(tester);
      await handler.pause();
      await report(tester, PlayerState.paused);
      await foreground(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(page.count('play()'), 0);
      await pump(tester, shown: false);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'iPhone: still nudged on after locking',
    (tester) async {
      await pump(tester);
      await start(tester);
      await background(tester);
      expect(page.count('play()'), 3);
      await foreground(tester);
      await pump(tester, shown: false);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
