import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/todays_practice_section.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/verse_of_day_carousel.dart';
import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/analytics/recording_analytics_service.dart';

final _now = StateProvider<DateTime>((ref) => DateTime(2026, 12, 28, 7, 30));

RoutineItem _item(RoutineItemType type, {String? title, int? durationMs}) =>
    RoutineItem(
      id: type.name,
      title: title ?? type.name,
      type: type,
      durationMs: durationMs,
    );

RoutineBlock _block(int hour, List<RoutineItem> items) => RoutineBlock(
  id: 'block-$hour',
  time: TimeOfDay(hour: hour, minute: 0),
  items: items,
);

void main() {
  late RecordingAnalyticsService analytics;
  late ProviderContainer container;

  Future<void> pump(
    WidgetTester tester,
    List<RoutineBlock> blocks, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    analytics = RecordingAnalyticsService();
    container = ProviderContainer(
      overrides: [
        analyticsServiceProvider.overrideWithValue(analytics),
        homeClockProvider.overrideWith((ref) => ref.watch(_now)),
      ],
    );
    addTearDown(container.dispose);
    Widget page(String name) => Scaffold(body: Text('Opened $name'));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder:
              (_, _) => Scaffold(
                body: SingleChildScrollView(
                  child: TodaysPracticeSection(
                    routine: RoutineData(blocks: blocks),
                  ),
                ),
              ),
          routes: [
            GoRoute(
              path: 'my',
              name: 'my-practices',
              builder: (_, _) => page('my practices'),
            ),
            for (final (path, name) in const [
              ('series/:id', 'home-series-detail'),
              ('acc/:accumulatorId', 'home-group-accumulator'),
              ('col/:collectionId', 'recitation-collection'),
              ('mycol/:collectionId', 'my-recitation-collection'),
            ])
              GoRoute(path: path, name: name, builder: (_, _) => page(name)),
            GoRoute(path: 'reader/:id', builder: (_, _) => page('reader')),
            GoRoute(path: 'mala', builder: (_, _) => page('mala')),
            GoRoute(
              path: 'home/timers/active',
              builder: (_, _) => page('timer'),
            ),
          ],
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
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists the practices with their time and Start', (tester) async {
    await pump(tester, [
      _block(7, [
        _item(RoutineItemType.timer, durationMs: 600000),
        _item(RoutineItemType.recitation, title: 'Praise to Tara'),
      ]),
    ]);
    expect(find.text("Today's practice"), findsOneWidget);
    expect(find.text('Praise to Tara'), findsOneWidget);
    expect(find.text('7:00 AM'), findsNWidgets(2));
    expect(find.text('Start'), findsNWidgets(2));
    expect(
      find.bySemanticsLabel('Start, Praise to Tara, 7:00 AM'),
      findsOneWidget,
    );
  });

  for (final (type, page) in const [
    (RoutineItemType.recitation, 'reader'),
    (RoutineItemType.series, 'home-series-detail'),
    (RoutineItemType.timer, 'timer'),
    (RoutineItemType.accumulator, 'mala'),
    (RoutineItemType.groupAccumulator, 'home-group-accumulator'),
    (RoutineItemType.groupRecitationCollection, 'recitation-collection'),
    (RoutineItemType.myRecitationCollection, 'my-recitation-collection'),
  ]) {
    testWidgets('Start opens a ${type.name}', (tester) async {
      await pump(tester, [
        _block(7, [_item(type, durationMs: 600000)]),
      ]);
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(find.text('Opened $page'), findsOneWidget);
      expect(analytics.events.first.properties, {
        'section': 'todays_practice',
        'target_id': type.name,
        'position': 0,
      });
      expect(analytics.eventNames, contains('routine_item_opened'));
    });
  }

  testWidgets('See all opens My practices', (tester) async {
    await pump(tester, [
      _block(7, [_item(RoutineItemType.recitation)]),
    ]);
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(find.text('Opened my practices'), findsOneWidget);
  });

  /// One practice at each hour, named after it.
  List<RoutineBlock> at(List<int> hours) => [
    for (final hour in hours)
      _block(hour, [_item(RoutineItemType.recitation, title: 'At $hour')]),
  ];

  /// Those in view, not only built.
  List<String> shown(WidgetTester tester) => [
    for (final element in find.textContaining('At ').evaluate())
      if (find.byWidget(element.widget).hitTestable().evaluate().isNotEmpty)
        (element.widget as Text).data!,
  ];

  Future<void> swipe(WidgetTester tester, double dx) async {
    await tester.fling(
      find.byType(SingleChildScrollView).last,
      Offset(dx, 0),
      1000,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a swipe moves two practices together', (tester) async {
    await pump(tester, at(const [7, 12, 16, 20, 21]));
    expect(shown(tester), ['At 7', 'At 12']);
    await swipe(tester, -150);
    expect(shown(tester), ['At 16', 'At 20']);
    // An odd one out is alone, in a box as tall as the others.
    await swipe(tester, -150);
    expect(shown(tester), ['At 21']);
    await swipe(tester, 150);
    expect(shown(tester), ['At 16', 'At 20']);

    await tester.tap(find.text('Start').hitTestable().last);
    await tester.pumpAndSettle();
    expect(analytics.events.first.properties['position'], 3);
  });

  testWidgets('two practices need no dots', (tester) async {
    await pump(tester, at(const [7, 12]));
    expect(find.byType(VerseOfDayPageDots), findsNothing);
  });

  testWidgets('dots show with more than two', (tester) async {
    await pump(tester, at(const [7, 12, 16]));
    final dots = tester.widget<VerseOfDayPageDots>(
      find.byType(VerseOfDayPageDots),
    );
    expect((dots.count, dots.current), (2, 0));
  });

  testWidgets('opens at the session on now, and goes on to the next', (
    tester,
  ) async {
    await pump(tester, at(const [5, 6, 7, 12, 16, 20]));
    expect(shown(tester), ['At 7', 'At 12']);

    // Still the same two: it stays where the user swiped to.
    await swipe(tester, 150);
    expect(shown(tester), ['At 5', 'At 6']);
    container.read(_now.notifier).state = DateTime(2026, 12, 28, 12);
    await tester.pumpAndSettle();
    expect(shown(tester), ['At 5', 'At 6']);

    container.read(_now.notifier).state = DateTime(2026, 12, 28, 16);
    await tester.pumpAndSettle();
    expect(shown(tester), ['At 16', 'At 20']);
    expect(
      tester
          .widget<VerseOfDayPageDots>(find.byType(VerseOfDayPageDots))
          .current,
      2,
    );
  });

  testWidgets('keeps to a page that is left when the routine gets shorter', (
    tester,
  ) async {
    final blocks = at(const [5, 6, 7, 12]);
    await pump(tester, blocks);
    expect(shown(tester), ['At 7', 'At 12']);
    blocks.removeRange(2, 4);
    container.read(_now.notifier).state = DateTime(2026, 12, 28, 7, 31);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(shown(tester), ['At 5', 'At 6']);
  });

  testWidgets('a long name in large text fits, Start with it', (tester) async {
    await pump(tester, [
      _block(7, [
        _item(
          RoutineItemType.recitation,
          title: 'A very long name of a chant that goes on and on ' * 3,
        ),
      ]),
    ], textScale: 2);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Start')).right, lessThanOrEqualTo(390));
  });
}
