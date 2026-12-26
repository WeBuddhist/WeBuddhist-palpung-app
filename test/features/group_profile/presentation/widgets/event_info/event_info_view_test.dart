import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_about.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_videos.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_inline_markdown_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;
import 'package:google_fonts/google_fonts.dart';

import '../../../../reader/fakes/fake_local_storage.dart';
import 'event_info_harness.dart';

const _video1 = 'aaaaaaaaaaa';
const _video2 = 'bbbbbbbbbbb';
const _video3 = 'ccccccccccc';

GroupEventLink _link(String id, String url, {String? label, String type = ''}) =>
    GroupEventLink(id: id, type: type, url: url, label: label);

GroupEvent _event({
  bool joined = true,
  bool over = false,
  String title = 'Tara Puja',
  String? space = 'Sakya Monastery',
  String? description,
  String format = 'hybrid',
  bool accumulation = false,
  int participants = 0,
  List<GroupEventLink> links = const [],
  List<GroupEventLink> youtube = const [],
}) {
  final now = DateTime.now();
  return GroupEvent(
    id: 'e1',
    groupId: 'g1',
    title: title,
    groupName: space,
    description: description,
    eventFormat: format,
    isJoined: joined,
    participantCount: participants,
    startDate: now.subtract(Duration(days: over ? 3 : 1)),
    endDate: over
        ? now.subtract(const Duration(days: 1))
        : now.add(const Duration(days: 1)),
    location: const GroupEventLocation(
      id: 'l1',
      groupId: 'g1',
      name: 'Bodhgaya',
    ),
    locationId: 'l1',
    links: links,
    youtube: youtube,
    accumulations: [
      if (accumulation)
        const GroupEventAccumulation(id: 'a1', groupAccumulatorId: 'acc-1'),
    ],
  );
}

List<EventReplay> _replays(List<String> ids) => EventReplays.of([
  for (final (index, id) in ids.indexed)
    PlanVideoModel(
      id: 'v$index',
      url: 'https://youtu.be/$id',
      videoId: id,
      displayOrder: index,
    ),
], dayNumber: 1);

Future<void> _open(WidgetTester tester, String row) async {
  await tester.ensureVisible(find.text(row));
  await tester.pump();
  await tester.tap(find.text(row));
  await settleInfo(tester);
}

final _sheet = find.byType(EventInfoView);

void main() {
  // Markdown asks for the system font by name; no test waits for it.
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = true);

  group('About', () {
    testWidgets('shows the space, when and where, and Share', (tester) async {
      await pumpEventInfo(tester, event: _event());

      expect(find.text('Tara Puja'), findsOneWidget);
      expect(find.text('Sakya Monastery'), findsOneWidget);
      expect(find.text('Bodhgaya'), findsOneWidget);
      expect(find.text('In person and online'), findsOneWidget);
      expect(find.textContaining(', your time'), findsOneWidget);
      expect(find.text('Share event'), findsOneWidget);
      expect(find.text('Leave event'), findsOneWidget);
    });

    testWidgets('has no row with nothing behind it', (tester) async {
      await pumpEventInfo(tester, event: _event(space: null, description: ' '));

      for (final row in ['Accumulations', 'Videos', 'Links', 'Manage event']) {
        expect(find.text(row), findsNothing, reason: row);
      }
      expect(find.byType(PlanInlineMarkdownView), findsNothing);
      expect(find.text('No event details yet'), findsNothing);
    });

    testWidgets('has a row, with its count, for each thing there is', (
      tester,
    ) async {
      await pumpEventInfo(
        tester,
        admin: true,
        event: _event(
          accumulation: true,
          links: [
            _link('v', 'https://youtu.be/$_video1'),
            _link('w', 'https://sakya.org/monlam'),
          ],
        ),
      );

      expect(find.text('Accumulations'), findsOneWidget);
      expect(find.text('1.23K'), findsOneWidget);
      expect(find.text('Videos'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Links'), findsOneWidget);
      expect(find.text('Manage event'), findsOneWidget);
    });

    testWidgets('of an online event says so, whatever place it has', (
      tester,
    ) async {
      await pumpEventInfo(tester, event: _event(format: 'online'));
      expect(find.text('Online'), findsOneWidget);
      expect(find.text('Bodhgaya'), findsNothing);
    });

    testWidgets('has no Leave for someone who has not joined', (tester) async {
      await pumpEventInfo(
        tester,
        event: _event(joined: false),
        auth: const AuthState(isLoggedIn: false, isGuest: true),
      );
      expect(find.text('Leave event'), findsNothing);
      expect(find.text('Share event'), findsOneWidget);
    });

    testWidgets('of a finished event has no Leave, and says "attended"', (
      tester,
    ) async {
      final people = [for (var i = 0; i < 3; i++) person(i)];
      await pumpEventInfo(
        tester,
        admin: true,
        event: _event(over: true, participants: 3),
        repository: FakeEventRepository(people: people),
      );
      expect(find.text('3 attended'), findsOneWidget);
      expect(find.text('Leave event'), findsNothing);
      expect(find.text('Manage event'), findsOneWidget);
    });

    testWidgets('opens and closes a long description', (tester) async {
      await pumpEventInfo(
        tester,
        event: _event(description: '**Ten days** of prayer. ' * 30),
      );
      final more = find.textContaining('more', findRichText: true);
      expect(more, findsOneWidget);
      // Its marks are not shown as text.
      expect(find.textContaining('**', findRichText: true), findsNothing);

      await tester.tap(more);
      await settleInfo(tester);
      expect(find.byType(PlanInlineMarkdownView), findsOneWidget);

      await tester.ensureVisible(find.text('Less'));
      await tester.pump();
      await tester.tap(find.text('Less'));
      await settleInfo(tester);
      expect(more, findsOneWidget);
      expect(find.byType(PlanInlineMarkdownView), findsNothing);
    });

    testWidgets('goes to the space, and Back is on the info again', (
      tester,
    ) async {
      await pumpEventInfo(tester, event: _event());
      await tester.tap(find.text('Sakya Monastery'));
      await settleInfo(tester);
      expect(find.text('Space g1').hitTestable(), findsOneWidget);

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settleInfo(tester);
      expect(_sheet.hitTestable(), findsOneWidget);
    });
  });

  group('when', () {
    final now = DateTime(2026, 12, 26);
    ({String? dates, String? hours}) when(GroupEvent event) =>
        eventInfoWhen(event, 'en', now: now);
    GroupEvent at(DateTime? start, DateTime? end, {DateTime? next}) =>
        GroupEvent(
          id: 'e1',
          groupId: 'g1',
          startDate: start,
          endDate: end,
          isRecurring: next != null,
          occurrenceDate: next,
        );

    test('one day this year, and in another year', () {
      expect(
        when(at(DateTime(2026, 12, 28, 8), DateTime(2026, 12, 28, 17, 30))),
        (dates: '28 Dec', hours: '8 am – 5:30 pm'),
      );
      expect(
        when(at(DateTime(2027, 1, 4, 8), DateTime(2027, 1, 4, 17))).dates,
        '4 Jan 2027',
      );
    });

    test('several days, over New Year, and over years', () {
      expect(
        when(at(DateTime(2026, 12, 25, 8), DateTime(2027, 1, 3, 17))),
        (dates: '25 Dec – 3 Jan 2027', hours: '8 am – 5 pm'),
      );
      expect(
        when(at(DateTime(2026, 3, 1, 8), DateTime(2026, 3, 4, 17))).dates,
        '1 Mar – 4 Mar 2026',
      );
      expect(
        when(at(DateTime(2025, 2, 1), DateTime(2026, 12, 1))).dates,
        '1 Feb 2025 – 1 Dec 2026',
      );
    });

    test('is in the reader\'s time zone', () {
      final start = DateTime(2026, 12, 28, 8);
      final end = DateTime(2026, 12, 28, 17);
      expect(when(at(start.toUtc(), end.toUtc())), when(at(start, end)));
    });

    test('a repeating event has its next session\'s', () {
      expect(
        when(
          at(
            DateTime(2026, 10, 1, 6),
            DateTime(2026, 10, 1, 9),
            next: DateTime(2027, 1, 1, 6),
          ),
        ),
        (dates: '1 Jan 2027', hours: '6 am – 9 am'),
      );
    });

    test('without an end, or without dates', () {
      expect(when(at(DateTime(2026, 12, 28, 8), null)).hours, '8 am');
      expect(when(at(null, null)), (dates: null, hours: null));
    });

    testWidgets('no dates yet says so', (tester) async {
      await pumpEventInfo(
        tester,
        event: const GroupEvent(id: 'e1', groupId: 'g1', title: 'Tara Puja'),
      );
      expect(find.text('Date to be announced'), findsOneWidget);
      expect(find.textContaining('your time'), findsNothing);
    });
  });

  group('participants', () {
    Future<void> openTab(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await settleInfo(tester);
    }

    testWidgets('are listed with how they attend', (tester) async {
      await pumpEventInfo(
        tester,
        event: _event(participants: 2),
        repository: FakeEventRepository(
          people: [
            person(1, GroupEventParticipationType.offline),
            person(2, GroupEventParticipationType.online),
          ],
        ),
      );
      await openTab(tester, '2 participants');
      expect(find.text('Person 1'), findsOneWidget);
      expect(find.text('In person'), findsOneWidget);
      expect(find.text('Person 2'), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
    });

    testWidgets('keep room for the name in large text', (tester) async {
      await pumpEventInfo(
        tester,
        event: _event(participants: 1),
        repository: FakeEventRepository(
          people: [person(1, GroupEventParticipationType.offline)],
        ),
        width: 320,
        textScale: 3,
      );
      await tester.ensureVisible(find.text('1 participants'));
      await openTab(tester, '1 participants');
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.text('Person 1')).width, greaterThan(70));
    });

    testWidgets('load page by page', (tester) async {
      final repository = FakeEventRepository(
        people: [for (var i = 0; i < 45; i++) person(i)],
      );
      await pumpEventInfo(tester, event: _event(), repository: repository);
      await openTab(tester, '45 participants');
      expect(repository.skips, [0]);

      for (var i = 0; i < 8; i++) {
        await tester.dragFrom(const Offset(195, 700), const Offset(0, -600));
        await settleInfo(tester);
      }
      expect(repository.skips, [0, 20, 40]);
      expect(find.text('Person 44'), findsOneWidget);
    });

    testWidgets('none yet says so', (tester) async {
      await pumpEventInfo(tester, event: _event());
      await openTab(tester, '0 participants');
      expect(find.text('No participants yet'), findsOneWidget);
    });

    testWidgets('that fail can be tried again', (tester) async {
      final repository = FakeEventRepository(people: [person(1)])
        ..failure = const NetworkFailure('offline');
      await pumpEventInfo(
        tester,
        // The count is the event's own while the list is not there.
        event: _event(participants: 7),
        repository: repository,
      );
      await openTab(tester, '7 participants');
      expect(find.text('Person 1'), findsNothing);

      repository.failure = null;
      final retry = find.descendant(
        of: _sheet,
        matching: find.bySubtype<ButtonStyleButton>(),
      );
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await settleInfo(tester);
      expect(find.text('Person 1'), findsOneWidget);
      expect(find.text('1 participants'), findsOneWidget);
    });

    testWidgets('whose next page fails keep the first, and can go on', (
      tester,
    ) async {
      final repository = FakeEventRepository(
        people: [for (var i = 0; i < 30; i++) person(i)],
      );
      await pumpEventInfo(tester, event: _event(), repository: repository);
      await openTab(tester, '30 participants');
      repository.failure = const NetworkFailure('offline');
      await tester.drag(find.text('Person 5'), const Offset(0, -2000));
      await settleInfo(tester);
      final again = find.widgetWithText(TextButton, 'Try again');
      await tester.scrollUntilVisible(
        again,
        200,
        scrollable: find
            .descendant(of: _sheet, matching: find.byType(Scrollable))
            .first,
      );
      expect(repository.skips, [0, 20]);

      repository.failure = null;
      await tester.ensureVisible(again);
      await tester.pump();
      await tester.tap(again);
      await settleInfo(tester);
      expect(repository.skips, [0, 20, 20]);
      expect(again, findsNothing);
    });

    testWidgets('are there for a guest too', (tester) async {
      await pumpEventInfo(
        tester,
        event: _event(joined: false),
        auth: const AuthState(isLoggedIn: false),
        repository: FakeEventRepository(people: [person(1)]),
      );
      await openTab(tester, '1 participants');
      expect(find.text('Person 1'), findsOneWidget);
    });
  });

  group('videos', () {
    test('list each video once: recordings, then links', () {
      final event = _event(
        links: [
          _link('1', 'https://www.youtube.com/watch?v=$_video1'),
          _link('2', 'https://youtu.be/$_video3', label: 'Welcome'),
          _link('3', 'https://www.youtube.com/live/$_video3'),
          _link('4', 'https://vimeo.com/123'),
          _link('5', 'https://sakya.org'),
        ],
      );
      final videos = eventInfoVideos(
        event,
        replays: _replays([_video1, _video2]),
        inRoom: true,
      );
      expect(videos.map((video) => video.url), [
        'https://youtu.be/$_video1',
        'https://youtu.be/$_video2',
        'https://youtu.be/$_video3',
        'https://vimeo.com/123',
      ]);
      // The room plays what is on YouTube; the rest opens elsewhere.
      expect(videos.map((video) => video.replay?.videoId), [
        _video1,
        _video2,
        _video3,
        null,
      ]);
      expect(videos[2].replay!.video.title, 'Welcome');
    });

    test('leave out the stream that is on', () {
      final links = [_link('1', 'https://youtu.be/$_video1')];
      expect(
        eventInfoVideos(_event(links: links, youtube: links), inRoom: true),
        isEmpty,
      );
      expect(
        eventInfoVideos(
          _event(links: links, youtube: links, over: true),
          inRoom: true,
        ),
        hasLength(1),
      );
    });

    testWidgets('a picked recording closes the sheet and plays', (
      tester,
    ) async {
      final replays = _replays([_video1, _video2]);
      EventReplay? picked;
      await pumpEventInfo(
        tester,
        event: _event(),
        replays: replays,
        selectedReplay: replays.first,
        onReplay: (replay) => picked = replay,
      );
      expect(find.text('2'), findsOneWidget);
      await _open(tester, 'Videos');
      expect(find.text('Recording'), findsNWidgets(2));

      await tester.tap(find.text('Day 1 · Session 2'));
      await settleInfo(tester);
      expect(picked, replays[1]);
      expect(_sheet, findsNothing);
    });
  });

  group('a page of a row', () {
    testWidgets('goes back to About by its arrow and by the system\'s', (
      tester,
    ) async {
      await pumpEventInfo(
        tester,
        event: _event(
          links: [
            _link('z', 'https://zoom.us/j/1', label: 'Room'),
            _link('w', 'https://sakya.org/monlam', label: 'The programme'),
          ],
        ),
      );
      await _open(tester, 'Links');
      expect(find.text('Zoom'), findsOneWidget);
      expect(find.text('The programme'), findsOneWidget);
      expect(find.text('sakya.org/monlam'), findsOneWidget);
      expect(find.text('Share event'), findsNothing);

      await tester.tap(find.byTooltip('Back'));
      await settleInfo(tester);
      expect(find.text('Share event'), findsOneWidget);

      await _open(tester, 'Links');
      await tester.binding.handlePopRoute();
      await settleInfo(tester);
      expect(find.text('Share event'), findsOneWidget);
      expect(_sheet, findsOneWidget);
    });

    testWidgets('has the event\'s accumulations and whose they are', (
      tester,
    ) async {
      await pumpEventInfo(tester, event: _event(accumulation: true));
      await _open(tester, 'Accumulations');
      expect(find.text('Tara mantra'), findsOneWidget);
      expect(find.text('1,234 / 10,000'), findsOneWidget);
      expect(find.text('Leaderboard'), findsOneWidget);

      await tester.tap(find.text('My contributions'));
      await settleInfo(tester);
      expect(find.text('Join to contribute'), findsOneWidget);
    });
  });

  group('leaving', () {
    Future<void> leave(WidgetTester tester) async {
      await _open(tester, 'Leave event');
      expect(find.text('Leave this event?'), findsOneWidget);
      await tester.tap(find.text('Leave event').last);
      await settleInfo(tester);
    }

    testWidgets('closes the sheet, and forgets the last view', (tester) async {
      final repository = FakeEventRepository(people: [person(1)]);
      final analytics = RecordingAnalytics();
      final lastView = EventLastView(FakeLocalStorage())
        ..save('e1', GroupEventMode.video);
      var left = 0;
      await pumpEventInfo(
        tester,
        event: _event(),
        repository: repository,
        analytics: analytics,
        lastView: lastView,
        onLeft: () => left++,
      );
      await leave(tester);

      expect(repository.left, ['e1']);
      expect(left, 1);
      expect(_sheet, findsNothing);
      expect(lastView.of('e1'), isNull);
      expect(analytics.events, contains('group_event_left'));
      // The list is read again, without them.
      expect(repository.skips, [0, 0]);
    });

    testWidgets('that fails says so over the sheet', (tester) async {
      final repository = FakeEventRepository()
        ..leaveFailure = const NetworkFailure('offline');
      var left = 0;
      await pumpEventInfo(
        tester,
        event: _event(),
        repository: repository,
        onLeft: () => left++,
      );
      await leave(tester);

      expect(left, 0);
      expect(_sheet, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DraggableScrollableSheet),
          matching: find.byType(SnackBar),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('a tap over the sheet, or a drag down, closes it', (
    tester,
  ) async {
    await pumpEventInfo(tester, event: _event());
    await tester.tapAt(const Offset(200, 40));
    await settleInfo(tester);
    expect(_sheet, findsNothing);

    await tester.tap(find.text('Open info'));
    await settleInfo(tester);
    await tester.fling(find.text('Tara Puja'), const Offset(0, 700), 2000);
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
  });

  group('as a page\'s body', () {
    testWidgets('has the page\'s cover over it, and loads the event', (
      tester,
    ) async {
      await pumpEventInfo(
        tester,
        sheet: false,
        known: false,
        event: _event(),
        header: const SizedBox(height: 200, child: Text('The cover')),
      );
      expect(find.text('The cover'), findsOneWidget);
      expect(find.text('Tara Puja'), findsOneWidget);
      expect(find.text('Share event'), findsOneWidget);
    });

    testWidgets('that cannot load can be tried again', (tester) async {
      var isDown = true;
      final event = _event();
      await pumpEventInfo(
        tester,
        sheet: false,
        known: false,
        event: event,
        detail: () =>
            isDown ? const Left(NetworkFailure('offline')) : Right(event),
      );
      expect(find.text('Tara Puja'), findsNothing);

      isDown = false;
      await tester.tap(
        find.descendant(
          of: _sheet,
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      );
      await settleInfo(tester);
      expect(find.text('Tara Puja'), findsOneWidget);
    });

    testWidgets('keeps the known event when its detail fails', (tester) async {
      await pumpEventInfo(
        tester,
        sheet: false,
        event: _event(),
        detail: () => const Left(NetworkFailure('offline')),
      );
      expect(find.text('Tara Puja'), findsOneWidget);
    });
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('fits a small phone with large text in $locale', (
      tester,
    ) async {
      await pumpEventInfo(
        tester,
        admin: true,
        width: 320,
        textScale: 2,
        locale: locale,
        event: _event(
          title: 'བསྟན་པའི་ཉི་མ་སྨོན་ལམ་ཆེན་མོ་ཐེངས་སུམ་ཅུ་སོ་ལྔ་པ།',
          description: 'བཅོམ་ལྡན་འདས་ཀྱི་བསྟན་པ་ཡུན་རིང་དུ་གནས་པའི་ཕྱིར། ' * 20,
          accumulation: true,
          links: [
            _link('v', 'https://youtu.be/$_video1', label: 'A long name ' * 9),
            _link('w', 'https://sakya.org/monlam'),
          ],
        ),
        repository: FakeEventRepository(
          people: [person(1, GroupEventParticipationType.offline)],
        ),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
