import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/analytics_service.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_notifier.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/connect/domain/entities/connect_feed_item.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_events_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_space_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_event_card.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_feed_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/utils/home_analytics.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_poems_preview_provider.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_feed_sliver.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_my_events_section.dart';
import 'package:flutter_pecha/features/poems/domain/entities/poem.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Stands in for the content language the real list watches.
final _language = StateProvider<String>((ref) => 'en');

final _live = StateProvider<List<GroupEvent>>((ref) => const []);
final _now = StateProvider<DateTime>((ref) => _start);
final _start = DateTime.utc(2026, 12, 26, 12);

/// Records which language's list was asked to load, and the reads past page
/// one.
class _Events extends ConnectEventsNotifier {
  _Events(Ref ref, this.loads, String language, {ConnectEventsState? shown})
    : super(
        ref: ref,
        includeUnfollowed: false,
        language: language,
        source: null,
      ) {
    if (shown != null) state = shown;
  }

  final List<String> loads;
  int moreReads = 0;
  List<GroupEvent> nextPage = const [];

  @override
  void ensureLoaded() => loads.add(language);

  @override
  Future<void> loadMore() async {
    moreReads++;
    state = state.copyWith(
      events: [...state.events, ...nextPage],
      hasMore: false,
    );
  }

  void fail() => state = state.copyWith(error: 'offline');
}

class _Feed extends StateNotifier<HomeFeedState> implements HomeFeedNotifier {
  _Feed(List<GroupEvent> events)
    : super(
        HomeFeedState(
          items: [
            for (final event in events)
              ConnectFeedItem(
                type: ConnectFeedItemType.event,
                groupId: event.groupId,
                groupName: 'Space',
                event: event,
              ),
          ],
          hasLoaded: true,
        ),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignedOut extends StateNotifier<AuthState> implements AuthNotifier {
  _SignedOut() : super(const AuthState(isLoggedIn: false));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Analytics extends Fake implements AnalyticsService {}

class _HomeAnalytics extends HomeAnalytics {
  _HomeAnalytics() : super(_Analytics());

  final taps = <(HomeSection, String?, int?)>[];

  @override
  void cardTapped({
    required HomeSection section,
    String? targetId,
    int? position,
  }) => taps.add((section, targetId, position));
}

GroupEvent _event(
  String id,
  int from,
  int to, {
  String space = 'g',
  bool joined = false,
}) => GroupEvent(
  id: id,
  groupId: space,
  title: 'Event $id',
  startDate: _start.add(Duration(days: from)),
  endDate: _start.add(Duration(days: to)),
  isJoined: joined,
);

void main() {
  late ProviderContainer container;
  late _Events notifier;
  late _HomeAnalytics analytics;
  late List<String> loads;

  Future<void> pump(
    WidgetTester tester, {
    List<GroupEvent>? events,
    bool hasMore = false,
    List<GroupEvent> nextPage = const [],
    List<String> joinedSpaces = const [],
    // What "From the community" under the section holds.
    List<GroupEvent>? feed,
  }) async {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    loads = [];
    analytics = _HomeAnalytics();
    container = ProviderContainer(
      overrides: [
        homeAnalyticsProvider.overrideWithValue(analytics),
        homeLiveNowProvider.overrideWith((ref) => ref.watch(_live)),
        homeClockProvider.overrideWith((ref) => ref.watch(_now)),
        joinedSpacesProvider.overrideWith(
          (ref) => JoinedSpaces(
            spaces: [for (final id in joinedSpaces) GroupProfile(id: id)],
            isLoading: false,
          ),
        ),
        myConnectEventsProvider(ConnectEventFormatFilter.all).overrideWith(
          (ref) =>
              notifier = _Events(
                ref,
                loads,
                ref.watch(_language),
                shown:
                    events == null
                        ? null
                        : ConnectEventsState(
                          events: events,
                          hasMore: hasMore,
                          hasLoaded: true,
                        ),
              )..nextPage = nextPage,
        ),
        authProvider.overrideWith((ref) => _SignedOut()),
        homeFeedProvider.overrideWith((ref) => _Feed(feed ?? const [])),
        homePoemsPreviewProvider.overrideWith(
          () => AutoDisposeScreenCacheNotifier(
            (_, _) => Completer<List<Poem>>().future,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder:
              (_, _) => Scaffold(
                body: CustomScrollView(
                  slivers: [
                    const SliverToBoxAdapter(child: HomeMyEventsSection()),
                    if (feed != null) const HomeFeedSliver(),
                  ],
                ),
              ),
        ),
        GoRoute(
          path: '/all',
          name: 'home-group-events',
          builder: (_, _) => const Text('All events'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
  }

  List<String> cards(WidgetTester tester) => [
    for (final card in tester.widgetList<ConnectEventCard>(
      find.byType(ConnectEventCard),
    ))
      card.event.id,
  ];

  testWidgets('a list made again for a new language is loaded too', (
    tester,
  ) async {
    await pump(tester);
    expect(loads, contains('en'));

    container.read(_language.notifier).state = 'bo';
    await tester.pump();
    await tester.pump();

    expect(loads, contains('bo'));
  });

  testWidgets('two ongoing, two upcoming, no ended one', (tester) async {
    await pump(
      tester,
      events: [
        _event('ended', -9, -1),
        for (var i = 0; i < 3; i++) _event('on$i', i - 5, 3),
        for (var i = 0; i < 3; i++) _event('up$i', i + 1, 9),
      ],
    );

    expect(cards(tester), ['on0', 'on1', 'up0', 'up1']);
    expect(find.text('Ongoing Events'), findsOneWidget);
    expect(find.text('Upcoming Events'), findsOneWidget);
    expect(find.text('Events'), findsNothing);
    expect(find.text('See all'), findsNWidgets(2));
    // The cards bring their own side padding; the headings line up with it.
    expect(tester.getTopLeft(find.text('Ongoing Events')).dx, 16);
    expect(tester.getTopLeft(find.byType(ConnectEventCard).first).dx, 0);
  });

  testWidgets('a group with nothing in it does not show', (tester) async {
    await pump(tester, events: [_event('up', 1, 2)]);
    expect(find.text('Ongoing Events'), findsNothing);
    expect(find.text('Upcoming Events'), findsOneWidget);
  });

  testWidgets('nothing shows with only an ended event saved', (tester) async {
    await pump(tester, events: [_event('ended', -3, -1)]);
    expect(find.byType(TextButton), findsNothing);
    expect(cards(tester), isEmpty);
  });

  testWidgets('a live event is not repeated, and comes back after', (
    tester,
  ) async {
    await pump(tester, events: [_event('live', -1, 3), _event('on', -1, 3)]);
    container.read(_live.notifier).state = [_event('live', -1, 3)];
    await tester.pump();
    expect(cards(tester), ['on']);

    container.read(_live.notifier).state = const [];
    await tester.pump();
    expect(cards(tester), ['live', 'on']);
  });

  testWidgets('the community feed leaves out the events listed above it', (
    tester,
  ) async {
    final mine = [
      for (var i = 0; i < 3; i++) _event('on$i', i - 5, 3),
      _event('up', 1, 9),
    ];
    final live = _event('live', -1, 3);
    final other = _event('other', 1, 9, space: 'other');
    await pump(tester, events: mine, feed: [live, ...mine, other]);
    List<String> inFeed() => [
      for (final card in tester.widgetList<ConnectEventCard>(
        find.descendant(
          of: find.byType(HomeFeedSliver),
          matching: find.byType(ConnectEventCard),
        ),
      ))
        card.event.id,
    ];

    // The third ongoing one is only behind "See all", so it stays.
    expect(inFeed(), ['live', 'on2', 'other']);

    container.read(_live.notifier).state = [live];
    await tester.pump();
    expect(inFeed(), ['on2', 'other']);
  });

  testWidgets('own events come first in their group', (tester) async {
    await pump(
      tester,
      events: [
        _event('a', 1, 9),
        _event('b', 2, 9, space: 'mine'),
        _event('c', 3, 9, joined: true),
      ],
      joinedSpaces: ['mine'],
    );
    expect(cards(tester), ['b', 'c']);
  });

  testWidgets('events change group as the clock moves on', (tester) async {
    await pump(tester, events: [_event('a', -1, 1), _event('b', 2, 4)]);
    expect(find.text('Upcoming Events'), findsOneWidget);

    container.read(_now.notifier).state = _start.add(const Duration(days: 3));
    await tester.pump();
    expect(cards(tester), ['b']);
    expect(find.text('Ongoing Events'), findsOneWidget);
    expect(find.text('Upcoming Events'), findsNothing);
  });

  group('a first page of ongoing events only', () {
    final ongoing = [for (var i = 0; i < 20; i++) _event('on$i', -1, 3)];

    testWidgets('reads on to the upcoming ones', (tester) async {
      await pump(
        tester,
        events: ongoing,
        hasMore: true,
        nextPage: [_event('up', 1, 2)],
      );
      await tester.pump();
      expect(notifier.moreReads, 1);
      expect(cards(tester), ['on0', 'on1', 'up']);
    });

    testWidgets('does not read when it is the last page', (tester) async {
      await pump(tester, events: ongoing);
      await tester.pump();
      expect(notifier.moreReads, 0);
    });

    testWidgets('does not ask again after a failure', (tester) async {
      await pump(tester, events: [_event('up', 1, 2), _event('up2', 1, 2)]);
      notifier.fail();
      notifier.state = notifier.state.copyWith(events: ongoing, hasMore: true);
      await tester.pump();
      await tester.pump();
      expect(notifier.moreReads, 0);
    });
  });

  testWidgets('taps are tracked with the place in the group', (tester) async {
    await pump(
      tester,
      events: [_event('on', -1, 3), _event('up0', 1, 3), _event('up1', 2, 3)],
    );
    tester
        .widgetList<ConnectEventCard>(find.byType(ConnectEventCard))
        .last
        .onOpened!();
    expect(analytics.taps.single, (HomeSection.groupEvents, 'up1', 1));

    await tester.tap(find.text('See all').last);
    await tester.pumpAndSettle();
    expect(analytics.taps.last, (HomeSection.groupEvents, 'see_all', null));
    expect(find.text('All events'), findsOneWidget);
  });
}
