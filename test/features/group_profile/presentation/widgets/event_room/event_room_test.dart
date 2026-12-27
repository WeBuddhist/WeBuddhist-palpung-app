import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/analytics/analytics_service.dart';
import 'package:flutter_pecha/core/analytics/app_open_analytics.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_notifier.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/core/widgets/live_indicators.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_watch_store.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room_tab_pill.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_player.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_not_started_card.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_prayer_requests_tab.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/data/models/reader_version_detail.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_pecha/features/recitation/data/datasource/recitation_live_client.dart';
import 'package:flutter_pecha/features/recitation/data/models/recitation_live_position.dart';
import 'package:flutter_pecha/features/recitation/presentation/providers/recitation_live_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;
import 'package:go_router/go_router.dart';

import '../../../../../core/utils/fake_screen_lock.dart';
import '../../../../reader/fakes/fake_local_storage.dart';
import '../fake_in_app_webview_platform.dart';

class _Analytics implements AnalyticsService {
  final events = <String>[];

  @override
  Future<void> track(String event, {Map<String, Object?>? properties}) async =>
      events.add(event);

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

class _Repository extends Fake implements GroupProfileRepositoryInterface {
  final left = <String>[];

  @override
  GroupEventParticipantsPage? readStoredGroupEventParticipants(
    String eventId,
  ) => null;

  @override
  Future<Either<Failure, GroupEventParticipantsPage>> getGroupEventParticipants(
    String eventId, {
    required int skip,
    required int limit,
  }) async => const Right(GroupEventParticipantsPage(participants: []));

  @override
  Future<Either<Failure, void>> leaveGroupEvent(String eventId) async {
    left.add(eventId);
    return const Right(null);
  }

  final joined = <GroupEventParticipationType?>[];

  @override
  Future<Either<Failure, void>> joinGroupEvent(
    String eventId, {
    GroupEventParticipationType? participationType,
  }) async {
    joined.add(participationType);
    return const Right(null);
  }
}

class _Live extends RecitationLiveNotifier {
  _Live()
    : super(
        eventId: 'e1',
        restBaseUrl: 'https://api.example.com/api/v1',
        getToken: () async => null,
        clientFactory: RecitationLiveClient.new,
        observeLifecycle: false,
      );

  /// The operator is on [textId], as the room first says.
  void at(String textId) =>
      state = state.copyWith(
        position: RecitationLivePosition(
          eventId: 'e1',
          textId: textId,
          segmentId: '$textId-1',
          revision: 1,
        ),
      );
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
  bool joined = false,
  DateTime? start,
  DateTime? end,
  List<GroupEventLink> recordings = const [],
}) => GroupEvent(
  id: 'e1',
  groupId: 'g1',
  title: 'Tara Puja',
  eventFormat: format,
  chatEnabled: chat,
  isJoined: joined,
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
    ...recordings,
  ],
);

final _chant = PlanTextItem.inlineText(
  content: 'Om tare tuttare ture soha.',
  title: 'Praises to Tara',
);

EventRoomText _text({PlanTextItem? next}) => EventRoomText(
  item: _chant,
  context: NavigationContext(
    source: NavigationSource.plan,
    planTextItems: [_chant, if (next != null) next],
    currentTextIndex: 0,
    eventId: 'e1',
  ),
  languages: const ['en'],
);

class _Room {
  _Room(this.live, this.day, this.lastView, this.joined, this.left);

  final _Live live;

  /// What the person last picked for the event, as kept on the phone.
  final EventLastView lastView;

  /// How they were made to attend while in the room.
  final List<GroupEventParticipationType?> joined;
  final PlanEmbeddedController day;

  /// The events they left.
  final List<String> left;
}

Future<_Room> _pump(
  WidgetTester tester, {
  required bool online,
  required GroupEvent event,
  bool text = true,
  // The day's text after the one the room opens.
  PlanTextItem? nextText,
  bool textLoading = false,
  bool withDay = true,
  bool readOnly = false,
  // Changes as the person joins or leaves while in the room.
  ValueNotifier<bool>? joinedNow,
  bool joined = true,
  EventRoomTab? initialTab,
  VoidCallback? onLeft,
  bool leftOnVideo = false,
  // What the page that opened the room knew of the event.
  GroupEvent? known,
  GroupEventMode? last,
  List<String> languages = const ['en'],
  List<EventReplay> replays = const [],
  // Those of [replays] known by now, when not all from the start.
  List<EventReplay> Function()? replaysNow,
  double width = 390,
  double textScale = 1,
  _Analytics? analytics,
  Future<Either<Failure, GroupEvent>> Function()? fetch,
  // The event with its videos in every language.
  GroupEvent? inAllLanguages,
  // The other editions of the text the operator is on.
  Future<List<ReaderVersionDetail>>? versions,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FakeInAppWebViewPlatform.install();
  final live = _Live();
  if (leftOnVideo) live.stopFollowing();
  final lastView = EventLastView(FakeLocalStorage());
  if (last != null) lastView.save('e1', last);
  final repository = _Repository();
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
            (_, _) => ValueListenableBuilder(
              valueListenable: joinedNow ?? ValueNotifier(joined),
              builder: (_, isJoined, _) => EventRoom(
              eventId: 'e1',
              joined: isJoined,
              initialTab: initialTab,
              onLeft: onLeft,
              title: 'Plan title',
              online: online,
              event: known,
              readOnly: readOnly,
              cover: const SizedBox.expand(),
              replaysOf: (_, _) => replaysNow?.call() ?? replays,
              text: text ? _text(next: nextText) : null,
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
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsServiceProvider.overrideWithValue(analytics ?? _Analytics()),
        authProvider.overrideWith((ref) => _SignedOut()),
        groupEventLiveWatchStoreProvider.overrideWithValue(
          GroupEventLiveWatchStore(_WatchStore()),
        ),
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        eventLastViewProvider.overrideWithValue(lastView),
        groupProfileRepositoryProvider.overrideWithValue(repository),
        recitationLiveProvider.overrideWith((ref, id) => live),
        groupEventDetailProvider.overrideWith(
          () => GroupEventDetailNotifier(
            (ref, id, bind) => Future.value(Right(event)),
          ),
        ),
        groupProfileProvider.overrideWith(
          () => GroupProfileNotifier(
            (ref, id, bind) => Future.value(const Left(NetworkFailure('test'))),
          ),
        ),
        if (versions != null)
          readerVersionsProvider.overrideWith(
            () => AutoDisposeScreenCacheFamilyNotifier(
              (ref, query, bind) => versions,
            ),
          ),
        groupEventInLanguageProvider.overrideWith(
          () => GroupEventInLanguageNotifier(
            (ref, key, bind) => fetch?.call() ?? Future.value(Right(event)),
          ),
        ),
        if (inAllLanguages != null)
          groupEventAllLanguagesProvider.overrideWith(
            () => GroupEventDetailNotifier(
              (ref, id, bind) => Future.value(Right(inAllLanguages)),
            ),
          ),
        groupEventStreamLanguagesProvider.overrideWith(
          (ref, eventId) => AsyncData(languages),
        ),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
        routerConfig: router,
      ),
    ),
  );
  await tester.tap(find.text('Event page'));
  await _settle(tester);
  return _Room(live, day, lastView, repository.joined, repository.left);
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

final _info = find.byIcon(AppAssets.about);

final _chantText = find.textContaining('Om tare', findRichText: true);

GroupEventModeSwitch _switch(WidgetTester tester) =>
    tester.widget(find.byType(GroupEventModeSwitch));

GroupEventLivePlayer _player(WidgetTester tester) =>
    tester.widget(find.byType(GroupEventLivePlayer));

void main() {
  group('the phone does not lock its screen', () {
    for (final mode in GroupEventMode.values) {
      testWidgets('while an event is followed by its ${mode.name}', (
        tester,
      ) async {
        final screen = FakeScreenLock.install();
        final now = DateTime.now();
        final event = _event(
          joined: true,
          start: now.subtract(const Duration(hours: 1)),
          end: now.add(const Duration(hours: 1)),
        );
        await _pump(
          tester,
          online: mode != GroupEventMode.text,
          event: event,
          known: event,
          last: mode,
        );
        expect(find.byType(EventRoom), findsOneWidget);
        expect(screen.requests, [true]);

        // Back on the event's page, the phone locks as it always does.
        tester.state<NavigatorState>(find.byType(Navigator).last).pop();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(EventRoom), findsNothing);
        expect(screen.requests, [true, false]);
      });
    }
  });

  // Every kind of event, once inside: with and without a plan or a chant,
  // in person, online or both, before and during it.
  group('inside every kind of event:', () {
    final now = DateTime.now();
    for (final format in ['offline', 'online', 'hybrid']) {
      for (final (day, chant) in [
        (true, true),
        (true, false),
        (false, true),
        (false, false),
      ]) {
        for (final begun in [false, true]) {
          for (final requests in [true, false]) {
            // Nothing to open: the page has no way in.
            if (format == 'offline' && !day && !chant) continue;
            testWidgets('$format, ${day ? 'plan' : 'no plan'}, '
                '${chant ? 'chant' : 'no chant'}, '
                '${begun ? 'on now' : 'not begun'}, '
                '${requests ? 'requests' : 'no requests'}', (tester) async {
              final event = _event(
                format: format,
                stream: begun && format != 'offline',
                chat: requests,
                start: now.add(Duration(hours: begun ? -1 : 2)),
                end: now.add(const Duration(hours: 4)),
              );
              final streams = format != 'offline';
              await _pump(
                tester,
                online: format == 'online',
                event: event,
                known: event,
                text: chant,
                withDay: day,
              );
              expect(tester.takeException(), isNull);

              // Only an event with more than one way to follow it has the
              // switch. What it is called is in its info, everywhere.
              final switches = streams && (begun || chant || day);
              expect(
                find.byType(GroupEventModeSwitch),
                switches ? findsOneWidget : findsNothing,
              );
              expect(find.text('Tara Puja'), findsNothing);
              expect(_info, findsOneWidget);
              // The Plan tab, whenever there is a plan and more than it.
              if (day && (chant || requests)) {
                expect(_tab('Plan'), findsOneWidget);
              }
              if (!day) expect(_tab('Plan'), findsNothing);
              if (requests && (day || chant)) {
                expect(_requestsTab, findsOneWidget);
              }
              if (!requests) expect(_requestsTab, findsNothing);
              if (!switches) return;

              expect(_switch(tester).modes, [
                if (chant || day) GroupEventMode.text,
                GroupEventMode.video,
                if (begun) GroupEventMode.audio,
              ]);
              expect(_switch(tester).live, begun);
              if (chant || day) {
                expect(
                  _switch(tester).mode,
                  // On now: the video online, the text in the hall. Before
                  // that: the countdown, over the prayer requests.
                  (begun ? format == 'online' : requests)
                      ? GroupEventMode.video
                      : GroupEventMode.text,
                );
              }
              // Every way of following works.
              for (final icon in [
                AppAssets.monitorPlay,
                if (begun) AppAssets.headphones,
                if (chant || day) AppAssets.bookOpenText,
              ]) {
                await tester.tap(
                  find.descendant(
                    of: find.byType(GroupEventModeSwitch),
                    matching: find.byIcon(icon),
                  ),
                );
                await _settle(tester);
                expect(_info, findsOneWidget);
                expect(tester.takeException(), isNull);
              }
              await tester.pumpWidget(const SizedBox());
            });
          }
        }
      }
    }
  });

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

  testWidgets('the room\'s first word moves only someone who follows', (
    tester,
  ) async {
    final room = await _pump(
      tester,
      online: true,
      event: _event(),
      nextText: PlanTextItem.sourceReference(textId: 't2', title: 'Refuge'),
    );
    // Reading under the video.
    await tester.tap(_tab('Text'));
    await _settle(tester);
    expect(_chantText, findsOneWidget);

    room.live.at('t2');
    await _settle(tester);
    expect(_chantText, findsOneWidget);

    // Back to following the text, it goes where the operator is.
    await tester.tap(find.byIcon(AppAssets.bookOpenText));
    await _settle(tester);
    expect(room.live.state.isFollowing, isTrue);
    expect(_chantText, findsNothing);
  });

  testWidgets('someone who stops following while the text is looked up stays', (
    tester,
  ) async {
    final versions = Completer<List<ReaderVersionDetail>>();
    final room = await _pump(
      tester,
      online: false,
      event: _event(),
      nextText: PlanTextItem.sourceReference(textId: 't2', title: 'Refuge'),
      versions: versions.future,
    );
    expect(room.live.state.isFollowing, isTrue);

    // The operator reads another edition of the next text.
    room.live.at('t2-hindi');
    await _settle(tester);
    await tester.tap(find.byIcon(AppAssets.monitorPlay));
    await _settle(tester);
    await tester.tap(_tab('Text'));
    await _settle(tester);
    expect(room.live.state.isFollowing, isFalse);

    versions.complete(const [
      ReaderVersionDetail(id: 't2', title: 'Refuge', language: 'en'),
    ]);
    await _settle(tester);
    expect(_chantText, findsOneWidget);

    await tester.tap(find.byIcon(AppAssets.bookOpenText));
    await _settle(tester);
    expect(room.live.state.isFollowing, isTrue);
    expect(_chantText, findsNothing);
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

  testWidgets('the live dot is on the text only in the text mode', (
    tester,
  ) async {
    final room = await _pump(tester, online: true, event: _event());
    final dot = find.descendant(
      of: find.byType(EventRoomTabPill),
      matching: find.byType(LiveDot),
    );
    room.live.at('t1');
    await _settle(tester);
    expect(_tab('Text'), findsOneWidget);
    expect(dot, findsNothing);

    await tester.tap(_tab('Text'));
    await _settle(tester);
    expect(dot, findsNothing);

    await tester.tap(find.byIcon(AppAssets.headphones));
    await _settle(tester);
    expect(dot, findsNothing);

    await tester.tap(find.byIcon(AppAssets.bookOpenText));
    room.live.at('t1');
    await _settle(tester);
    expect(dot, findsOneWidget);
  });

  // What the switch is drawn with, picked one first.
  (Color?, Color?) picked(WidgetTester tester) {
    final icon = switch (_switch(tester).mode) {
      GroupEventMode.text => AppAssets.bookOpenText,
      GroupEventMode.video => AppAssets.monitorPlay,
      GroupEventMode.audio => AppAssets.headphones,
    };
    final found = find.descendant(
      of: find.byType(GroupEventModeSwitch),
      matching: find.byIcon(icon),
    );
    final box = tester.widget<AnimatedContainer>(
      find.ancestor(of: found, matching: find.byType(AnimatedContainer)).first,
    );
    return (
      (box.decoration! as BoxDecoration).color,
      tester.widget<Icon>(found).color,
    );
  }

  testWidgets('the picked way of following is red while the event is on', (
    tester,
  ) async {
    final now = DateTime.now();
    await _pump(
      tester,
      online: false,
      event: _event(
        start: now.subtract(const Duration(hours: 1)),
        end: now.add(const Duration(hours: 1)),
      ),
    );
    for (final icon in [
      AppAssets.bookOpenText,
      AppAssets.monitorPlay,
      AppAssets.headphones,
    ]) {
      await tester.tap(find.byIcon(icon));
      await _settle(tester);
      expect(picked(tester), (LiveBadge.color, AppColors.surfaceWhite));
    }
    // Icons alone, for all three.
    expect(
      find.descendant(
        of: find.byType(GroupEventModeSwitch),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
  });

  testWidgets('before the start it is black, and there is no sound to pick', (
    tester,
  ) async {
    final now = DateTime.now();
    // With its link there early or not, and even when sound was picked the
    // last time.
    for (final stream in [true, false]) {
      final room = await _pump(
        tester,
        online: true,
        event: _event(
          stream: stream,
          start: now.add(const Duration(hours: 1)),
          end: now.add(const Duration(hours: 2)),
        ),
        last: GroupEventMode.audio,
      );
      expect(_switch(tester).modes, [
        GroupEventMode.text,
        GroupEventMode.video,
      ]);
      expect(_switch(tester).mode, GroupEventMode.video);
      expect(picked(tester), (AppColors.textPrimary, AppColors.surfaceWhite));
      // What was picked is kept for the start.
      expect(room.lastView.of('e1'), GroupEventMode.audio);

      await tester.tap(find.byIcon(AppAssets.bookOpenText));
      await _settle(tester);
      expect(picked(tester), (AppColors.textPrimary, AppColors.surfaceWhite));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('it turns red, with the sound, when the event starts', (
    tester,
  ) async {
    final start = DateTime.now().add(const Duration(seconds: 1));
    await _pump(
      tester,
      online: true,
      event: _event(
        start: start,
        end: start.add(const Duration(hours: 1)),
      ),
    );
    expect(_switch(tester).modes, isNot(contains(GroupEventMode.audio)));
    expect(_switch(tester).live, isFalse);

    // The hours go by the real clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    await tester.pump(const Duration(seconds: 10));
    await _settle(tester);
    expect(_switch(tester).modes, GroupEventMode.values);
    expect(_switch(tester).live, isTrue);
  });

  testWidgets('opening the video of a hybrid event attends online, once', (
    tester,
  ) async {
    final room = await _pump(tester, online: false, event: _event());
    expect(room.joined, isEmpty);

    await tester.tap(find.byIcon(AppAssets.monitorPlay));
    await _settle(tester);
    expect(room.joined, [GroupEventParticipationType.online]);
    expect(_player(tester).muted, isFalse);
    expect(room.lastView.of('e1'), GroupEventMode.video);

    // Reading again does not take it back.
    await tester.tap(find.byIcon(AppAssets.bookOpenText));
    await _settle(tester);
    await tester.tap(find.byIcon(AppAssets.headphones));
    await _settle(tester);
    expect(room.joined, hasLength(1));
    expect(room.lastView.of('e1'), GroupEventMode.audio);
  });

  testWidgets('it opens on what was picked the last time', (tester) async {
    await _pump(
      tester,
      online: true,
      event: _event(),
      last: GroupEventMode.text,
    );
    expect(_switch(tester).mode, GroupEventMode.text);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      online: false,
      event: _event(),
      last: GroupEventMode.audio,
    );
    expect(_switch(tester).mode, GroupEventMode.audio);
    expect(_player(tester).muted, isFalse);
  });

  group('without having joined,', () {
    GroupEvent live({bool joined = false}) => _event(
      joined: joined,
      start: DateTime.now().subtract(const Duration(hours: 1)),
      end: DateTime.now().add(const Duration(hours: 1)),
    );

    testWidgets('a pick changes nothing, and none is kept', (tester) async {
      final room = await _pump(
        tester,
        online: false,
        event: _event(),
        joined: false,
        last: GroupEventMode.audio,
      );
      expect(_switch(tester).mode, GroupEventMode.text);
      expect(_requestsTab, findsNothing);
      await tester.tap(find.byIcon(AppAssets.monitorPlay));
      await _settle(tester);
      expect(_switch(tester).mode, GroupEventMode.video);
      expect(room.joined, isEmpty);
      expect(room.lastView.of('e1'), GroupEventMode.audio);
    });

    for (final online in [true, false]) {
      testWidgets('following a live hybrid event joins no one, '
          '${online ? 'opened on its video' : 'opened on its text'}', (
        tester,
      ) async {
        final room = await _pump(
          tester,
          online: online,
          event: live(),
          joined: false,
        );
        for (final icon in [
          AppAssets.headphones,
          AppAssets.bookOpenText,
          AppAssets.monitorPlay,
        ]) {
          await tester.tap(find.byIcon(icon));
          await _settle(tester);
        }
        expect(room.joined, isEmpty);
        expect(room.lastView.of('e1'), isNull);
      });
    }

    testWidgets('joining keeps the video going and counts it as online, '
        'once', (tester) async {
      final joinedNow = ValueNotifier(false);
      addTearDown(joinedNow.dispose);
      final room = await _pump(
        tester,
        online: true,
        event: live(),
        joinedNow: joinedNow,
      );
      final player = tester.state(find.byType(GroupEventLivePlayer));
      expect(_chantText, findsOneWidget);
      expect(_requestsTab, findsNothing);

      joinedNow.value = true;
      await _settle(tester);
      expect(tester.state(find.byType(GroupEventLivePlayer)), same(player));
      expect(_switch(tester).mode, GroupEventMode.video);
      expect(_requestsTab, findsOneWidget);
      // Still on the text, not the requests that came in beside it.
      expect(find.byType(GroupEventPrayerRequestsTab), findsNothing);
      expect(room.joined, [GroupEventParticipationType.online]);

      await tester.tap(find.byIcon(AppAssets.headphones));
      await _settle(tester);
      expect(room.joined, hasLength(1));
    });

    testWidgets('joining from the text stays in the text', (tester) async {
      final joinedNow = ValueNotifier(false);
      addTearDown(joinedNow.dispose);
      final room = await _pump(
        tester,
        online: false,
        event: live(),
        joinedNow: joinedNow,
      );
      joinedNow.value = true;
      await _settle(tester);
      expect(_switch(tester).mode, GroupEventMode.text);
      expect(_chantText, findsOneWidget);
      expect(room.joined, isEmpty);
    });

    testWidgets('having left, nothing joins again', (tester) async {
      final joinedNow = ValueNotifier(true);
      addTearDown(joinedNow.dispose);
      final room = await _pump(
        tester,
        online: true,
        event: live(),
        joinedNow: joinedNow,
      );
      room.joined.clear();
      await tester.tap(_requestsTab);
      await _settle(tester);
      expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);

      joinedNow.value = false;
      await _settle(tester);
      expect(_requestsTab, findsNothing);
      expect(find.byType(GroupEventPrayerRequestsTab), findsNothing);
      await tester.tap(find.byIcon(AppAssets.headphones));
      await _settle(tester);
      await tester.tap(find.byIcon(AppAssets.monitorPlay));
      await _settle(tester);
      expect(room.joined, isEmpty);
    });
  });

  testWidgets('it can open on the prayer requests', (tester) async {
    await _pump(
      tester,
      online: true,
      event: _event(joined: true),
      initialTab: EventRoomTab.requests,
    );
    expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
  });

  testWidgets('before the start, in person shows the countdown over the '
      'prayer requests', (tester) async {
    final event = _event(
      stream: false,
      start: DateTime.now().add(const Duration(hours: 1)),
      end: DateTime.now().add(const Duration(hours: 2)),
    );
    final room = await _pump(
      tester,
      online: false,
      event: event,
      known: event,
    );
    expect(_switch(tester).mode, GroupEventMode.video);
    expect(find.byType(GroupEventNotStartedCard), findsOneWidget);
    expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
    // Looking is not picking: still in person, with nothing remembered.
    expect(room.joined, isEmpty);
    expect(room.lastView.of('e1'), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('in person the video has no sound until asked for', (
    tester,
  ) async {
    await _pump(tester, online: false, event: _event(format: 'offline'));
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

  testWidgets('an event only in person has no switch, just its info', (
    tester,
  ) async {
    await _pump(
      tester,
      online: false,
      event: _event(format: 'offline', stream: false),
    );
    expect(find.byType(GroupEventModeSwitch), findsNothing);
    expect(find.text('Tara Puja'), findsNothing);
    expect(_info, findsOneWidget);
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

  group('a finished event', () {
    GroupEvent over({required bool joined}) => _event(
      joined: joined,
      start: DateTime.now().subtract(const Duration(days: 3)),
      end: DateTime.now().subtract(const Duration(days: 1)),
    );
    final recording = EventReplays.of([
      PlanVideoModel(
        id: 'v1',
        url: 'https://youtu.be/aaaaaaaaaaa',
        videoId: 'aaaaaaaaaaa',
        displayOrder: 1,
      ),
    ], dayNumber: 1);

    GroupEventLink link(String videoId, int? plays) => GroupEventLink(
      id: videoId,
      type: 'youtube',
      url: 'https://youtu.be/$videoId',
      viewCount: plays,
    );
    GroupEvent overWith(List<GroupEventLink> recordings) => _event(
      joined: true,
      stream: false,
      start: DateTime.now().subtract(const Duration(days: 3)),
      end: DateTime.now().subtract(const Duration(days: 1, hours: 1)),
      recordings: recordings,
    );

    testWidgets('says under the video how often that video was played', (
      tester,
    ) async {
      await _pump(
        tester,
        online: true,
        event: overWith([link('aaaaaaaaaaa', 1240), link('bbbbbbbbbbb', 7)]),
        readOnly: true,
        replays: recording,
      );
      expect(_player(tester).videoId, 'aaaaaaaaaaa');
      expect(find.text('Ended 1 day ago · 1.2K plays'), findsOneWidget);
    });

    testWidgets('takes the plays of a video in another language from the event '
        'in every language', (tester) async {
      await _pump(
        tester,
        online: true,
        event: overWith([link('bbbbbbbbbbb', 7)]),
        inAllLanguages: overWith([
          link('bbbbbbbbbbb', 7),
          link('aaaaaaaaaaa', 340),
        ]),
        readOnly: true,
        replays: recording,
      );
      expect(find.text('Ended 1 day ago · 340 plays'), findsOneWidget);
    });

    testWidgets('leaves the plays out when they are not known', (tester) async {
      await _pump(
        tester,
        online: true,
        event: overWith([link('aaaaaaaaaaa', null), link('bbbbbbbbbbb', 7)]),
        readOnly: true,
        replays: recording,
      );
      expect(find.text('Ended 1 day ago'), findsOneWidget);
      expect(find.textContaining('plays'), findsNothing);
    });

    testWidgets('plays its recording over the text, with the plan and the '
        'prayer requests beside it', (tester) async {
      final room = await _pump(
        tester,
        online: true,
        event: over(joined: true),
        readOnly: true,
        replays: recording,
      );
      expect(_switch(tester).mode, GroupEventMode.video);
      expect(_player(tester).videoId, 'aaaaaaaaaaa');
      expect(_player(tester).isLive, isFalse);
      expect(
        find.textContaining(RegExp(r'^Ended (.* ago|just now)$')),
        findsOneWidget,
      );
      expect(_chantText, findsOneWidget);
      expect(_tab('Plan'), findsOneWidget);

      await tester.tap(_requestsTab);
      await _settle(tester);
      expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
      expect(room.joined, isEmpty);
    });

    testWidgets('keeps the prayer requests to those who joined', (
      tester,
    ) async {
      await _pump(
        tester,
        online: true,
        event: over(joined: false),
        joined: false,
        readOnly: true,
        replays: recording,
      );
      expect(_requestsTab, findsNothing);
      expect(_tab('Text'), findsOneWidget);
    });

    testWidgets('without a recording is only the text', (tester) async {
      await _pump(
        tester,
        online: false,
        event: over(joined: true),
        readOnly: true,
      );
      expect(find.byType(GroupEventModeSwitch), findsNothing);
      expect(find.byType(GroupEventNotStartedCard), findsNothing);
      expect(_chantText, findsOneWidget);
    });

    testWidgets('without a plan offers the languages of its links', (
      tester,
    ) async {
      await _pump(
        tester,
        online: true,
        event: over(joined: true),
        readOnly: true,
        withDay: false,
        replays: recording,
        languages: const ['en', 'zh'],
      );
      GroupEventLanguageDropdown dropdown() =>
          tester.widget(find.byType(GroupEventLanguageDropdown));
      expect(dropdown().languages, ['en', 'zh']);
      expect(dropdown().language, 'en');
      dropdown().onChanged('zh');
      await _settle(tester);
      expect(dropdown().language, 'zh');
    });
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

  group('the info', () {
    final now = DateTime.now();
    final recordings = EventReplays.of([
      PlanVideoModel(
        id: 'v1',
        url: 'https://youtu.be/aaaaaaaaaaa',
        videoId: 'aaaaaaaaaaa',
        displayOrder: 1,
      ),
    ], dayNumber: 1);
    GroupEvent onNow({bool joined = true}) => _event(
      joined: joined,
      start: now.subtract(const Duration(hours: 1)),
      end: now.add(const Duration(hours: 1)),
    );
    final sheet = find.byType(EventInfoView);

    Future<void> openInfo(WidgetTester tester) async {
      await tester.tap(_info);
      await _settle(tester);
    }

    for (final mode in [GroupEventMode.video, GroupEventMode.audio]) {
      testWidgets('opens over the ${mode.name}, which plays on', (
        tester,
      ) async {
        await _pump(tester, online: true, event: onNow(), last: mode);
        final player = find.byType(GroupEventLivePlayer);
        final before = tester.state(player);
        await openInfo(tester);

        expect(sheet, findsOneWidget);
        expect(find.text('Tara Puja'), findsOneWidget);
        // The same player, under the sheet and not hidden or paused by it.
        expect(tester.state(player), same(before));
        expect(TickerMode.valuesOf(tester.element(player)).enabled, isTrue);

        await tester.tapAt(const Offset(200, 20));
        await _settle(tester);
        expect(sheet, findsNothing);
        expect(tester.state(player), same(before));
      });
    }

    testWidgets('plays a recording picked in it, from the text too', (
      tester,
    ) async {
      final analytics = _Analytics();
      await _pump(
        tester,
        online: false,
        event: onNow(),
        last: GroupEventMode.text,
        replays: recordings,
        analytics: analytics,
      );
      expect(find.byType(GroupEventLivePlayer), findsNothing);
      await openInfo(tester);
      await tester.tap(find.text('Videos'));
      await _settle(tester);
      // Nothing plays yet, so none is marked as playing.
      expect(
        find.descendant(of: sheet, matching: find.byIcon(AppAssets.check)),
        findsNothing,
      );
      await tester.tap(find.text('Day 1 · Session 1'));
      await _settle(tester);

      expect(sheet, findsNothing);
      expect(_switch(tester).mode, GroupEventMode.video);
      expect(_player(tester).videoId, 'aaaaaaaaaaa');
      expect(_player(tester).isReplay, isTrue);
      expect(analytics.events, contains('group_event_replay_opened'));
    });

    testWidgets('lists a recording that comes in while it is open', (
      tester,
    ) async {
      var known = const <EventReplay>[];
      final joinedNow = ValueNotifier(false);
      addTearDown(joinedNow.dispose);
      await _pump(
        tester,
        online: false,
        event: onNow(),
        joinedNow: joinedNow,
        last: GroupEventMode.text,
        replaysNow: () => known,
      );
      await openInfo(tester);
      expect(find.text('Day 1 · Session 1'), findsNothing);

      known = recordings;
      joinedNow.value = true;
      await _settle(tester);
      await tester.tap(find.text('Videos'));
      await _settle(tester);
      await tester.tap(find.text('Day 1 · Session 1'));
      await _settle(tester);
      expect(sheet, findsNothing);
      expect(_player(tester).videoId, 'aaaaaaaaaaa');
    });

    testWidgets('keeps the sound when a recording is picked in Audio', (
      tester,
    ) async {
      await _pump(
        tester,
        online: true,
        event: onNow(),
        last: GroupEventMode.audio,
        replays: recordings,
      );
      await openInfo(tester);
      await tester.tap(find.text('Videos'));
      await _settle(tester);
      await tester.tap(find.text('Day 1 · Session 1'));
      await _settle(tester);
      expect(_switch(tester).mode, GroupEventMode.audio);
      expect(_player(tester).isReplay, isTrue);
    });

    testWidgets('leaving the event in it stays, and joins no one again', (
      tester,
    ) async {
      final joinedNow = ValueNotifier(true);
      addTearDown(joinedNow.dispose);
      final room = await _pump(
        tester,
        joinedNow: joinedNow,
        onLeft: () => joinedNow.value = false,
        online: false,
        event: onNow(),
        last: GroupEventMode.text,
      );
      await openInfo(tester);
      await tester.ensureVisible(find.text('Leave event'));
      await tester.pump();
      await tester.tap(find.text('Leave event'));
      await _settle(tester);
      await tester.tap(find.text('Leave event').last);
      await _settle(tester);
      await _settle(tester);

      expect(room.left, ['e1']);
      expect(room.lastView.of('e1'), isNull);
      expect(sheet, findsNothing);
      expect(_chantText, findsOneWidget);
      await tester.tap(find.byIcon(AppAssets.monitorPlay));
      await _settle(tester);
      expect(room.joined, isEmpty);
      expect(room.lastView.of('e1'), isNull);
    });

    testWidgets('its button, the switch and the pill fit 320 px and large '
        'text', (tester) async {
      await _pump(
        tester,
        online: true,
        event: onNow(),
        languages: const ['en', 'zh', 'zh-hans'],
        width: 320,
        textScale: 2,
      );
      final info = tester.getRect(
        find.ancestor(of: _info, matching: find.byType(IconButton)),
      );
      final pill = tester.getRect(find.byType(GroupEventLanguageDropdown));
      final modes = tester.getRect(find.byType(GroupEventModeSwitch));
      expect(info.right, lessThanOrEqualTo(320));
      expect(pill.right, lessThanOrEqualTo(info.left));
      expect(modes.right, lessThanOrEqualTo(pill.left));
      expect(info.width, greaterThanOrEqualTo(44));
    });

    testWidgets('the switch is in the middle whatever is beside it', (
      tester,
    ) async {
      await _pump(
        tester,
        online: true,
        event: onNow(),
        languages: const ['en', 'zh'],
      );
      expect(tester.getCenter(find.byType(GroupEventModeSwitch)).dx, 195);
      await tester.tap(find.byIcon(AppAssets.bookOpenText));
      await _settle(tester);
      expect(find.byType(GroupEventLanguageDropdown), findsNothing);
      expect(tester.getCenter(find.byType(GroupEventModeSwitch)).dx, 195);
    });
  });
}
