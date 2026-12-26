import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/home/domain/utils/home_event_groups.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 26, 12);

  /// Runs from [from] to [to] days away from [now].
  GroupEvent event(
    String id,
    int from,
    int to, {
    bool joined = false,
    bool? liveNow,
  }) => GroupEvent(
    id: id,
    groupId: 'g-$id',
    startDate: now.add(Duration(days: from)),
    endDate: now.add(Duration(days: to)),
    isJoined: joined,
    liveNow: liveNow,
  );

  List<String> ids(List<GroupEvent> events) => [for (final e in events) e.id];

  test('splits ongoing from upcoming by start, ended ones in neither', () {
    final groups = HomeEventGroups.at([
      event('later', 6, 7),
      event('ended', -5, -1),
      event('on', -1, 8),
      event('soon', 2, 8),
      event('on-longer', -3, 8),
    ], now);

    expect(ids(groups.ongoing), ['on-longer', 'on']);
    expect(ids(groups.upcoming), ['soon', 'later']);
  });

  test('the user\'s own events come first in their group', () {
    final groups = HomeEventGroups.at(
      [
        event('a', 1, 2),
        event('b', 2, 3, joined: true),
        event('c', 3, 4, joined: true),
        event('on', -2, 2),
        event('on-mine', -1, 2, joined: true),
      ],
      now,
      isOwn: (event) => event.isJoined,
    );

    expect(ids(groups.ongoing), ['on-mine', 'on']);
    expect(ids(groups.upcoming), ['b', 'c', 'a']);
  });

  test('a live event is left out, and none comes twice', () {
    final groups = HomeEventGroups.at(
      [
        event('live', -1, 2),
        event('early', 1, 2, liveNow: true),
        event('on', -1, 2),
        event('on', -1, 2),
      ],
      now,
      liveIds: {'live', 'early'},
    );

    expect(ids(groups.ongoing), ['on']);
    expect(groups.upcoming, isEmpty);
  });

  test('without a date an event is upcoming, after the dated ones', () {
    final groups = HomeEventGroups.at([
      const GroupEvent(id: 'undated', groupId: 'g'),
      event('soon', 2, 3),
    ], now);

    expect(ids(groups.upcoming), ['soon', 'undated']);
  });

  test('an event that ends or starts changes group as time goes by', () {
    final events = [event('a', -1, 1), event('b', 2, 4)];

    final later = HomeEventGroups.at(events, now.add(const Duration(days: 3)));

    expect(ids(later.ongoing), ['b']);
    expect(later.upcoming, isEmpty);
    expect(
      HomeEventGroups.at(events, now.add(const Duration(days: 9))).isEmpty,
      isTrue,
    );
  });
}
