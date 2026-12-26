import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';

/// [events] in the order a list shows them at [now]: ongoing, upcoming, then
/// ended. A phase without events is left out.
///
/// Ongoing and upcoming go by start, soonest first, with the ones whose next
/// date is not known last; ended ones go newest first.
List<({GroupEventPhase phase, List<GroupEvent> events})> groupEventSections(
  Iterable<GroupEvent> events,
  DateTime now,
) {
  final byPhase = {
    for (final phase in const [
      GroupEventPhase.ongoing,
      GroupEventPhase.upcoming,
      GroupEventPhase.ended,
    ])
      phase: <GroupEvent>[],
  };
  final seen = <String>{};
  for (final event in events) {
    // Two pages can both carry an event, when one was added in between.
    if (seen.add(event.id)) byPhase[event.phaseAt(now)]!.add(event);
  }

  DateTime? start(GroupEvent event) => event.nextStart;
  DateTime? comingStart(GroupEvent event) {
    final next = event.nextStart;
    return next == null || next.isBefore(now) ? null : next;
  }

  _sort(byPhase[GroupEventPhase.ongoing]!, start);
  _sort(byPhase[GroupEventPhase.upcoming]!, comingStart);
  _sort(
    byPhase[GroupEventPhase.ended]!,
    (event) => event.endDate ?? event.startDate,
    newestFirst: true,
  );
  return [
    for (final MapEntry(:key, :value) in byPhase.entries)
      if (value.isNotEmpty) (phase: key, events: value),
  ];
}

/// Undated events go last. Equal ones keep their order, which [List.sort]
/// does not promise.
void _sort(
  List<GroupEvent> events,
  DateTime? Function(GroupEvent event) date, {
  bool newestFirst = false,
}) {
  final keyed = [
    for (final (index, event) in events.indexed)
      (index: index, date: date(event), event: event),
  ];
  keyed.sort((a, b) {
    final (dateA, dateB) = (a.date, b.date);
    final int byDate;
    if (dateA == null || dateB == null) {
      byDate = (dateA == null ? 1 : 0) - (dateB == null ? 1 : 0);
    } else {
      byDate = newestFirst ? dateB.compareTo(dateA) : dateA.compareTo(dateB);
    }
    return byDate != 0 ? byDate : a.index.compareTo(b.index);
  });
  events.setAll(0, keyed.map((entry) => entry.event));
}
