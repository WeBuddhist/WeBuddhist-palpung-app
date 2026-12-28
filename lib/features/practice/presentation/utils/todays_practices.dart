import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';

/// One practice of today: an item of a routine session, with the session and
/// its place in the time-sorted routine, which analytics reports.
typedef TodaysPractice =
    ({RoutineItem item, RoutineBlock block, int blockIndex});

/// Whether [routine] has a practice this app can open.
bool hasPracticesToOpen(RoutineData routine) =>
    routine.blocks.any((block) => block.items.any(_canOpen));

/// At most [limit] of today's practices to show at [now], in the order of
/// their time.
///
/// They start from the session on now, the last one whose time has come: it
/// stays until the next one starts, as the app does not know whether it was
/// done. Late in the day, when fewer are left than fit, earlier ones of today
/// fill the room rather than tomorrow's.
List<TodaysPractice> todaysPractices(
  RoutineData routine,
  DateTime now, {
  required int limit,
}) {
  final nowMinutes = now.hour * 60 + now.minute;
  final all = <TodaysPractice>[
    for (final (index, block) in routine.sortedByTime.blocks.indexed)
      for (final item in block.items)
        if (_canOpen(item)) (item: item, block: block, blockIndex: index),
  ];
  if (all.isEmpty) return const [];
  final current =
      all
          .lastWhere(
            (practice) => practice.block.timeInMinutes <= nowMinutes,
            orElse: () => all.first,
          )
          .blockIndex;
  final first = all.indexWhere((practice) => practice.blockIndex == current);
  final lastStart = all.length > limit ? all.length - limit : 0;
  return all.skip(first < lastStart ? first : lastStart).take(limit).toList();
}

/// An unknown type was written by a newer app: nothing here can open it.
bool _canOpen(RoutineItem item) => item.type != RoutineItemType.unknown;
