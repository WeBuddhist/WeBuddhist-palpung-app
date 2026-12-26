import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz;

GroupEvent _event({
  DateTime? start,
  DateTime? end,
  String? timezone,
  bool isRecurring = false,
  DateTime? occurrence,
}) => GroupEvent(
  id: 'e1',
  groupId: 'g1',
  startDate: start,
  endDate: end,
  timezone: timezone,
  isRecurring: isRecurring,
  occurrenceDate: occurrence,
);

void main() {
  setUpAll(tz.initializeTimeZones);

  final l10n = lookupAppLocalizations(const Locale('en'));
  String? label(GroupEvent event, DateTime now) =>
      groupEventStatusLabel(l10n, event, now);

  group('ongoing', () {
    test('counts days by the calendar of the event, not of the reader', () {
      final event = _event(
        start: DateTime.parse('2026-12-25T00:00:00Z'),
        end: DateTime.parse('2027-01-03T09:00:00Z'),
        timezone: 'Asia/Taipei',
      );
      String? at(String now) => label(event, DateTime.parse(now));

      expect(at('2026-12-25T00:00:00Z'), 'Day 1 of 10');
      // 23:59 on the 25th in Taipei, then midnight.
      expect(at('2026-12-25T15:59:00Z'), 'Day 1 of 10');
      expect(at('2026-12-25T16:00:00Z'), 'Day 2 of 10');
      expect(at('2027-01-03T08:59:00Z'), 'Day 10 of 10');
    });

    test('a one-day event has no days to count', () {
      final event = _event(
        start: DateTime.parse('2026-12-26T02:00:00Z'),
        end: DateTime.parse('2026-12-26T11:00:00Z'),
        timezone: 'Asia/Kolkata',
      );
      expect(label(event, DateTime.parse('2026-12-26T05:00:00Z')), 'Ongoing');
    });

    test('an end at midnight belongs to the day before', () {
      // Whole days in Kolkata: the 26th, and the 26th to the 27th.
      final oneDay = _event(
        start: DateTime.parse('2026-12-25T18:30:00Z'),
        end: DateTime.parse('2026-12-26T18:30:00Z'),
        timezone: 'Asia/Kolkata',
      );
      final twoDays = _event(
        start: DateTime.parse('2026-12-25T18:30:00Z'),
        end: DateTime.parse('2026-12-27T18:30:00Z'),
        timezone: 'Asia/Kolkata',
      );
      expect(label(oneDay, DateTime.parse('2026-12-26T05:00:00Z')), 'Ongoing');
      expect(
        label(twoDays, DateTime.parse('2026-12-27T05:00:00Z')),
        'Day 2 of 2',
      );
      // On the stroke of midnight the event is just not over yet.
      expect(
        label(twoDays, DateTime.parse('2026-12-27T18:30:00Z')),
        'Day 2 of 2',
      );
    });

    test('a clock change does not lose a day', () {
      final event = _event(
        start: DateTime.parse('2026-03-07T14:00:00Z'),
        end: DateTime.parse('2026-03-09T20:00:00Z'),
        timezone: 'America/New_York',
      );
      expect(
        label(event, DateTime.parse('2026-03-09T14:00:00Z')),
        'Day 3 of 3',
      );
    });

    test('an unknown zone counts on the clock of the reader', () {
      final event = _event(
        start: DateTime(2026, 12, 25, 9),
        end: DateTime(2026, 12, 27, 18),
        timezone: 'Nowhere/Here',
      );
      expect(label(event, DateTime(2026, 12, 26, 12)), 'Day 2 of 3');
    });

    test('a repeating event counts the days of the session that is on', () {
      final event = _event(
        start: DateTime.parse('2026-01-01T03:00:00Z'),
        end: DateTime.parse('2026-01-03T10:00:00Z'),
        timezone: 'Asia/Kolkata',
        isRecurring: true,
        occurrence: DateTime.parse('2026-12-25T03:00:00Z'),
      );
      expect(
        label(event, DateTime.parse('2026-12-26T05:00:00Z')),
        'Day 2 of 3',
      );
    });
  });

  group('upcoming', () {
    final now = DateTime(2026, 12, 26, 10);
    String? starting(DateTime start) => label(_event(start: start), now);

    test('minutes within the hour, never zero', () {
      expect(
        starting(now.add(const Duration(seconds: 5))),
        'Starts in 1 minute',
      );
      expect(
        starting(now.add(const Duration(minutes: 1))),
        'Starts in 1 minute',
      );
      expect(
        starting(now.add(const Duration(minutes: 1, seconds: 1))),
        'Starts in 2 minutes',
      );
      expect(
        starting(now.add(const Duration(minutes: 59))),
        'Starts in 59 minutes',
      );
      expect(
        starting(now.add(const Duration(minutes: 59, seconds: 30))),
        'Starts in 1 hour',
      );
    });

    test('hours later the same day', () {
      expect(starting(DateTime(2026, 12, 26, 11)), 'Starts in 1 hour');
      expect(starting(DateTime(2026, 12, 26, 11, 45)), 'Starts in 2 hours');
      expect(starting(DateTime(2026, 12, 26, 15)), 'Starts in 5 hours');
      expect(starting(DateTime(2026, 12, 26, 23, 59)), 'Starts in 14 hours');
    });

    test('tomorrow is the next day, however few hours away', () {
      expect(starting(DateTime(2026, 12, 27)), 'Tomorrow');
      expect(starting(DateTime(2026, 12, 27, 23, 59)), 'Tomorrow');
      final late = DateTime(2026, 12, 26, 23, 50);
      expect(label(_event(start: DateTime(2026, 12, 27, 3)), late), 'Tomorrow');
      // Within the hour the minutes say more.
      expect(
        label(_event(start: DateTime(2026, 12, 27, 0, 10)), late),
        'Starts in 20 minutes',
      );
    });

    test('then days, counted by the calendar', () {
      expect(starting(DateTime(2026, 12, 28)), 'In 2 days');
      expect(starting(DateTime(2026, 12, 28, 23)), 'In 2 days');
      expect(starting(DateTime(2027, 1, 6, 17, 30)), 'In 11 days');
      expect(starting(DateTime(2027, 12, 26, 9)), 'In 365 days');
    });

    test('a repeating event says when its next session is', () {
      final event = _event(
        start: DateTime(2026, 1, 1, 9),
        end: DateTime(2026, 1, 1, 10),
        isRecurring: true,
        occurrence: DateTime(2026, 12, 29, 9),
      );
      expect(label(event, now), 'In 3 days');
    });
  });

  group('ended', () {
    final end = DateTime(2025, 6, 1, 12);
    final event = _event(start: DateTime(2025, 6, 1, 9), end: end);
    String? after(Duration ago) => label(event, end.add(ago));

    test('from just now to years', () {
      expect(after(const Duration(seconds: 1)), 'Ended just now');
      expect(after(const Duration(minutes: 59)), 'Ended just now');
      expect(after(const Duration(hours: 1)), 'Ended 1 hour ago');
      expect(
        after(const Duration(hours: 23, minutes: 59)),
        'Ended 23 hours ago',
      );
      expect(after(const Duration(days: 1)), 'Ended 1 day ago');
      expect(after(const Duration(days: 6, hours: 23)), 'Ended 6 days ago');
      expect(after(const Duration(days: 7)), 'Ended 1 week ago');
      expect(after(const Duration(days: 55)), 'Ended 7 weeks ago');
      expect(after(const Duration(days: 60)), 'Ended 8 weeks ago');
      expect(after(const Duration(days: 61)), 'Ended 2 months ago');
      expect(after(const Duration(days: 364)), 'Ended 11 months ago');
      expect(after(const Duration(days: 365)), 'Ended 1 year ago');
      expect(after(const Duration(days: 800)), 'Ended 2 years ago');
    });

    test('without an end, from the start', () {
      final event = _event(start: DateTime(2026, 12, 26, 8));
      expect(label(event, DateTime(2026, 12, 26, 11)), 'Ended 3 hours ago');
    });
  });

  test('plays, shortened as the language does', () {
    String plays(int count, [String locale = 'en']) =>
        groupEventPlaysLabel(l10n, count, locale);
    expect(plays(0), '0 plays');
    expect(plays(1), '1 play');
    expect(plays(340), '340 plays');
    expect(plays(1240), '1.2K plays');
    expect(plays(123456), '123.5K plays');
    expect(plays(2500000), '2.5M plays');
    expect(plays(25000, 'zh'), '2.5万 plays');
  });

  group('nothing to say', () {
    test('without a date', () {
      expect(label(_event(), DateTime(2026)), isNull);
    });

    test('a repeating event whose known session is over', () {
      final event = _event(
        start: DateTime(2026, 12, 1, 9),
        end: DateTime(2026, 12, 1, 10),
        isRecurring: true,
      );
      expect(label(event, DateTime(2026, 12, 26)), isNull);
    });
  });
}
