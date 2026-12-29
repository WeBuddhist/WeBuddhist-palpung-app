import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';

/// One practice of today: an item of a routine session, with the session and
/// its place in the time-sorted routine, which analytics reports.
typedef TodaysPractice =
    ({RoutineItem item, RoutineBlock block, int blockIndex});

/// Whether [routine] has a practice this app can open.
bool hasPracticesToOpen(RoutineData routine) =>
    routine.blocks.any((block) => block.items.any(_canOpen));

/// All of today's practices, in the order of their time.
List<TodaysPractice> todaysPractices(RoutineData routine) => [
  for (final (index, block) in routine.sortedByTime.blocks.indexed)
    for (final item in block.items)
      if (_canOpen(item)) (item: item, block: block, blockIndex: index),
];

/// Where in [practices] the session on at [now] starts: the last one whose
/// time has come, or the first before any has. It stays until the next one
/// starts, as the app does not know whether it was done.
int currentPracticeIndex(List<TodaysPractice> practices, DateTime now) {
  final nowMinutes = now.hour * 60 + now.minute;
  final current = practices.lastIndexWhere(
    (practice) => practice.block.timeInMinutes <= nowMinutes,
  );
  if (current < 0) return 0;
  return practices.indexWhere(
    (practice) => practice.blockIndex == practices[current].blockIndex,
  );
}

/// An unknown type was written by a newer app: nothing here can open it.
bool _canOpen(RoutineItem item) => item.type != RoutineItemType.unknown;
