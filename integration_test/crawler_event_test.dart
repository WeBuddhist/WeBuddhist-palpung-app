// Crawler for a space's event, as a guest: looking around, joining it, and
// following it with its text, its video and its sound (#1377). See
// support/crawler.dart for what counts as a failure.
//
// Besides tapping every button it checks the way in: a tap opens the event
// itself, with Join at the bottom, and joins no one; Join leaves the person
// where they are; opened again, from a link or its row in Group events, it is
// back on what was last picked; and Join is there again after leaving.
//
// Inside the event the phone does not lock its screen by itself; outside it
// does, as always.
//
// Then an event with chant collections, whose chants fail to load once: what
// it is about shows instead, and Retry opens the event.
//
// The event is whichever the test server has: one that is on and has a
// video, else any that can be opened. Pass E2E_EVENT to pick one:
//
//   E2E_FLUTTER_ARGS=--dart-define=E2E_EVENT=<id> \
//     ci/scripts/e2e.sh integration_test/crawler_event_test.dart
//
// The test server holds real people's requests, copied from production, so
// nothing here prays for one or posts one.

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_providers.dart';
import 'package:flutter_pecha/core/config/router/app_router.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/di/core_providers.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_attendance_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/screens/group_event_screen.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room_tab_pill.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_list_tile.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/home/presentation/screens/group_events_screen.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_actions/reader_verse_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'support/crawler.dart';
import 'support/harness.dart';
import 'support/session.dart';

const _eventId = String.fromEnvironment('E2E_EVENT');

/// Stops every request that would pray, post or change a request, whatever
/// the button that sent it is called, and returns the ones it stopped.
List<String> _blockPrayers(ProviderContainer container) {
  final blocked = <String>[];
  container
      .read(dioProvider)
      .interceptors
      .insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final path = options.path;
            // Only opening the room is let through: it marks it as read.
            if (options.method == 'GET' ||
                !path.contains('/chat/') ||
                path.endsWith('/read')) {
              return handler.next(options);
            }
            blocked.add('${options.method} $path');
            handler.reject(
              DioException(requestOptions: options, message: 'blocked'),
            );
          },
        ),
      );
  return blocked;
}

/// Counts the finished chants the server has not answered yet.
///
/// Tapping ✓ at the end of a chant closes the event, but only once the server
/// has recorded it. On a slow server that is seconds after the crawler's own
/// wait, so the event would close under its next tap.
int Function() _countFinishing(ProviderContainer container) {
  var finishing = 0;
  bool finishes(RequestOptions options) =>
      options.method == 'POST' && options.path.endsWith('/complete');
  container
      .read(dioProvider)
      .interceptors
      .insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (finishes(options)) finishing++;
            handler.next(options);
          },
          onResponse: (response, handler) {
            if (finishes(response.requestOptions)) finishing--;
            handler.next(response);
          },
          onError: (error, handler) {
            if (finishes(error.requestOptions)) finishing--;
            handler.next(error);
          },
        ),
      );
  return () => finishing;
}

Future<GroupEvent?> _readEvent(ProviderContainer container, String id) async =>
    (await container
        .read(groupProfileRepositoryProvider)
        .getGroupEventDetail(
          id,
          language: 'en',
        )).fold((_) => null, (event) => event);

/// An event that can be joined and opened: [_eventId], else the best the
/// server has, those on now and with a video first.
Future<GroupEvent?> _pickEvent(ProviderContainer container) async {
  if (_eventId.isNotEmpty) return _readEvent(container, _eventId);

  final result =
      await container
          .read(groupProfileRepositoryProvider)
          .getCurrentAndUpcomingEvents();
  final listed = result.fold((f) => fail('events: ${f.message}'), (e) => e);
  final now = DateTime.now();
  int score(GroupEvent e) =>
      (e.isLiveAt(now) ? 2 : 0) +
      (GroupEventLiveUtils.videoIdOf(e) != null ? 1 : 0);
  GroupEvent? best;
  for (final row in listed.take(12)) {
    final event = await _readEvent(container, row.id);
    if (event == null || isGroupEventPast(event)) continue;
    if (!canEnterGroupEvent(event)) continue;
    if (best == null || score(event) > score(best)) best = event;
  }
  return best;
}

/// An event that opens its chant collections, the one with the most of them.
Future<GroupEvent?> _pickChantsEvent(ProviderContainer container) async {
  final result =
      await container
          .read(groupProfileRepositoryProvider)
          .getCurrentAndUpcomingEvents();
  final listed = result.fold((f) => fail('events: ${f.message}'), (e) => e);
  GroupEvent? best;
  for (final row in listed.take(40)) {
    final event = await _readEvent(container, row.id);
    if (event == null || isGroupEventPast(event)) continue;
    final chants = event.practiceCollectionIds.length;
    if (chants > (best?.practiceCollectionIds.length ?? 0)) best = event;
  }
  return best;
}

/// Makes every chant collection fail to load, as with no connection, until
/// the returned function is called.
VoidCallback _failChants(ProviderContainer container) {
  final interceptors = container.read(dioProvider).interceptors;
  final failing = InterceptorsWrapper(
    onRequest: (options, handler) {
      if (options.method != 'GET' ||
          !options.path.contains('/recitation-collections/')) {
        return handler.next(options);
      }
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );
    },
  );
  interceptors.insert(0, failing);
  return () => interceptors.remove(failing);
}

/// Asks the phone itself whether it keeps its screen on.
Future<void> _expectScreenStaysOn(bool on, String where) async {
  expect(await WakelockPlus.enabled, on, reason: 'the screen stays on $where');
  debugPrint('E2E: screen ${on ? 'stays on' : 'may lock'} $where');
}

void main() {
  initBinding();

  testWidgets('join an event, and crawl it', (tester) async {
    addTearDown(printCrawlReport);
    final container = await launchApp(tester);
    final router = container.read(appRouterProvider);
    final blocked = _blockPrayers(container);
    final finishing = _countFinishing(container);
    // Before onboarding, while every event is listed.
    await waitFor(tester, onboardingStart, timeout: 30, reason: 'onboarding');
    final event = await _pickEvent(container);
    if (event == null) {
      // In the report too: a skipped test counts as passed.
      debugPrint('REPORT:Event crawl SKIPPED: no event to open on this server');
      markTestSkipped('no event to open on this server');
      return;
    }
    debugPrint('E2E: event ${event.id} "${event.title}"');
    await enterAsGuest(tester, name: 'Event crawler', allTraditions: true);
    await wait(tester, 2);
    // As the app shows them: Tolgee can have changed any of them.
    final l10n = tester.element(mainTabs).l10n;
    Future<void> leave() => container
        .read(groupProfileRepositoryProvider)
        .leaveGroupEvent(event.id);
    // A run that was stopped midway leaves this phone's guest joined.
    if ((await _readEvent(container, event.id))?.isJoined ?? false) {
      await leave();
    }
    addTearDown(leave);

    final path = AppRoutes.groupEventPath(event.id);
    final page = find.byType(GroupEventScreen);
    final room = find.byType(EventRoom);
    final join = find.widgetWithText(FilledButton, l10n.join);
    final modeSwitch = find.byType(GroupEventModeSwitch);
    final pill = find.byType(EventRoomTabPill);

    String topLocation() =>
        router.routerDelegate.currentConfiguration.last.matchedLocation;

    // The event, opened over Home as from a list.
    Future<void> openPage() async {
      if (topLocation() == path && room.hitTestable().evaluate().isNotEmpty) {
        return;
      }
      router.go(AppRoutes.home);
      await wait(tester, 1);
      unawaited(router.push(path));
      await waitFor(tester, page, reason: 'the event');
      await waitFor(tester, room, timeout: 40, reason: 'the event, open');
      await wait(tester, 2);
    }

    // Before joining: the event itself, with Join under it.
    await openPage();
    await shot('crawl-event-not-joined');
    expect(join, findsOneWidget);
    await _expectScreenStaysOn(true, 'looking around');
    await crawlScreen(
      tester,
      'Event, not joined',
      skip: {l10n.join, l10n.player_fullscreen},
      restore: openPage,
      maxTaps: 25,
    );
    expect(
      (await _readEvent(container, event.id))?.isJoined,
      isFalse,
      reason: 'looking around joins no one',
    );

    // Join leaves the person where they are.
    await openPage();
    await tapIt(tester, join, settle: 3);
    final joinedBy = DateTime.now().add(const Duration(seconds: 20));
    while (join.evaluate().isNotEmpty && DateTime.now().isBefore(joinedBy)) {
      await wait(tester, 0.5);
    }
    expect(join, findsNothing, reason: 'no Join once joined');
    expect(room, findsOneWidget);
    await wait(tester, 4);
    await shot('crawl-event-joined');
    await _expectScreenStaysOn(true, 'once joined');

    // Inside: every way of following it, and every tab.
    List<GroupEventMode> modesShown() =>
        modeSwitch.evaluate().isEmpty
            ? const [GroupEventMode.text]
            : tester.widget<GroupEventModeSwitch>(modeSwitch).modes;
    GroupEventMode modeShown() =>
        modeSwitch.evaluate().isEmpty
            ? GroupEventMode.text
            : tester.widget<GroupEventModeSwitch>(modeSwitch).mode;
    List<EventRoomTabPill> tabsShown() =>
        tester.widgetList<EventRoomTabPill>(pill).toList();
    Finder tabNamed(String label) => find.byWidgetPredicate(
      (w) => w is EventRoomTabPill && w.label == label,
    );
    final modeLabels = {
      GroupEventMode.text: l10n.event_live_tab_text,
      GroupEventMode.video: l10n.event_live_video_mode,
      GroupEventMode.audio: l10n.event_live_audio_mode,
    };
    final roomSkips = {
      // They pray for, post or change a request.
      l10n.event_prayer_pray,
      l10n.event_prayer_request_button,
      l10n.event_prayer_voice_start,
      l10n.event_prayer_mark_accomplished,
      l10n.event_prayer_mark_active,
      // Tapped by the test itself.
      ...modeLabels.values,
      l10n.event_live_tab_text,
      l10n.event_room_plan,
      l10n.event_prayer_requests,
      l10n.player_fullscreen,
    };

    // The tabs come once the text is in; an event with one thing to show has
    // none.
    Future<void> waitForTabs() async {
      final end = DateTime.now().add(const Duration(seconds: 30));
      while (pill.evaluate().isEmpty && DateTime.now().isBefore(end)) {
        await wait(tester, 0.5);
      }
    }

    // Lets the server answer a finished chant, on which the event closes.
    Future<void> waitForFinishing() async {
      if (finishing() == 0) return;
      final end = DateTime.now().add(const Duration(seconds: 30));
      while (finishing() > 0 && DateTime.now().isBefore(end)) {
        await wait(tester, 0.2);
      }
      await wait(tester, 1);
    }

    // The event on top, in [mode] and on [tab]: a tap that left it, opened a
    // day's task or a verse, or scrolled its bar away, is undone.
    Future<void> openRoom({GroupEventMode? mode, String? tab}) async {
      if (room.hitTestable().evaluate().isEmpty) {
        await openPage();
      }
      final sheet = find.byType(ReaderVerseSheet);
      if (sheet.evaluate().isNotEmpty) {
        await tapIt(
          tester,
          find.descendant(of: sheet, matching: find.byTooltip('Close')),
        );
      }
      if (tab != null && tabNamed(tab).evaluate().isEmpty) {
        // A task of the day is open in the tabs' place.
        await tapIt(
          tester,
          find.descendant(of: room, matching: find.byTooltip(l10n.back)),
          settle: 1,
        );
      }
      if (mode != null && modeShown() != mode) {
        if (modeSwitch.hitTestable().evaluate().isEmpty) {
          await tester.drag(room, const Offset(0, 200), warnIfMissed: false);
          await wait(tester, 0.6);
        }
        await tapIt(
          tester,
          find.descendant(
            of: modeSwitch,
            matching: find.byTooltip(modeLabels[mode]!),
          ),
          settle: 3,
        );
        expect(modeShown(), mode);
      }
      if (tab != null &&
          tabNamed(tab).evaluate().isNotEmpty &&
          !tester.widget<EventRoomTabPill>(tabNamed(tab)).selected) {
        await tapIt(tester, tabNamed(tab), settle: 2);
        expect(tester.widget<EventRoomTabPill>(tabNamed(tab)).selected, isTrue);
      }
    }

    final modes = modesShown();
    debugPrint('E2E: event modes ${modes.map((m) => m.name).join(', ')}');
    for (final mode in modes) {
      await openRoom(mode: mode);
      await waitForTabs();
      final tabs = [for (final tab in tabsShown()) tab.label];
      debugPrint('E2E: event ${mode.name} tabs ${tabs.join(', ')}');
      await shot('crawl-event-${mode.name}');
      // The text is where people read, so every tab is crawled there; the
      // video and the sound sit over the same tabs, so once is enough.
      final crawled =
          mode == GroupEventMode.text && tabs.isNotEmpty ? tabs : [null];
      for (final tab in crawled) {
        Future<void> open() => openRoom(mode: mode, tab: tab);
        await open();
        if (tab != null) await shot('crawl-event-${mode.name}-$tab');
        await crawlScreen(
          tester,
          tab == null ? 'Event ${mode.name}' : 'Event ${mode.name}: $tab',
          skip: roomSkips,
          restore: open,
          afterTap: waitForFinishing,
          maxTaps: 18,
        );
      }
      await openRoom(mode: mode);
      await _expectScreenStaysOn(true, 'following by ${mode.name}');
    }

    // Full screen and back, when the video has its button.
    if (modes.contains(GroupEventMode.video)) {
      await openRoom(mode: GroupEventMode.video);
      final enter = find.byTooltip(l10n.player_fullscreen).hitTestable();
      if (enter.evaluate().isEmpty) {
        debugPrint('E2E: no full screen button (video not playing)');
      } else {
        await tapIt(tester, enter, settle: 3);
        await shot('crawl-event-fullscreen');
        final exit = find.byTooltip(l10n.player_exit_fullscreen);
        await waitFor(tester, exit, reason: 'the way out of full screen');
        expect(tester.takeException(), isNull);
        Navigator.of(tester.element(exit)).pop();
        await wait(tester, 2);
        // The page is laid out once before the phone is upright again, and
        // the video alone is higher than a phone on its side.
        final turning = tester.takeException();
        if (turning != null) expect('$turning', contains('overflowed'));
        expect(exit, findsNothing);
        expect(room, findsOneWidget);
        await _expectScreenStaysOn(true, 'after full screen');
      }
    }

    // Opened again, it is on what was last picked, without Join.
    final last = modes.last;
    await openRoom(mode: last);
    router.go(AppRoutes.home);
    await wait(tester, 1);
    await _expectScreenStaysOn(false, 'outside the event');
    await openPage();
    await wait(tester, 1);
    await shot('crawl-event-again');
    expect(join, findsNothing);
    expect(modeShown(), last, reason: 'it opens on what was last picked');

    // While it is on, its row in Group events goes straight in, and Back
    // returns to the list.
    final joined = await _readEvent(container, event.id);
    expect(joined?.isJoined, isTrue, reason: 'the server has us joined');
    if (joined!.isLiveAt(DateTime.now()) && canEnterGroupEvent(joined)) {
      router.go(AppRoutes.home);
      await wait(tester, 1);
      unawaited(router.push('/home/group-events'));
      final list = find.byType(GroupEventsScreen);
      final row = find.byWidgetPredicate(
        (w) => w is GroupEventListTile && w.event.id == event.id,
      );
      await waitFor(tester, row, timeout: 20, reason: 'the event in the list');
      await shot('crawl-event-row');
      await tapIt(
        tester,
        find.descendant(of: row.first, matching: find.text(event.title.trim())),
        settle: 3,
      );
      await waitFor(
        tester,
        room,
        timeout: 40,
        reason: 'the event from its row',
      );
      expect(modeShown(), last);
      await tapIt(
        tester,
        find.descendant(of: room, matching: find.byTooltip(l10n.back)),
        settle: 2,
      );
      expect(list.hitTestable(), findsOneWidget);
    }

    // Leaving, from its info, brings Join back.
    await openPage();
    await tapIt(tester, find.byTooltip(l10n.event_info_button), settle: 2);
    await shot('crawl-event-info');
    await tapIt(tester, find.text(l10n.connect_event_leave), settle: 1);
    await shot('crawl-event-leave');
    await tapIt(tester, find.text(l10n.connect_event_leave).last, settle: 3);
    await waitFor(tester, join, reason: 'Join after leaving');
    expect(room, findsOneWidget);

    // Chants that do not load: it says so and offers Retry.
    final chants = await _pickChantsEvent(container);
    if (chants == null) {
      debugPrint('REPORT:Missing chants SKIPPED: no event with chants');
    } else {
      debugPrint(
        'E2E: chants event ${chants.id} "${chants.title}", '
        '${chants.practiceCollectionIds.length} collections',
      );
      Future<void> leaveChants() => container
          .read(groupProfileRepositoryProvider)
          .leaveGroupEvent(chants.id);
      if (chants.isJoined) await leaveChants();
      addTearDown(leaveChants);
      final loadAgain = _failChants(container);
      addTearDown(loadAgain);
      router.go(AppRoutes.home);
      await wait(tester, 1);
      // The crawl may have saved them, and saved ones open without the server.
      await container
          .read(screenCacheStoreProvider)
          .removeWhere((key) => key.contains('group_recitation_collection'));
      unawaited(router.push(AppRoutes.groupEventPath(chants.id)));
      await waitFor(tester, page, reason: 'the event with chants');
      final retry = find.widgetWithText(FilledButton, l10n.retry);
      await waitFor(tester, retry, timeout: 20, reason: 'Retry');
      expect(find.text(l10n.event_room_chants_missing), findsOneWidget);
      expect(room, findsNothing, reason: 'no event without its chants');
      await shot('crawl-event-chants-missing');
      loadAgain();
      await tapIt(tester, retry, settle: 3);
      await waitFor(tester, room, timeout: 40, reason: 'the event, on Retry');
      await wait(tester, 3);
      expect(find.text(l10n.event_room_chants_missing), findsNothing);
      await shot('crawl-event-chants-loaded');
      debugPrint('REPORT:Missing chants: said so, and Retry opened the event');
    }

    expect(crawlErrors(), isEmpty, reason: 'taps that threw or overflowed');
    expect(blocked, isEmpty, reason: 'a tap prayed or posted: skip its button');
  }, timeout: const Timeout(Duration(minutes: 30)));
}
