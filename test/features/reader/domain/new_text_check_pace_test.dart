import 'package:flutter_pecha/features/reader/domain/new_text_check_pace.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime(2026, 12, 25, 9);

  test('checks that find nothing wait longer each time', () {
    final pace = NewTextCheckPace();
    final made = [
      for (var second = 0; second < 3600; second += 10)
        if (pace.take(start.add(Duration(seconds: second)))) second ~/ 60,
    ];
    expect(made, [0, 1, 6, 21, 36, 51]);
  });

  test('a newer version found starts it over', () {
    final pace = NewTextCheckPace();
    expect(pace.take(start), isTrue);
    expect(pace.take(start.add(const Duration(minutes: 1))), isTrue);
    pace.foundNew();
    expect(pace.take(start.add(const Duration(minutes: 2))), isTrue);
  });
}
