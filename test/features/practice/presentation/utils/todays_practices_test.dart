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

  List<String> at(int hour, [int minute = 0, RoutineData? data]) => [
    for (final practice in todaysPractices(
      data ?? routine,
      DateTime(2026, 12, 28, hour, minute),
      limit: 3,
    ))
      practice.item.id,
  ];

  test('before the first session, starts from it', () {
    expect(at(5), ['sit', 'tara', 'mani']);
  });

  test('a session stays until the next one starts', () {
    expect(at(7), ['sit', 'tara', 'mani']);
    expect(at(15, 59), ['sit', 'tara', 'mani']);
    expect(at(16), ['mani', 'walk', 'night']);
  });

  test('late in the day, fills up with earlier ones of today', () {
    expect(at(22), ['mani', 'walk', 'night']);
  });

  test('a short routine shows whole, whatever the time', () {
    final short = RoutineData(
      blocks: [
        _block(20, ['night']),
        _block(7, ['sit']),
      ],
    );
    expect(at(5, 0, short), ['sit', 'night']);
    expect(at(23, 0, short), ['sit', 'night']);
  });

  test('gives each its session and place in the sorted routine', () {
    final last =
        todaysPractices(routine, DateTime(2026, 12, 28, 22), limit: 3).last;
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
    expect(at(8, 0, newer), isEmpty);
    expect(hasPracticesToOpen(routine), isTrue);
  });
}
