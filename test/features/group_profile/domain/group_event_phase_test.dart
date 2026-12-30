import 'package:flutter_pecha/features/group_profile/data/models/group_event_model.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

void main() {
  // Without it the daily hours are read in the computer's own time zone.
  setUpAll(tz_data.initializeTimeZones);

  final now = DateTime.utc(2026, 12, 26, 4, 30);

  GroupEvent event({
    DateTime? start,
    DateTime? end,
    bool recurring = false,
    DateTime? occurrence,
    bool? liveNow,
    String? startTime,
    String? endTime,
  }) => GroupEvent(
    id: 'e',
    groupId: 'g',
    startDate: start,
    endDate: end,
    isRecurring: recurring,
    occurrenceDate: occurrence,
    liveNow: liveNow,
    timezone: 'UTC',
    startTime: startTime,
    endTime: endTime,
  );

  group('phaseAt', () {
    test('follows the dates, not the daily hours', () {
      final tenDays = event(
        start: DateTime.utc(2026, 12, 25),
        end: DateTime.utc(2027, 1, 3, 9),
        startTime: '08:00',
        endTime: '17:00',
      );
      expect(tenDays.isLiveAt(now), isFalse);
      expect(tenDays.phaseAt(now), GroupEventPhase.ongoing);
    });

    test('before the start, at it, and after the end', () {
      final day = event(
        start: DateTime.utc(2026, 12, 26, 8),
        end: DateTime.utc(2026, 12, 26, 10),
      );
      expect(day.phaseAt(now), GroupEventPhase.upcoming);
      expect(
        day.phaseAt(DateTime.utc(2026, 12, 26, 8)),
        GroupEventPhase.ongoing,
      );
      expect(
        day.phaseAt(DateTime.utc(2026, 12, 26, 10, 1)),
        GroupEventPhase.ended,
      );
    });

    test('without dates it is upcoming', () {
      expect(event().phaseAt(now), GroupEventPhase.upcoming);
    });

    test('a repeating event goes by its next session and never ends', () {
      final monthly = event(
        start: DateTime.utc(2026, 11, 1, 4),
        end: DateTime.utc(2026, 11, 1, 6),
        recurring: true,
        occurrence: DateTime.utc(2026, 12, 26, 4),
      );
      expect(monthly.phaseAt(now), GroupEventPhase.ongoing);
      expect(
        monthly.phaseAt(DateTime.utc(2026, 12, 26, 3)),
        GroupEventPhase.upcoming,
      );
      expect(
        monthly.phaseAt(DateTime.utc(2026, 12, 26, 7)),
        GroupEventPhase.upcoming,
      );
    });
  });

  group('isOnAirAt', () {
    final start = DateTime.utc(2026, 12, 25);
    final end = DateTime.utc(2027, 1, 3);

    test('the server wins over the schedule', () {
      expect(
        event(start: start, end: end, liveNow: false).isOnAirAt(now),
        isFalse,
      );
      expect(
        event(start: end, end: end, liveNow: true).isOnAirAt(now),
        isTrue,
      );
    });

    test('goes by the schedule when the server cannot tell', () {
      expect(event(start: start, end: end).isOnAirAt(now), isTrue);
      expect(event(start: end, end: end).isOnAirAt(now), isFalse);
    });
  });

  test('live_now is read from the API, null included', () {
    GroupEvent read(Object? liveNow) =>
        GroupEventModel.fromJson({
          'id': 'e',
          'group_id': 'g',
          'live_now': liveNow,
        }).toEntity();
    expect(read(true).liveNow, isTrue);
    expect(read(false).liveNow, isFalse);
    expect(read(null).liveNow, isNull);
  });
}
