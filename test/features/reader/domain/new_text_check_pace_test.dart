import 'package:flutter_pecha/features/reader/domain/new_text_check_pace.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime(2026, 12, 25, 9);

  /// The minutes of the hour at which a check is made, asked for every ten
  /// seconds, when each comes to [result].
  List<int> checksOf(NewTextCheckPace pace, NewTextCheck result) => [
    for (var second = 0; second < 3600; second += 10)
      if (pace.take(start.add(Duration(seconds: second))))
        () {
          pace.heard(result);
          return second ~/ 60;
        }(),
  ];

  test('checks that find nothing new wait longer each time', () {
    expect(checksOf(NewTextCheckPace(), NewTextCheck.same), [
      0, 1, 6, 21, 36, 51, //
    ]);
  });

  test('checks that get no answer go on every minute', () {
    expect(checksOf(NewTextCheckPace(), NewTextCheck.noAnswer), [
      for (var minute = 0; minute < 60; minute++) minute,
    ]);
  });

  test('a newer version found starts it over', () {
    final pace = NewTextCheckPace();
    for (final minute in [0, 1]) {
      expect(pace.take(start.add(Duration(minutes: minute))), isTrue);
      pace.heard(NewTextCheck.same);
    }
    expect(pace.take(start.add(const Duration(minutes: 2))), isFalse);
    pace.heard(NewTextCheck.newer);
    expect(pace.take(start.add(const Duration(minutes: 2))), isTrue);
  });
}
