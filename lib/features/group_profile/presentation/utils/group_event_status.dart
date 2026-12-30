import 'dart:math' as math;

import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/utils/event_live_window.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:intl/intl.dart';

/// The line on an event's card that says where the event is in time at [now]:
/// "Day 2 of 10", "Starts in 5 hours", "Ended 3 hours ago". Null when there is
/// nothing to say: an event without a date, or a repeating one whose known
/// session is over and whose next is not known yet.
String? groupEventStatusLabel(
  AppLocalizations l10n,
  GroupEvent event,
  DateTime now,
) {
  final start = event.nextStart;
  if (start == null) return null;
  switch (event.phaseAt(now)) {
    case GroupEventPhase.upcoming:
      return now.isBefore(start) ? _startsLabel(l10n, start, now) : null;
    case GroupEventPhase.ongoing:
      final (:day, :total) = groupEventDayAt(event, now);
      return total > 1
          ? l10n.event_status_day_of(day, total)
          : l10n.event_status_ongoing;
    case GroupEventPhase.ended:
      return _endedLabel(l10n, now.difference(event.endDate ?? start));
  }
}

/// "1.2K plays", "1 play": how often a recording was played. [locale] is one
/// `intl` knows, see `intlFormatLocale`.
String groupEventPlaysLabel(AppLocalizations l10n, int count, String locale) {
  final format = NumberFormat.compact(locale: locale)
    ..maximumFractionDigits = 1;
  return l10n.event_plays(count, format.format(count));
}

/// Which of its days an ongoing event is on at [now], counted by the calendar
/// where the event is held.
({int day, int total}) groupEventDayAt(GroupEvent event, DateTime now) {
  final start = event.nextStart;
  final firstStart = event.startDate;
  final firstEnd = event.endDate;
  if (start == null || firstStart == null || firstEnd == null) {
    return (day: 1, total: 1);
  }
  // A repeating event's dates are its first session's.
  final end = start.add(firstEnd.difference(firstStart));
  final startDay = inEventZone(start, event.timezone);
  final lastDay = lastDayOfRange(startDay, inEventZone(end, event.timezone));
  final total = math.max(1, _calendarDays(startDay, lastDay) + 1);
  final day = _calendarDays(startDay, inEventZone(now, event.timezone)) + 1;
  return (day: day.clamp(1, total), total: total);
}

/// The last calendar day of an event that ends at [end]. One that ends as the
/// clock strikes midnight ends on the day before. Both in the same zone.
DateTime lastDayOfRange(DateTime start, DateTime end) {
  final endsAtMidnight =
      end.hour == 0 &&
      end.minute == 0 &&
      end.second == 0 &&
      end.millisecond == 0 &&
      end.microsecond == 0;
  return endsAtMidnight && end.isAfter(start)
      ? DateTime(end.year, end.month, end.day - 1)
      : end;
}

/// "Tomorrow" is the reader's, as is the date under this line.
String _startsLabel(AppLocalizations l10n, DateTime start, DateTime now) {
  final left = start.difference(now);
  final minutes = (left.inSeconds / 60).ceil();
  if (minutes < 60) return l10n.event_status_in_minutes(math.max(1, minutes));
  final days = _calendarDays(now.toLocal(), start.toLocal());
  return switch (days) {
    0 => l10n.event_status_in_hours((left.inMinutes / 60).round()),
    1 => l10n.event_status_tomorrow,
    _ => l10n.event_status_in_days(days),
  };
}

String _endedLabel(AppLocalizations l10n, Duration ago) {
  final days = ago.inDays;
  if (ago.inHours < 1) return l10n.event_status_ended_just_now;
  if (days < 1) return l10n.event_status_ended_hours(ago.inHours);
  if (days < 7) return l10n.event_status_ended_days(days);
  // Weeks up to two months: "7 weeks ago" says more than "1 month ago".
  if (days < 61) return l10n.event_status_ended_weeks(days ~/ 7);
  if (days < 365) return l10n.event_status_ended_months(days * 12 ~/ 365);
  return l10n.event_status_ended_years(days ~/ 365);
}

/// Midnights between two dates, whatever the clock changes in between.
int _calendarDays(DateTime from, DateTime to) =>
    DateTime.utc(
      to.year,
      to.month,
      to.day,
    ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
