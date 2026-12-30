import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_space_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_lead_sections.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_live_events_section.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/verse_of_day_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// What [homeLiveNowProvider] gives, changed by each test.
final _liveNow = StateProvider<List<GroupEvent>>((ref) => const []);

/// What [homeLiveSettledProvider] gives: known at once unless a test says.
final _settled = StateProvider<bool>((ref) => true);

/// Whether Home knows if there is a routine.
final _practicesSettled = StateProvider<bool>((ref) => true);

/// How often today's live events were read.
var _liveReads = 0;

const _live = [
  GroupEvent(id: 'e1', groupId: 'g1', title: 'Morning prayers', isJoined: true),
];

/// Live, but the user is part of none of it.
const _othersLive = [GroupEvent(id: 'e2', groupId: 'g2', title: 'Tara puja')];

/// Stands in for the verse-of-the-day carousel: a pager whose page lives in
/// its own state, as the carousel's does.
class _VersePager extends StatelessWidget {
  const _VersePager();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 100,
    child: PageView(children: [for (var i = 0; i < 3; i++) Text('Verse $i')]),
  );
}

void main() {
  late ProviderContainer container;

  Future<void> pump(
    WidgetTester tester, {
    bool settled = true,
    Widget? community,
    bool routine = false,
    bool practicesSettled = true,
  }) async {
    container = ProviderContainer(
      overrides: [
        homeLiveNowProvider.overrideWith((ref) => ref.watch(_liveNow)),
        homeLiveSettledProvider.overrideWith((ref) => ref.watch(_settled)),
        joinedSpacesProvider.overrideWith(
          (ref) => const JoinedSpaces(spaces: [], isLoading: false),
        ),
        todayLiveEventsProvider.overrideWith((ref) {
          _liveReads++;
          return const <GroupEvent>[];
        }),
        _settled.overrideWith((ref) => settled),
        _practicesSettled.overrideWith((ref) => practicesSettled),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Consumer(
                builder: (context, ref, _) {
                  final known = ref.watch(_practicesSettled);
                  final hasRoutine = routine && known;
                  return HomeLeadSections(
                    community: community,
                    verseOfDay: const _VersePager(),
                    todaysPractice: hasRoutine ? const Text('Today') : null,
                    practicesSettled: known,
                    shortcuts: const Text('Shortcuts'),
                    myPractices: hasRoutine ? null : const Text('My practices'),
                    myEvents: const Text('Events'),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Sets what is live now; the live dot never settles, so pump once.
  Future<void> setLive(WidgetTester tester, List<GroupEvent> events) async {
    container.read(_liveNow.notifier).state = events;
    await tester.pump();
  }

  /// The labels of [texts] from the top of the screen down.
  List<String> order(WidgetTester tester, List<String> texts) =>
      [...texts]..sort(
        (a, b) => tester
            .getTopLeft(find.text(a))
            .dy
            .compareTo(tester.getTopLeft(find.text(b)).dy),
      );

  /// Swipes the verse pager on to its last page.
  Future<void> swipeToLastVerse(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.drag(find.byType(PageView).last, const Offset(-600, 0));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Verse 2'), findsOneWidget);
  }

  testWidgets("a community app's own section always leads", (tester) async {
    const community = Text('Community');
    await pump(tester, settled: false, community: community);
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    expect(
      top(find.text('Community')),
      lessThan(top(find.byType(VerseOfDaySkeleton))),
    );

    container.read(_settled.notifier).state = true;
    await tester.pump();
    expect(order(tester, ['Verse 0', 'Community']).first, 'Community');

    await setLive(tester, _live);
    expect(
      top(find.text('Community')),
      lessThan(top(find.byType(HomeLiveEventsSection))),
    );
  });

  testWidgets('with nothing live, the verse of the day leads', (tester) async {
    await pump(tester);
    expect(find.byType(HomeLiveEventsSection), findsNothing);
    expect(order(tester, ['Events', 'My practices', 'Verse 0', 'Shortcuts']), [
      'Verse 0',
      'Shortcuts',
      'My practices',
      'Events',
    ]);
  });

  testWidgets('with an own event live, it leads, then the verse', (
    tester,
  ) async {
    await pump(tester);
    await setLive(tester, _live);
    expect(find.byType(HomeLiveEventCard), findsOneWidget);
    expect(
      order(tester, [
        'Events',
        'Verse 0',
        'My practices',
        'Shortcuts',
        'Live Events',
      ]),
      ['Live Events', 'Verse 0', 'Shortcuts', 'My practices', 'Events'],
    );
  });

  testWidgets('with only others\' events live, they come after My practices', (
    tester,
  ) async {
    await pump(tester);
    await setLive(tester, _othersLive);
    expect(find.byType(HomeLiveEventCard), findsOneWidget);
    expect(
      order(tester, [
        'Events',
        'Verse 0',
        'My practices',
        'Shortcuts',
        'Live Events',
      ]),
      ['Verse 0', 'Shortcuts', 'My practices', 'Live Events', 'Events'],
    );
  });

  group('with a routine', () {
    const sections = ['Events', 'Verse 0', 'Today', 'Shortcuts'];

    testWidgets('Today\'s practice leads, above the verse', (tester) async {
      await pump(tester, routine: true);
      expect(order(tester, sections), [
        'Today',
        'Verse 0',
        'Shortcuts',
        'Events',
      ]);
    });

    testWidgets('an own event live stays above it', (tester) async {
      await pump(tester, routine: true);
      await setLive(tester, _live);
      expect(order(tester, [...sections, 'Live Events']), [
        'Live Events',
        'Today',
        'Verse 0',
        'Shortcuts',
        'Events',
      ]);
    });

    testWidgets('others\' events live stay below the shortcuts', (
      tester,
    ) async {
      await pump(tester, routine: true);
      await setLive(tester, _othersLive);
      expect(order(tester, [...sections, 'Live Events']), [
        'Today',
        'Verse 0',
        'Shortcuts',
        'Live Events',
        'Events',
      ]);
    });
  });

  testWidgets('waits to know of a routine, and shows no pill meanwhile', (
    tester,
  ) async {
    await pump(tester, routine: true, practicesSettled: false);
    expect(find.byType(VerseOfDaySkeleton), findsOneWidget);
    expect(find.text('My practices'), findsNothing);

    container.read(_practicesSettled.notifier).state = true;
    await tester.pump();
    expect(find.byType(VerseOfDaySkeleton), findsNothing);
    expect(order(tester, ['Verse 0', 'Today']), ['Today', 'Verse 0']);
  });

  testWidgets('Today\'s practice keeps its page as Live Events move above it', (
    tester,
  ) async {
    await pump(tester, routine: true);
    await setLive(tester, _othersLive);
    final before = tester.element(find.text('Today'));

    // The user joined the event: it is theirs now.
    await setLive(tester, const [
      GroupEvent(id: 'e2', groupId: 'g2', title: 'Tara puja', isJoined: true),
    ]);
    expect(order(tester, ['Today', 'Live Events']), ['Live Events', 'Today']);
    expect(tester.element(find.text('Today')), same(before));
  });

  testWidgets('the carousel moves up with its card and sound as it was', (
    tester,
  ) async {
    await pump(tester);
    await setLive(tester, _othersLive);
    final section = tester.state(find.byType(HomeLiveEventsSection));
    final card = tester.state(find.byType(HomeLiveEventCard));

    // The user joined the event: it is theirs now.
    await setLive(tester, const [
      GroupEvent(id: 'e2', groupId: 'g2', title: 'Tara puja', isJoined: true),
    ]);

    expect(order(tester, ['Verse 0', 'Live Events']), [
      'Live Events',
      'Verse 0',
    ]);
    expect(tester.state(find.byType(HomeLiveEventsSection)), same(section));
    expect(tester.state(find.byType(HomeLiveEventCard)), same(card));
  });

  testWidgets('coming back to the app reads the live events again', (
    tester,
  ) async {
    await pump(tester);
    container.listen(todayLiveEventsProvider, (_, _) {});
    await tester.pump();
    final before = _liveReads;

    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(_liveReads, before + 1);
  });

  testWidgets('the verse keeps its page as sessions start and end', (
    tester,
  ) async {
    await pump(tester);
    await swipeToLastVerse(tester);

    await setLive(tester, _live);
    expect(find.text('Verse 2'), findsOneWidget);
    expect(find.text('Verse 0'), findsNothing);
    expect(order(tester, ['Verse 2', 'My practices', 'Live Events']), [
      'Live Events',
      'Verse 2',
      'My practices',
    ]);

    await setLive(tester, const []);
    expect(find.byType(HomeLiveEventsSection), findsNothing);
    expect(find.text('Verse 2'), findsOneWidget);
    expect(find.text('Verse 0'), findsNothing);
    expect(order(tester, ['Shortcuts', 'Verse 2']), ['Verse 2', 'Shortcuts']);
  });

  group('on a first load', () {
    testWidgets('holds the verse\'s place until Home knows what is live', (
      tester,
    ) async {
      await pump(tester, settled: false);
      expect(find.byType(VerseOfDaySkeleton), findsOneWidget);
      expect(find.text('Verse 0'), findsNothing);
      expect(find.byType(HomeLiveEventsSection), findsNothing);

      // A session turns out to be live: it leads, and the verse shows for
      // the first time below it, without having been on top.
      container.read(_liveNow.notifier).state = _live;
      container.read(_settled.notifier).state = true;
      await tester.pump();
      expect(find.byType(VerseOfDaySkeleton), findsNothing);
      expect(order(tester, ['Verse 0', 'My practices', 'Live Events']), [
        'Live Events',
        'Verse 0',
        'My practices',
      ]);
    });

    testWidgets('with nothing live, the verse takes the placeholder\'s place', (
      tester,
    ) async {
      await pump(tester, settled: false);
      container.read(_settled.notifier).state = true;
      await tester.pump();
      expect(find.byType(VerseOfDaySkeleton), findsNothing);
      expect(order(tester, ['Shortcuts', 'Verse 0']), ['Verse 0', 'Shortcuts']);
    });

    testWidgets('stops waiting after the timeout and leads with the verse', (
      tester,
    ) async {
      await pump(tester, settled: false);
      await tester.pump(homeLiveSettleTimeout - const Duration(seconds: 1));
      expect(find.byType(VerseOfDaySkeleton), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(VerseOfDaySkeleton), findsNothing);
      expect(order(tester, ['Shortcuts', 'Verse 0']), ['Verse 0', 'Shortcuts']);
    });

    testWidgets('a later reload does not bring the placeholder back', (
      tester,
    ) async {
      await pump(tester);
      container.read(_settled.notifier).state = false;
      await tester.pump();
      expect(find.byType(VerseOfDaySkeleton), findsNothing);
      expect(find.text('Verse 0'), findsOneWidget);
    });
  });
}
