import 'package:flutter/material.dart';
import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/todays_practices.dart';
import 'package:flutter_test/flutter_test.dart';

RoutineBlock _block(
  int hour,
  List<String> items, {
  RoutineItemType type = RoutineItemType.recitation,
}) => RoutineBlock(
  id: 'block-$hour',
  time: TimeOfDay(hour: hour, minute: 0),
  items: [for (final id in items) RoutineItem(id: id, title: id, type: type)],
);

void main() {
  // Out of order on purpose.
  final routine = RoutineData(
    blocks: [
      _block(20, ['night']),
      _block(7, ['sit', 'tara']),
      _block(12, const []),
      _block(16, ['mani', 'walk']),
    ],
  );

  List<String> ids(RoutineData data) => [
    for (final practice in todaysPractices(data)) practice.item.id,
  ];

  /// The practice the session on now starts with.
  String at(int hour, [int minute = 0]) {
    final practices = todaysPractices(routine);
    final now = DateTime(2026, 12, 28, hour, minute);
    return practices[currentPracticeIndex(practices, now)].item.id;
  }

  test('are all of today, in the order of their time', () {
    expect(ids(routine), ['sit', 'tara', 'mani', 'walk', 'night']);
  });

  test('before the first session, the first is next', () {
    expect(at(5), 'sit');
  });

  test('a session stays until the next one starts', () {
    expect(at(7), 'sit');
    // The one at 12 has nothing in it.
    expect(at(15, 59), 'sit');
    expect(at(16), 'mani');
    expect(at(23), 'night');
  });

  test('gives each its session and place in the sorted routine', () {
    final last = todaysPractices(routine).last;
    expect(last.block.id, 'block-20');
    expect(last.blockIndex, 3);
  });

  test('leaves out what this version cannot open', () {
    final newer = RoutineData(
      blocks: [
        _block(7, ['new'], type: RoutineItemType.unknown),
      ],
    );
    expect(hasPracticesToOpen(newer), isFalse);
    expect(ids(newer), isEmpty);
    expect(hasPracticesToOpen(routine), isTrue);
  });
}
