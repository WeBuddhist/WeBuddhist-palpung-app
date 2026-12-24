import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/analytics/analytics_service.dart';
import 'package:flutter_pecha/core/analytics/app_open_analytics.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_watch_store.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room_tab_pill.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_player.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_not_started_card.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_prayer_requests_tab.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/recitation/data/datasource/recitation_live_client.dart';
import 'package:flutter_pecha/features/recitation/presentation/providers/recitation_live_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;
import 'package:go_router/go_router.dart';

import '../../../../reader/fakes/fake_local_storage.dart';
import '../fake_in_app_webview_platform.dart';

class _Analytics implements AnalyticsService {
  @override
  Future<void> track(String event, {Map<String, Object?>? properties}) async {}

  @override
  Future<void> setSuperProperties(Map<String, Object?> properties) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WatchStore implements AppOpenStore {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<bool?> getBool(String key) async => null;

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> setBool(String key, bool value) async {}

  @override
  Future<void> remove(String key) async {}
}

class _SignedOut extends StateNotifier<AuthState> implements AuthNotifier {
  _SignedOut() : super(const AuthState(isLoggedIn: false));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GroupEvent _event({
  String format = 'hybrid',
  bool stream = true,
  bool chat = true,
  DateTime? start,
  DateTime? end,
}) => GroupEvent(
  id: 'e1',
  groupId: 'g1',
  title: 'Tara Puja',
  eventFormat: format,
  chatEnabled: chat,
  startDate: start,
  endDate: end,
  youtube: [
    if (stream)
      const GroupEventLink(
        id: 'y1',
        type: 'youtube',
        url: 'https://youtu.be/BNDTusn8TO8',
        label: 'live',
      ),
  ],
);

final _chant = PlanTextItem.inlineText(
  content: 'Om tare tuttare ture soha.',
  title: 'Praises to Tara',
);

EventRoomText _text() => EventRoomText(
  item: _chant,
  context: NavigationContext(
    source: NavigationSource.plan,
    planTextItems: [_chant],
    currentTextIndex: 0,
    eventId: 'e1',
  ),
);

class _Room {
  _Room(this.live, this.day);

  final RecitationLiveNotifier live;
  final PlanEmbeddedController day;
}

Future<_Room> _pump(
  WidgetTester tester, {
  required bool online,
  required GroupEvent event,
  bool text = true,
  bool textLoading = false,
  bool withDay = true,
  bool readOnly = false,
  bool leftOnVideo = false,
  Future<Either<Failure, GroupEvent>> Function()? fetch,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FakeInAppWebViewPlatform.install();
  final live = RecitationLiveNotifier(
    eventId: 'e1',
    restBaseUrl: 'https://api.example.com/api/v1',
    getToken: () async => null,
    clientFactory: RecitationLiveClient.new,
    observeLifecycle: false,
  );
  if (leftOnVideo) live.stopFollowing();
  final day = PlanEmbeddedController();
  addTearDown(day.dispose);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder:
            (context, _) => TextButton(
              onPressed: () => context.push('/room'),
              child: const Text('Event page'),
            ),
      ),
      GoRoute(
        path: '/room',
        builder:
            (_, _) => EventRoom(
              eventId: 'e1',
              title: 'Plan title',
              online: online,
              readOnly: readOnly,
              cover: const SizedBox.expand(),
              replaysOf: (_, _) => const [],
              text: text ? _text() : null,
              textLoading: textLoading,
              day:
                  withDay
                      ? EventRoomDay(
                        controller: day,
                        builder:
                            (_, openText) => TextButton(
                              onPressed: openText,
                              child: const Text('The day list'),
                            ),
                      )
                      : null,
            ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsServiceProvider.overrideWithValue(_Analytics()),
        authProvider.overrideWith((ref) => _SignedOut()),
        groupEventLiveWatchStoreProvider.overrideWithValue(
          GroupEventLiveWatchStore(_WatchStore()),
        ),
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        recitationLiveProvider.overrideWith((ref, id) => live),
        groupEventInLanguageProvider.overrideWith(
          () => GroupEventInLanguageNotifier(
            (ref, key, bind) => fetch?.call() ?? Future.value(Right(event)),
          ),
        ),
        groupEventStreamLanguagesProvider.overrideWith(
          (ref, eventId) => const AsyncData(['en']),
        ),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.tap(find.text('Event page'));
  await _settle(tester);
  return _Room(live, day);
}

// The player's shimmer never settles.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _tab(String label) => find.descendant(
  of: find.byType(EventRoomTabPill),
  matching: find.textContaining(label, findRichText: true),
);

final _requestsTab = find.descendant(
  of: find.byType(EventRoomTabPill),
  matching: find.byIcon(AppAssets.handsPraying),
);

final _chantText = find.textContaining('Om tare', findRichText: true);

GroupEventModeSwitch _switch(WidgetTester tester) =>
    tester.widget(find.byType(GroupEventModeSwitch));

GroupEventLivePlayer _player(WidgetTester tester) =>
    tester.widget(find.byType(GroupEventLivePlayer));

void main() {
  testWidgets('in person starts in the text and follows the recitation', (
    tester,
  ) async {
    final room = await _pump(tester, online: false, event: _event());

    expect(_switch(tester).mode, GroupEventMode.text);
    expect(_switch(tester).modes, GroupEventMode.values);
    expect(find.byType(GroupEventLiveHeader), findsNothing);
    expect(_chantText, findsOneWidget);
    expect(_tab('Text'), findsOneWidget);
    expect(_tab('Plan'), findsOneWidget);
    expect(_requestsTab, findsOneWidget);
    expect(room.live.state.isFollowing, isTrue);
  });

  testWidgets('back in the text soon after the video, it follows again', (
    tester,
  ) async {
    final room = await _pump(
      tester,
      online: false,
      event: _event(),
      leftOnVideo: true,
    );
    expect(room.live.state.isFollowing, isTrue);
  });

  testWidgets('online starts in the video, over the prayer requests', (
    tester,
  ) async {
    final room = await _pump(tester, online: true, event: _event());

    expect(_switch(tester).mode, GroupEventMode.video);
    expect(_player(tester).muted, isFalse);
    expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
    // The text is not even loaded until it is asked for.
    expect(
      find.textContaining('Om tare', findRichText: true, skipOffstage: false),
      findsNothing,
    );

    // Under the video it is held still.
    await tester.tap(_tab('Text'));
    await _settle(tester);
    expect(_chantText, findsOneWidget);
    expect(room.live.state.isOff, isTrue);

    // Reading along instead: the video goes and the page follows the room.
    await tester.tap(find.byIcon(AppAssets.bookOpenText));
    await _settle(tester);
    expect(find.byType(GroupEventLiveHeader), findsNothing);
    expect(room.live.state.isFollowing, isTrue);

    await tester.tap(find.byIcon(AppAssets.headphones));
    await _settle(tester);
    expect(_player(tester).audioOnly, isTrue);
    expect(room.live.state.isOff, isTrue);
  });

  testWidgets('in person the video has no sound until asked for', (
    tester,
  ) async {
    await _pump(tester, online: false, event: _event());
    await tester.tap(find.byIcon(AppAssets.monitorPlay));
    await _settle(tester);
    expect(_player(tester).muted, isTrue);

    _player(tester).onUnmute!();
    await _settle(tester);
    expect(_player(tester).muted, isFalse);
  });

  testWidgets('the video and the sound share a tab, reading has its own', (
    tester,
  ) async {
    await _pump(tester, online: false, event: _event());
    final requests = find.byType(GroupEventPrayerRequestsTab);
    expect(_chantText, findsOneWidget);

    await tester.tap(find.byIcon(AppAssets.monitorPlay));
    await _settle(tester);
    expect(requests, findsOneWidget);
    expect(_chantText, findsNothing);

    // Picked with the video, kept with the sound.
    await tester.tap(_tab('Plan'));
    await _settle(tester);
    await tester.tap(find.byIcon(AppAssets.headphones));
    await _settle(tester);
    expect(find.text('The day list'), findsOneWidget);

    await tester.tap(find.byIcon(AppAssets.bookOpenText));
    await _settle(tester);
    expect(_chantText, findsOneWidget);

    await tester.tap(find.byIcon(AppAssets.headphones));
    await _settle(tester);
    expect(requests, findsOneWidget);
  });

  testWidgets('a swipe changes tabs and leaves the switch alone', (
    tester,
  ) async {
    await _pump(tester, online: true, event: _event());
    bool selected(Finder tab) =>
        tester
            .widget<EventRoomTabPill>(
              find.ancestor(of: tab, matching: find.byType(EventRoomTabPill)),
            )
            .selected;
    Future<void> swipe(double dx) async {
      await tester.flingFrom(const Offset(195, 700), Offset(dx, 0), 1000);
      await _settle(tester);
      await _settle(tester);
    }

    await swipe(200);
    expect(find.text('The day list'), findsOneWidget);
    expect(selected(_tab('Plan')), isTrue);

    await swipe(200);
    expect(_chantText, findsOneWidget);
    expect(selected(_tab('Text')), isTrue);
    expect(_switch(tester).mode, GroupEventMode.video);

    await swipe(-200);
    await swipe(-200);
    expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
    expect(_switch(tester).mode, GroupEventMode.video);
  });

  testWidgets('without prayer requests the video starts on the text', (
    tester,
  ) async {
    await _pump(tester, online: true, event: _event(chat: false));
    expect(_chantText, findsOneWidget);
  });

  testWidgets('no tab is taken for the requests while they may still come', (
    tester,
  ) async {
    final answer = Completer<Either<Failure, GroupEvent>>();
    await _pump(
      tester,
      online: true,
      event: _event(),
      fetch: () => answer.future,
    );
    // Those known already can be picked, none is.
    expect(_tab('Text'), findsOneWidget);
    expect(_tab('Plan'), findsOneWidget);
    expect(_chantText, findsNothing);
    expect(find.text('The day list'), findsNothing);

    answer.complete(Right(_event()));
    await _settle(tester);
    expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
  });

  testWidgets('the text keeps its place under the other tabs', (tester) async {
    await _pump(tester, online: false, event: _event());
    final before = tester.element(_chantText);

    await tester.tap(_tab('Plan'));
    await _settle(tester);
    expect(find.text('The day list'), findsOneWidget);
    expect(_chantText, findsNothing);

    await tester.tap(_requestsTab);
    await _settle(tester);
    expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
    expect(find.text('The day list'), findsNothing);

    await tester.tap(_tab('Text'));
    await _settle(tester);
    expect(tester.element(_chantText), same(before));
    expect(find.byType(GroupEventPrayerRequestsTab), findsNothing);

    // A tap on today's chant in the day's list comes back here too.
    await tester.tap(_tab('Plan'));
    await _settle(tester);
    await tester.tap(find.text('The day list'));
    await _settle(tester);
    expect(tester.element(_chantText), same(before));
  });

  testWidgets('an event only in person has no switch, just its title', (
    tester,
  ) async {
    await _pump(
      tester,
      online: false,
      event: _event(format: 'offline', stream: false),
    );
    expect(find.byType(GroupEventModeSwitch), findsNothing);
    expect(find.text('Tara Puja'), findsOneWidget);
    expect(_chantText, findsOneWidget);
  });

  testWidgets('an event with only a stream offers video and audio', (
    tester,
  ) async {
    await _pump(
      tester,
      online: false,
      event: _event(chat: false),
      text: false,
      withDay: false,
    );
    expect(_switch(tester).modes, [GroupEventMode.video, GroupEventMode.audio]);
    expect(_switch(tester).mode, GroupEventMode.video);
    expect(find.byType(EventRoomTabPill), findsNothing);
  });

  testWidgets('a day without a chant starts on the day', (tester) async {
    await _pump(tester, online: false, event: _event(), text: false);
    expect(_tab('Text'), findsNothing);
    expect(find.text('The day list'), findsOneWidget);
  });

  testWidgets('no tab is taken for the text while it loads', (tester) async {
    await _pump(
      tester,
      online: false,
      event: _event(),
      text: false,
      textLoading: true,
    );
    expect(find.byType(EventRoomTabPill), findsNothing);
    expect(find.byType(GroupEventPrayerRequestsTab), findsNothing);
    expect(find.text('The day list'), findsNothing);
  });

  testWidgets('explored without joining, there are no prayer requests', (
    tester,
  ) async {
    await _pump(tester, online: false, event: _event(), readOnly: true);
    expect(_requestsTab, findsNothing);
    expect(_tab('Text'), findsOneWidget);
  });

  testWidgets('before the start, online shows the countdown', (tester) async {
    await _pump(
      tester,
      online: true,
      event: _event(
        stream: false,
        start: DateTime.now().add(const Duration(hours: 2)),
      ),
    );
    expect(find.byType(GroupEventNotStartedCard), findsOneWidget);
    expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
  });

  testWidgets('a stream that starts late reaches someone reading', (
    tester,
  ) async {
    var fetches = 0;
    final start = DateTime.now().subtract(const Duration(minutes: 5));
    await _pump(
      tester,
      online: false,
      event: _event(),
      fetch: () async {
        fetches++;
        return Right(_event(stream: fetches > 1, start: start));
      },
    );
    expect(fetches, 1);
    await tester.pump(const Duration(seconds: 31));
    await _settle(tester);
    expect(fetches, 2);

    // Still reading; the video is there when asked for.
    expect(find.byType(GroupEventLiveHeader), findsNothing);
    await tester.tap(find.byIcon(AppAssets.monitorPlay));
    await _settle(tester);
    expect(find.byType(GroupEventLivePlayer), findsOneWidget);
  });

  testWidgets('an event only in person never polls for a stream', (
    tester,
  ) async {
    var fetches = 0;
    await _pump(
      tester,
      online: false,
      event: _event(),
      fetch: () async {
        fetches++;
        return Right(
          _event(
            format: 'offline',
            stream: false,
            start: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
        );
      },
    );
    await tester.pump(const Duration(minutes: 3));
    expect(fetches, 1);
  });

  PlanEmbeddedController textHost(WidgetTester tester) =>
      tester
          .widget<PlanEmbeddedScope>(
            find
                .ancestor(
                  of: _chantText,
                  matching: find.byType(PlanEmbeddedScope),
                )
                .first,
          )
          .controller;

  testWidgets('finishing the text goes on to the day', (tester) async {
    await _pump(tester, online: false, event: _event());
    textHost(tester).close();
    await _settle(tester);
    expect(find.text('The day list'), findsOneWidget);

    // The text opens again from its tab.
    await tester.tap(_tab('Text'));
    await _settle(tester);
    expect(_chantText, findsOneWidget);
  });

  testWidgets('with no days, finishing the text leaves', (tester) async {
    await _pump(tester, online: false, event: _event(), withDay: false);
    textHost(tester).close();
    await _settle(tester);
    await _settle(tester);
    expect(find.byType(EventRoom), findsNothing);
    expect(find.text('Event page'), findsOneWidget);
  });
}
