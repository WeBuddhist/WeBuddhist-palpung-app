import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/widgets/minute_builder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('every builder follows the minute; the timer ends with them', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 26, 10);
    MinuteBuilder.clock = () => now;
    addTearDown(() => MinuteBuilder.clock = DateTime.now);

    Widget minute(String name) => MinuteBuilder(
      builder:
          (_, now) =>
              Text('$name ${now.minute}', textDirection: TextDirection.ltr),
    );
    await tester.pumpWidget(Column(children: [minute('a'), minute('b')]));
    expect(find.text('a 0'), findsOneWidget);

    now = DateTime(2026, 12, 26, 10, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('a 1'), findsOneWidget);
    expect(find.text('b 1'), findsOneWidget);

    // One goes, the other keeps the time.
    await tester.pumpWidget(Column(children: [minute('a')]));
    now = DateTime(2026, 12, 26, 10, 2);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('a 2'), findsOneWidget);

    // All gone: a timer left behind would fail the test here.
    await tester.pumpWidget(const SizedBox());
  });
}
