import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/core/widgets/live_indicators.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_space_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/recently_opened_events.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_live_events_section.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_pill_label.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/verse_of_day_carousel.dart';
import 'package:flutter_pecha/shared/widgets/reusable_youtube_player.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../../../core/analytics/recording_analytics_service.dart';
import '../../../group_profile/presentation/widgets/fake_in_app_webview_platform.dart';
import '../../../reader/fakes/fake_local_storage.dart';

Future<void> _pump(WidgetTester tester, AsyncValue<List<GroupEvent>> events) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        homeLiveEventsProvider.overrideWith((ref) => events),
        joinedSpacesProvider.overrideWith(
          (ref) => const JoinedSpaces(spaces: [], isLoading: false),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SingleChildScrollView(child: HomeLiveEventsSection()),
        ),
      ),
    ),
  );
}

void main() {
  FakeInAppWebViewPlatform.install();

  testWidgets('shows nothing while loading or when nothing is live', (
    tester,
  ) async {
    await _pump(tester, const AsyncValue.loading());
    expect(find.byType(HomeLiveEventCard), findsNothing);

    await _pump(tester, const AsyncValue.data([]));
    expect(find.byType(HomeLiveEventCard), findsNothing);
    expect(find.byType(LiveBadge), findsNothing);
  });

  testWidgets('leaves out an event whose session is over', (tester) async {
    await _pump(
      tester,
      AsyncValue.data([
        GroupEvent(
          id: 'over',
          groupId: 'g1',
          title: 'Over',
          endDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
      ]),
    );
    expect(find.byType(HomeLiveEventCard), findsNothing);
  });

  testWidgets('one card for a live event, no page dots', (tester) async {
    await _pump(
      tester,
      const AsyncValue.data([
        GroupEvent(id: 'e1', groupId: 'g1', title: 'Morning prayers'),
      ]),
    );
    expect(find.byType(HomeLiveEventCard), findsOneWidget);
    expect(find.text('Live Events'), findsOneWidget);
    // The heading's blinking dot.
    expect(find.byType(LiveDot), findsOneWidget);
    expect(find.bySemanticsLabel('LIVE, Morning prayers'), findsOneWidget);
    expect(find.byType(VerseOfDayPageDots), findsNothing);
  });

  testWidgets('pages through several live events', (tester) async {
    await _pump(
      tester,
      const AsyncValue.data([
        GroupEvent(id: 'e1', groupId: 'g1', title: 'First'),
        GroupEvent(id: 'e2', groupId: 'g1', title: 'Second'),
      ]),
    );
    expect(find.byType(VerseOfDayPageDots), findsOneWidget);
    expect(find.bySemanticsLabel('LIVE, First'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    // The live dot never settles.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel('LIVE, Second'), findsOneWidget);
  });

  group('as the events change', () {
    // Else its timer outlives the test.
    setUp(
      () =>
          VisibilityDetectorController.instance.updateInterval = Duration.zero,
    );
    tearDown(
      () =>
          VisibilityDetectorController.instance.updateInterval = const Duration(
            milliseconds: 500,
          ),
    );

    final shown = StateProvider<List<GroupEvent>>((ref) => const []);

    GroupEvent event(String id, {bool joined = false}) => GroupEvent(
      id: id,
      groupId: 'g1',
      title: 'Event $id',
      isJoined: joined,
      liveNow: true,
      youtube: const [
        GroupEventLink(
          id: 'l1',
          type: 'youtube',
          url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
        ),
      ],
    );

    Future<ProviderContainer> pumpEvents(
      WidgetTester tester,
      List<GroupEvent> events,
    ) async {
      final container = ProviderContainer(
        overrides: [
          localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
          shown.overrideWith((ref) => events),
          homeClockProvider.overrideWith((ref) => DateTime.now()),
          homeLiveEventsProvider.overrideWith(
            (ref) => AsyncValue.data(ref.watch(shown)),
          ),
          joinedSpacesProvider.overrideWith(
            (ref) => const JoinedSpaces(spaces: [], isLoading: false),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(child: HomeLiveEventsSection()),
            ),
          ),
        ),
      );
      return container;
    }

    Future<void> change(
      WidgetTester tester,
      ProviderContainer container,
      List<GroupEvent> events,
    ) async {
      container.read(shown.notifier).state = events;
      // The jump to the card's new page, then the frame that shows it.
      await tester.pump();
      await tester.pump();
    }

    HomeLiveEventCard card(WidgetTester tester) => tester.widget(
      find.byWidgetPredicate((w) => w is HomeLiveEventCard && w.playing),
    );

    testWidgets('the stream in view plays on when its card moves', (
      tester,
    ) async {
      final container = await pumpEvents(tester, [event('a'), event('b')]);
      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(card(tester).event.id, 'b');
      final player = tester.state(find.byType(ReusableYoutubePlayer));

      await change(tester, container, [event('b'), event('a'), event('c')]);

      expect(card(tester).event.id, 'b');
      expect(find.bySemanticsLabel('LIVE, Event b'), findsOneWidget);
      expect(tester.state(find.byType(ReusableYoutubePlayer)), same(player));
    });

    testWidgets('an event of the user going live comes into view', (
      tester,
    ) async {
      final container = await pumpEvents(tester, [event('a'), event('b')]);
      await change(tester, container, [
        event('mine', joined: true),
        event('a'),
        event('b'),
      ]);
      expect(card(tester).event.id, 'mine');
    });

    testWidgets('the event just opened comes into view, first', (tester) async {
      final container = await pumpEvents(tester, [event('a'), event('b')]);
      unawaited(
        container.read(recentlyOpenedEventsProvider.notifier).opened('b'),
      );
      await change(tester, container, [event('b'), event('a')]);
      expect(card(tester).event.id, 'b');
      expect(
        tester.widget<PageView>(find.byType(PageView)).controller!.page,
        0,
      );
    });

    testWidgets('the first one opened again comes back into view', (
      tester,
    ) async {
      final container = await pumpEvents(tester, [event('a'), event('b')]);
      final opened = container.read(recentlyOpenedEventsProvider.notifier);
      unawaited(opened.opened('a'));
      await tester.pump();
      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(card(tester).event.id, 'b');

      unawaited(opened.opened('a'));
      await tester.pump();
      await tester.pump();
      expect(card(tester).event.id, 'a');
    });

    testWidgets('the last one ending shows the one before', (tester) async {
      final container = await pumpEvents(tester, [event('a'), event('b')]);
      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await change(tester, container, [event('a')]);

      expect(card(tester).event.id, 'a');
      expect(find.bySemanticsLabel('LIVE, Event a'), findsOneWidget);
    });
  });

  group('HomeLiveEventCard', () {
    const streamed = GroupEvent(
      id: 'e1',
      groupId: 'g1',
      title: 'Morning prayers',
      youtube: [
        GroupEventLink(
          id: 'l1',
          type: 'youtube',
          url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          label: 'Live',
        ),
      ],
    );

    Future<void> pumpCard(WidgetTester tester, Widget card) {
      return tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          // Taller than the card needs, as a page with a longer line under
          // another event's stream is.
          home: Scaffold(body: SizedBox(height: 400, child: card)),
        ),
      );
    }

    testWidgets('only the card in view starts its stream', (tester) async {
      await pumpCard(tester, const HomeLiveEventCard(event: streamed));
      expect(find.byType(ReusableYoutubePlayer), findsNothing);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    });

    testWidgets('an event without a stream shows its picture only', (
      tester,
    ) async {
      var taps = 0;
      await pumpCard(
        tester,
        HomeLiveEventCard(
          event: const GroupEvent(id: 'e2', groupId: 'g1', title: 'Puja'),
          playing: true,
          onTap: () => taps++,
        ),
      );
      expect(find.byType(ReusableYoutubePlayer), findsNothing);
      expect(find.byIcon(Icons.volume_off_rounded), findsNothing);

      await tester.tap(find.byType(HomeLiveEventCard));
      expect(taps, 1);
    });

    testWidgets('shows the space avatar and title below, no description', (
      tester,
    ) async {
      var taps = 0;
      var spaceTaps = 0;
      await pumpCard(
        tester,
        HomeLiveEventCard(
          event: const GroupEvent(
            id: 'e3',
            groupId: 'g1',
            title: 'Morning prayers',
            description: 'Chanting the Heart Sutra',
            groupName: 'Sera Monastery',
          ),
          onTap: () => taps++,
          onSpaceTap: () => spaceTaps++,
        ),
      );
      expect(find.byType(HomeLiveEventInfo), findsOneWidget);
      expect(find.byType(CircleAvatar), findsOneWidget);
      expect(find.text('Morning prayers'), findsOneWidget);
      expect(find.text('Chanting the Heart Sutra'), findsNothing);
      expect(find.text('Sera Monastery'), findsNothing);

      // The line under the stream opens the space, not the event.
      await tester.tap(find.text('Morning prayers'));
      expect(spaceTaps, 1);
      expect(taps, 0);
    });

    testWidgets('has one button: Join, or Continue once joined', (
      tester,
    ) async {
      var taps = 0;
      var actions = 0;
      var spaceTaps = 0;
      Future<void> show({required bool joined}) => pumpCard(
        tester,
        HomeLiveEventCard(
          event: GroupEvent(
            id: 'e5',
            groupId: 'g1',
            title: 'Tara puja',
            isJoined: joined,
          ),
          onTap: () => taps++,
          onAction: () => actions++,
          onSpaceTap: () => spaceTaps++,
        ),
      );

      await show(joined: false);
      expect(find.text('Continue'), findsNothing);
      await tester.tap(find.text('Join'));

      await show(joined: true);
      expect(find.text('Join'), findsNothing);
      await tester.tap(find.text('Continue'));

      expect((actions, taps, spaceTaps), (2, 0, 0));
    });

    testWidgets('a tap just off the button is still the button\'s', (
      tester,
    ) async {
      var actions = 0;
      var spaceTaps = 0;
      await pumpCard(
        tester,
        HomeLiveEventCard(
          event: const GroupEvent(id: 'e7', groupId: 'g1', title: 'Tara puja'),
          onAction: () => actions++,
          onSpaceTap: () => spaceTaps++,
        ),
      );
      final pill = tester.getRect(find.byType(HomePillLabel));
      for (final spot in [
        pill.centerLeft - const Offset(5, 0),
        pill.topCenter - const Offset(0, 5),
        pill.bottomCenter + const Offset(0, 2),
      ]) {
        await tester.tapAt(spot);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect((actions, spaceTaps), (3, 0));
    });

    testWidgets('the button can be reached and pressed with the keyboard', (
      tester,
    ) async {
      var actions = 0;
      await pumpCard(
        tester,
        HomeLiveEventCard(
          event: const GroupEvent(id: 'e6', groupId: 'g1', title: 'Tara puja'),
          onAction: () => actions++,
        ),
      );
      // Nothing else on the card can be pressed here.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(actions, 1);
    });

    testWidgets('the stream keeps its height when the page has room left', (
      tester,
    ) async {
      await pumpCard(
        tester,
        const HomeLiveEventCard(
          event: GroupEvent(id: 'e4', groupId: 'g1', title: 'Puja'),
        ),
      );
      final stream = find.descendant(
        of: find.byType(HomeLiveEventCard),
        matching: find.byType(ClipRRect),
      );
      expect(
        tester.getSize(stream.first).height,
        HomeLiveEventsSection.cardHeight,
      );
    });
  });

  testWidgets('pages are as tall as the stream plus its tallest line', (
    tester,
  ) async {
    await _pump(
      tester,
      const AsyncValue.data([
        GroupEvent(id: 'e1', groupId: 'g1', title: 'Short'),
        GroupEvent(
          id: 'e2',
          groupId: 'g1',
          title:
              'A much longer title that runs onto a second line for sure, '
              'and on past it, cut after the second line',
        ),
      ]),
    );
    final pages = tester.getSize(find.byType(PageView)).height;
    // 8 above the line, then two 20-tall title lines: more than the
    // 28-tall avatar.
    expect(pages, greaterThan(HomeLiveEventsSection.cardHeight + 8 + 28));
    expect(tester.takeException(), isNull);
  });

  for (final (joined, label) in const [(false, 'Join'), (true, 'Continue')]) {
    testWidgets('$label opens the event${joined ? '' : ', joining it'}', (
      tester,
    ) async {
      Object? extra;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder:
                (_, _) => const Scaffold(
                  body: SingleChildScrollView(child: HomeLiveEventsSection()),
                ),
          ),
          GoRoute(
            path: '/home/events/:id',
            builder: (_, state) {
              extra = state.extra;
              return Text('Event ${state.pathParameters['id']}');
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsServiceProvider.overrideWithValue(
              RecordingAnalyticsService(),
            ),
            homeLiveEventsProvider.overrideWith(
              (ref) => AsyncValue.data([
                GroupEvent(
                  id: 'e1',
                  groupId: 'g1',
                  title: 'Tara puja',
                  isJoined: joined,
                ),
              ]),
            ),
            joinedSpacesProvider.overrideWith(
              (ref) => const JoinedSpaces(spaces: [], isLoading: false),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Event e1'), findsOneWidget);
      expect(
        extra,
        isA<EventEntry>()
            .having((entry) => entry.join, 'join', !joined)
            .having((entry) => entry.live, 'live', isTrue),
      );
    });
  }

  testWidgets('the live dot holds still when motion is reduced', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Center(child: LiveDot()),
      ),
    );
    // Nothing left to animate.
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(LiveDot)), const Size.square(20));
  });
}
