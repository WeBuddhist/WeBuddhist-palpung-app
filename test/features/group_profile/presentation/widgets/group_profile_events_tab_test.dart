import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/widgets/minute_builder.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event_cms_item.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_event_composer_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_events_page.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_profile_events_tab.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

class _FixedContentLanguage extends StateNotifier<String>
    implements ContentLanguageNotifier {
  _FixedContentLanguage() : super('en');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers the pages after the first from [events], the whole list.
class _MoreEventsRepository extends Fake
    implements GroupProfileRepositoryInterface {
  _MoreEventsRepository(this.events);

  final List<GroupEvent> events;
  bool isDown = false;
  int requests = 0;

  @override
  Future<Either<Failure, GroupEventsPage>> getMoreGroupEvents(
    String groupId, {
    required String language,
    required int skip,
    required int limit,
  }) async {
    requests++;
    if (isDown) return const Left(NetworkFailure('down'));
    return Right(
      GroupEventsPage(
        events: events.skip(skip).take(limit).toList(),
        total: events.length,
        skip: skip,
        limit: limit,
      ),
    );
  }
}

final _now = DateTime(2026, 12, 26, 10);

GroupEvent _event(String id, {required int startsIn, int lasts = 1}) {
  final start = _now.add(Duration(hours: startsIn));
  return GroupEvent(
    id: id,
    groupId: 'g1',
    groupName: 'Sakya',
    title: id,
    startDate: start,
    endDate: start.add(Duration(hours: lasts)),
  );
}

/// The texts of [wanted] from top to bottom.
List<String> _order(WidgetTester tester, List<String> wanted) {
  final tops = {
    for (final text in wanted) text: tester.getTopLeft(find.text(text)).dy,
  };
  return [...wanted]..sort((a, b) => tops[a]!.compareTo(tops[b]!));
}

Future<void> _pump(
  WidgetTester tester, {
  required List<GroupEvent> events,
  required bool canCreate,
  int? total,
  _MoreEventsRepository? repository,
  List<String>? opened,
  List<GroupEventCmsItem> cmsItems = const [],
  VoidCallback? onCreateEvent,
  ValueChanged<GroupEventCmsItem>? onEditDraft,
  ValueChanged<GroupEventCmsItem>? onDeleteDraft,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        groupEventsProvider.overrideWith(
          () => GroupEventsNotifier.fixed(
            Right<Failure, GroupEventsPage>(
              GroupEventsPage(events: events, total: total ?? events.length),
            ),
          ),
        ),
        groupCmsEventsProvider.overrideWith(
          () => GroupCmsEventsNotifier.fixed(cmsItems),
        ),
        contentLanguageProvider.overrideWith((ref) => _FixedContentLanguage()),
        groupProfileRepositoryProvider.overrideWithValue(
          repository ?? _MoreEventsRepository(const []),
        ),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => Scaffold(
          body: NestedScrollView(
            headerSliverBuilder:
                (context, _) => [
                  SliverOverlapAbsorber(
                    handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                      context,
                    ),
                    sliver: const SliverToBoxAdapter(child: SizedBox.shrink()),
                  ),
                ],
            body: GroupProfileEventsTab(
              groupId: 'g1',
              isDark: false,
              pageStorageKey: 'events',
              canCreate: canCreate,
              onCreateEvent: onCreateEvent ?? () {},
              onEditDraft: onEditDraft ?? (_) {},
              onDeleteDraft: onDeleteDraft ?? (_) {},
            ),
          ),
        ),
            ),
            GoRoute(
              path: '/home/events/:id',
              builder: (_, state) {
                opened?.add('${state.uri} ${state.extra is EnterGroupEvent}');
                return const SizedBox();
              },
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(initializeDateFormatting);
  setUp(() => MinuteBuilder.clock = () => _now);
  tearDown(() => MinuteBuilder.clock = DateTime.now);

  final mixed = [
    _event('Ended old', startsIn: -90),
    _event('Soon', startsIn: 2),
    _event('Ended new', startsIn: -5),
    _event('On now', startsIn: -1, lasts: 3),
  ];
  const mixedOrder = [
    'Ongoing',
    'On now',
    'Upcoming',
    'Soon',
    'Ended',
    'Ended new',
    'Ended old',
  ];

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('members see Ongoing, Upcoming, then Ended, newest first', (
    tester,
  ) async {
    tallView(tester);
    await _pump(tester, events: mixed, canCreate: false);

    // "Ongoing" is also the status of the one-day event that is on.
    expect(find.text('Ongoing'), findsNWidgets(2));
    final rest = mixedOrder.skip(1).toList();
    expect(_order(tester, rest), rest);
    expect(
      tester.getTopLeft(find.text('Ongoing').first).dy,
      lessThan(tester.getTopLeft(find.text('On now')).dy),
    );
    // The space's own events do not repeat its name.
    expect(find.text('Sakya'), findsNothing);
  });

  testWidgets('organizers see the same, under their drafts', (tester) async {
    tallView(tester);
    await _pump(
      tester,
      events: const [],
      canCreate: true,
      cmsItems: [
        for (final event in mixed)
          GroupEventCmsItem(event: event, status: 'published', raw: const {}),
        GroupEventCmsItem(
          event: _event('Half done', startsIn: -300),
          status: 'draft',
          raw: const {},
        ),
      ],
    );

    final rest = ['DRAFTS', 'Half done', ...mixedOrder.skip(1)];
    expect(_order(tester, rest), rest);
    expect(find.text('Sakya'), findsNothing);
  });

  testWidgets('a space with only ended events has only that group', (
    tester,
  ) async {
    await _pump(
      tester,
      events: [_event('Over', startsIn: -5)],
      canCreate: false,
    );
    expect(find.text('Ended'), findsOneWidget);
    expect(find.text('Ongoing'), findsNothing);
    expect(find.text('Upcoming'), findsNothing);
  });

  testWidgets('an event moves on as its time comes', (tester) async {
    await _pump(
      tester,
      events: [_event('Soon', startsIn: 1)],
      canCreate: false,
    );
    expect(find.text('Upcoming'), findsOneWidget);

    MinuteBuilder.clock = () => _now.add(const Duration(hours: 1));
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Upcoming'), findsNothing);
    expect(find.text('Ongoing'), findsNWidgets(2));
  });

  testWidgets('a tap goes straight into the event', (tester) async {
    final opened = <String>[];
    await _pump(tester, events: mixed, canCreate: false, opened: opened);
    await tester.tap(find.text('Soon'));
    await tester.pumpAndSettle();
    expect(opened, ['/home/events/Soon?from=group_page true']);
  });

  testWidgets('older ended events load on scroll, with Retry when they fail', (
    tester,
  ) async {
    final all = [
      for (var i = 1; i <= 45; i++) _event('Over $i', startsIn: -5 * i),
    ];
    final repository = _MoreEventsRepository(all)..isDown = true;
    await _pump(
      tester,
      events: all.take(20).toList(),
      total: all.length,
      canCreate: false,
      repository: repository,
    );
    expect(repository.requests, 0);

    final list = find.byType(CustomScrollView).last;
    Future<void> toEnd() async {
      await tester.fling(list, const Offset(0, -20000), 20000);
      await tester.pumpAndSettle();
    }

    await toEnd();
    expect(find.text('Over 20'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await toEnd();
    expect(repository.requests, 1);

    repository.isDown = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    await toEnd();
    await toEnd();
    await toEnd();
    expect(find.text('Over 45'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(repository.requests, 3);
  });

  testWidgets('empty tab offers Create event only to publishers', (
    tester,
  ) async {
    await _pump(tester, events: const [], canCreate: false);

    expect(find.text('No events yet'), findsOneWidget);
    expect(find.text('Create event'), findsNothing);
    expect(find.byTooltip('New event'), findsNothing);

    var taps = 0;
    await _pump(
      tester,
      events: const [],
      canCreate: true,
      onCreateEvent: () => taps++,
    );

    expect(find.text('No events yet'), findsOneWidget);
    expect(
      find.text('Create your first gathering — members will be notified.'),
      findsOneWidget,
    );
    expect(find.text('Create event'), findsOneWidget);
    expect(find.byTooltip('New event'), findsNothing);

    await tester.tap(find.text('Create event'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('list shows the plus button only to publishers', (tester) async {
    const event = GroupEvent(id: 'e1', groupId: 'g1', title: 'Wednesday');
    const cms = GroupEventCmsItem(event: event, status: 'published', raw: {});

    await _pump(tester, events: const [event], canCreate: false);
    expect(find.text('Wednesday'), findsOneWidget);
    expect(find.byTooltip('New event'), findsNothing);

    var taps = 0;
    await _pump(
      tester,
      events: const [],
      canCreate: true,
      cmsItems: const [cms],
      onCreateEvent: () => taps++,
    );
    expect(find.text('Wednesday'), findsOneWidget);
    expect(find.byTooltip('New event'), findsOneWidget);
    expect(find.text('DRAFTS'), findsNothing);

    await tester.tap(find.byTooltip('New event'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('publishers see drafts first with a menu', (tester) async {
    const live = GroupEvent(id: 'e1', groupId: 'g1', title: 'Wednesday');
    const draft = GroupEvent(id: 'e2', groupId: 'g1', title: 'Half done');
    const items = [
      GroupEventCmsItem(event: live, status: 'published', raw: {}),
      GroupEventCmsItem(event: draft, status: 'draft', raw: {'id': 'e2'}),
    ];
    GroupEventCmsItem? edited;
    GroupEventCmsItem? deleted;

    await _pump(
      tester,
      events: const [],
      canCreate: true,
      cmsItems: items,
      onEditDraft: (item) => edited = item,
      onDeleteDraft: (item) => deleted = item,
    );

    expect(find.text('DRAFTS'), findsOneWidget);
    expect(find.text('Half done'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    expect(find.text('Wednesday'), findsOneWidget);

    await tester.tap(find.byTooltip('Draft'));
    await tester.pumpAndSettle();
    expect(find.text('Continue editing'), findsOneWidget);
    await tester.tap(find.text('Delete draft'));
    await tester.pumpAndSettle();
    expect(deleted?.event.id, 'e2');

    await tester.tap(find.text('Half done'));
    await tester.pumpAndSettle();
    expect(edited?.event.id, 'e2');
  });
}
