import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';

/// Home's events, split by where they are in their dates. Ended ones are in
/// neither group.
class HomeEventGroups {
  const HomeEventGroups({required this.ongoing, required this.upcoming});

  /// Splits [events] by their phase at [now], each event once. Those in
  /// [liveIds] are left out: the live carousel shows them already. In a group
  /// come the ones [isOwn] says the user is part of, then the others, each by
  /// start.
  factory HomeEventGroups.at(
    List<GroupEvent> events,
    DateTime now, {
    Set<String> liveIds = const {},
    bool Function(GroupEvent event)? isOwn,
  }) {
    final seen = {...liveIds};
    final byPhase = <GroupEventPhase, List<GroupEvent>>{};
    for (final event in events) {
      if (!seen.add(event.id)) continue;
      byPhase.putIfAbsent(event.phaseAt(now), () => []).add(event);
    }

    List<GroupEvent> sorted(GroupEventPhase phase) {
      final rows = [
        for (final (index, event)
            in (byPhase[phase] ?? const <GroupEvent>[]).indexed)
          (index, isOwn?.call(event) ?? false, event),
      ];
      rows.sort((a, b) {
        if (a.$2 != b.$2) return a.$2 ? -1 : 1;
        final byStart = _startOf(a.$3).compareTo(_startOf(b.$3));
        // The backend's order is kept between events that start together.
        return byStart != 0 ? byStart : a.$1 - b.$1;
      });
      return [for (final (_, _, event) in rows) event];
    }

    return HomeEventGroups(
      ongoing: sorted(GroupEventPhase.ongoing),
      upcoming: sorted(GroupEventPhase.upcoming),
    );
  }

  final List<GroupEvent> ongoing;
  final List<GroupEvent> upcoming;

  bool get isEmpty => ongoing.isEmpty && upcoming.isEmpty;

  // Without a date, last.
  static DateTime _startOf(GroupEvent event) =>
      event.nextStart ?? DateTime.utc(9999);
}
