import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/widgets/minute_builder.dart';
import 'package:flutter_pecha/core/widgets/network_circle_avatar.dart';
import 'package:flutter_pecha/core/widgets/verified_tick.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_list_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

void main() {
  setUpAll(initializeDateFormatting);

  String upcomingLabel(DateTime when) {
    final day = DateFormat('d MMM y', 'en').format(when);
    final time = DateFormat.jm('en').format(when).toLowerCase();
    return '$day · $time';
  }

  String upcomingTime(DateTime when) {
    final day = DateFormat('d MMM', 'en').format(when);
    final time = DateFormat.jm('en').format(when).toLowerCase();
    return '$day · $time';
  }

  Future<String?> labelFor(
    WidgetTester tester,
    GroupEvent event, {
    DateTime? now,
  }) async {
    String? label;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: Builder(
          builder: (context) {
            label = GroupEventListTile.formatDateLabel(
              context,
              event,
              now: now,
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    return label;
  }

  testWidgets('a repeating event shows the upcoming occurrence', (
    tester,
  ) async {
    final upcoming = DateTime(2026, 11, 8, 17, 30);
    final label = await labelFor(
      tester,
      GroupEvent(
        id: 'event-1',
        groupId: 'group-1',
        isRecurring: true,
        recurrence: const GroupEventRecurrence(frequency: 'MONTHLY'),
        startDate: DateTime(2026, 10, 9, 17, 30),
        occurrenceDate: upcoming,
      ),
    );

    expect(label, upcomingLabel(upcoming));
  });

  testWidgets('a repeating event falls back to the start when there is no '
      'occurrence', (tester) async {
    final start = DateTime(2026, 11, 8, 17, 30);
    final label = await labelFor(
      tester,
      GroupEvent(
        id: 'event-1',
        groupId: 'group-1',
        isRecurring: true,
        recurrence: const GroupEventRecurrence(frequency: 'WEEKLY'),
        startDate: start,
      ),
    );

    expect(label, upcomingLabel(start));
  });

  testWidgets('a range starts without the current year and ends on the last '
      'day', (tester) async {
    final now = DateTime(2026, 12, 26, 10);
    Future<String?> range(DateTime start, DateTime end) => labelFor(
      tester,
      GroupEvent(id: 'e1', groupId: 'g1', startDate: start, endDate: end),
      now: now,
    );

    expect(
      await range(DateTime(2026, 12, 25, 8), DateTime(2027, 1, 3, 17)),
      '25 Dec - 3 Jan 2027',
    );
    expect(
      await range(DateTime(2027, 12, 25, 8), DateTime(2028, 1, 3, 17)),
      '25 Dec 2027 - 3 Jan 2028',
    );
    // Midnight closes the day before.
    expect(
      await range(DateTime(2026, 12, 28), DateTime(2026, 12, 31)),
      '28 Dec - 30 Dec 2026',
    );
    expect(
      await range(DateTime(2026, 12, 28, 15), DateTime(2026, 12, 29)),
      startsWith('28 Dec · 3:00'),
    );
  });

  group('the card', () {
    final now = DateTime(2026, 12, 26, 10);

    setUp(() => MinuteBuilder.clock = () => now);
    tearDown(() => MinuteBuilder.clock = DateTime.now);

    GroupEvent event({
      String title = 'Tara Puja',
      String? groupName = 'Siddhartha’s Intent',
      String groupId = 'g1',
      bool isVerified = false,
      DateTime? start,
      DateTime? end,
      String? format = 'offline',
      String? place = 'Thimphu',
      bool isRecurring = false,
      List<int?> plays = const [],
    }) => GroupEvent(
      id: 'e1',
      groupId: groupId,
      groupName: groupName,
      groupIsVerified: isVerified,
      title: title,
      startDate: start,
      endDate: end,
      eventFormat: format,
      isRecurring: isRecurring,
      isJoined: true,
      youtube: [
        for (final (i, count) in plays.indexed)
          GroupEventLink(
            id: 'y$i',
            type: 'youtube',
            url: 'https://youtu.be/dQw4w9WgXc$i',
            displayOrder: i,
            viewCount: count,
          ),
      ],
      series: const GroupEventPracticeRef(id: 's1', name: 'Tara'),
      location: place == null
          ? null
          : GroupEventLocation(id: 'l1', groupId: groupId, name: place),
    );
    final ongoing = event(
      start: DateTime(2026, 12, 25, 9),
      end: DateTime(2026, 12, 27, 18),
    );
    final ended = event(
      start: DateTime(2026, 12, 26, 6),
      end: DateTime(2026, 12, 26, 7),
    );

    Future<List<String>> pump(
      WidgetTester tester,
      GroupEvent event, {
      bool showGroup = true,
      VoidCallback? onTap,
      Locale locale = const Locale('en'),
      Brightness brightness = Brightness.light,
      double textScale = 1,
    }) async {
      final opened = <String>[];
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: SingleChildScrollView(
                child: GroupEventListTile(
                  event: event,
                  showGroup: showGroup,
                  onTap: onTap ?? () {},
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/home/group/:id',
            builder: (_, state) {
              opened.add(state.uri.toString());
              return const SizedBox();
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          key: UniqueKey(),
          routerConfig: router,
          theme: ThemeData(brightness: brightness),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('says where, when and how far along the event is', (
      tester,
    ) async {
      await pump(tester, ongoing);

      expect(find.text('Siddhartha’s Intent'), findsOneWidget);
      expect(find.text('Tara Puja'), findsOneWidget);
      expect(find.text('Day 2 of 3'), findsOneWidget);
      expect(find.text('25 Dec - 27 Dec 2026'), findsOneWidget);
      expect(find.text('Thimphu'), findsOneWidget);
      // On and joined, and still neither a chip nor a button about it.
      expect(find.text('Continue'), findsNothing);
      expect(find.text('LIVE'), findsNothing);
      expect(find.byType(VerifiedTick), findsNothing);
      // The space sits above the cover, 38 below another card's cover with
      // the 16 a list adds.
      final cover = tester.getRect(find.byIcon(AppAssets.calendarDots));
      final avatar = tester.getRect(find.byType(NetworkCircleAvatar));
      expect(avatar.size, const Size(36, 36));
      expect(avatar.top, 12);
      expect(avatar.bottom, lessThan(cover.top));
      expect(tester.getSize(find.byType(GroupEventListTile)).height, 180);
    });

    testWidgets('an ended event keeps neither date nor place', (tester) async {
      await pump(tester, ended);

      expect(find.text('Ended 3 hours ago'), findsOneWidget);
      expect(find.text('Ended'), findsNothing);
      expect(find.textContaining('26 Dec'), findsNothing);
      expect(find.text('Thimphu'), findsNothing);
    });

    testWidgets('an ended event says how often its recording was played', (
      tester,
    ) async {
      GroupEvent over(List<int?> plays) => event(
        start: DateTime(2026, 12, 26, 6),
        end: DateTime(2026, 12, 26, 7),
        plays: plays,
      );
      await pump(tester, over([340]));
      expect(find.text('340 plays'), findsOneWidget);
      expect(find.byIcon(AppAssets.playOutline), findsOneWidget);
      expect(
        find.bySemanticsLabel('Tara Puja, Ended 3 hours ago, 340 plays'),
        findsOneWidget,
      );

      // The newest session's own number, not the sum.
      await pump(tester, over([340, 12]));
      expect(find.text('12 plays'), findsOneWidget);

      // Not known, or no video: no line at all.
      for (final none in [
        <int?>[null],
        <int?>[],
      ]) {
        await pump(tester, over(none));
        expect(find.textContaining('play'), findsNothing);
        expect(find.byIcon(AppAssets.playOutline), findsNothing);
      }
    });

    testWidgets('only an ended event has a play count', (tester) async {
      await pump(
        tester,
        event(
          start: DateTime(2026, 12, 25, 9),
          end: DateTime(2026, 12, 27, 18),
          plays: [340],
        ),
      );
      expect(find.textContaining('plays'), findsNothing);
      await pump(
        tester,
        event(start: DateTime(2026, 12, 28, 9), plays: [340]),
      );
      expect(find.textContaining('plays'), findsNothing);
    });

    testWidgets('the place shows for in-person and hybrid events only', (
      tester,
    ) async {
      final start = DateTime(2026, 12, 28, 9);
      await pump(tester, event(start: start, format: 'hybrid'));
      expect(find.text('Thimphu'), findsOneWidget);
      expect(find.text('Online'), findsNothing);

      await pump(tester, event(start: start, format: 'online'));
      expect(find.text('Thimphu'), findsNothing);
      expect(find.text('Online'), findsNothing);

      await pump(tester, event(start: start, place: null));
      expect(find.byIcon(AppAssets.mapPin), findsNothing);
    });

    testWidgets('a repeating event past its known session shows its date only',
        (tester) async {
      await pump(
        tester,
        event(
          start: DateTime(2026, 12, 1, 9),
          end: DateTime(2026, 12, 1, 10),
          isRecurring: true,
        ),
      );
      expect(find.textContaining('1 Dec 2026'), findsOneWidget);
      expect(find.textContaining('Ended'), findsNothing);
      expect(find.textContaining('Ongoing'), findsNothing);
    });

    testWidgets('an event without a title or a date', (tester) async {
      await pump(tester, event(title: ' ', place: null));
      expect(find.text('Event'), findsOneWidget);
      expect(find.byIcon(AppAssets.calendarDots), findsOneWidget);
    });

    testWidgets('no space row without a name, or in the space itself', (
      tester,
    ) async {
      await pump(tester, event(groupName: ' '));
      expect(find.byType(NetworkCircleAvatar), findsNothing);
      await pump(tester, event(groupName: null));
      expect(find.byType(NetworkCircleAvatar), findsNothing);
      await pump(tester, ongoing, showGroup: false);
      expect(find.byType(NetworkCircleAvatar), findsNothing);
      expect(find.text('Siddhartha’s Intent'), findsNothing);
    });

    testWidgets('the space opens the space, all the rest the event', (
      tester,
    ) async {
      var taps = 0;
      final opened = await pump(tester, ongoing, onTap: () => taps++);
      await tester.tap(find.text('Thimphu'));
      await tester.tap(find.byIcon(AppAssets.calendarDots));
      expect(taps, 2);
      expect(opened, isEmpty);

      await tester.tap(find.byType(NetworkCircleAvatar));
      await tester.pumpAndSettle();
      expect(opened, ['/home/group/g1?from=event_card']);
      expect(taps, 2);
    });

    testWidgets('reads as two buttons', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        event(
          isVerified: true,
          start: DateTime(2026, 12, 26, 15),
          format: 'online',
        ),
      );
      expect(
        tester.getSemantics(find.text('Tara Puja')),
        matchesSemantics(
          label:
              'Tara Puja, Starts in 5 hours, '
              '${upcomingTime(DateTime(2026, 12, 26, 15))}',
          isButton: true,
          hasTapAction: true,
        ),
      );
      final space = tester.getSemantics(find.text('Siddhartha’s Intent'));
      expect(space.label, startsWith('Siddhartha’s Intent'));
      expect(space.label, contains('Verified'));
      expect(
        space,
        isSemantics(isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });

    testWidgets('the label follows the clock on an open list', (tester) async {
      await pump(tester, event(start: DateTime(2026, 12, 26, 10, 2)));
      expect(find.text('Starts in 2 minutes'), findsOneWidget);
      MinuteBuilder.clock = () => DateTime(2026, 12, 26, 10, 1);
      await tester.pump(const Duration(minutes: 1));
      expect(find.text('Starts in 1 minute'), findsOneWidget);
    });

    testWidgets('long names, large text, Tibetan and dark all fit', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const long =
          'Shedrub Mönlam International Welfare Society of the Himalayas';
      const tibetan =
          'སྨོན་ལམ་ཆེན་མོ་ཐེངས་སུམ་ཅུ་སོ་ལྔ་པ་འཛམ་གླིང་ཞི་བདེའི་སྨོན་ལམ།';
      for (final text in [long, tibetan]) {
        for (final locale in const [Locale('en'), Locale('bo')]) {
          for (final brightness in Brightness.values) {
            for (final scale in [1.0, 2.0]) {
              await pump(
                tester,
                event(
                  title: text,
                  groupName: text,
                  place: text,
                  isVerified: true,
                  start: DateTime(2026, 12, 25, 9),
                  end: DateTime(2027, 1, 3, 18),
                ),
                locale: locale,
                brightness: brightness,
                textScale: scale,
              );
              expect(tester.takeException(), isNull);
              expect(find.byType(VerifiedTick), findsOneWidget);
            }
          }
        }
      }
    });
  });
}
