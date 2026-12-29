import 'package:flutter_pecha/features/community_home/domain/simple_practice.dart';
import 'package:flutter_test/flutter_test.dart';

SimplePractice _practice(String id, DateTime start, {int days = 10}) =>
    SimplePractice(planId: id, title: id, startDate: start, totalDays: days);

void main() {
  final practice = _practice('p', DateTime(2026, 5, 10));

  test('counts days from the start date', () {
    expect(practice.dayOn(DateTime(2026, 5, 9, 23, 59)), 0);
    expect(practice.isBeforeStart(DateTime(2026, 5, 9, 23, 59)), isTrue);
    expect(practice.dayOn(DateTime(2026, 5, 10)), 1);
    expect(practice.dayOn(DateTime(2026, 5, 12, 23, 59)), 3);
  });

  test('the last day still runs; the day after is over', () {
    expect(practice.dayOn(DateTime(2026, 5, 19, 22)), 10);
    expect(practice.isRunning(DateTime(2026, 5, 19, 22)), isTrue);
    expect(practice.isOver(DateTime(2026, 5, 20)), isTrue);
    expect(practice.dayOn(DateTime(2026, 5, 20)), 10);
  });

  test("today's practice is first, and an empty one is left out", () {
    final now = DateTime(2026, 5, 15);
    final ordered = inOrderOfUse([
      _practice('over', DateTime(2026, 4)),
      _practice('later', DateTime(2026, 7)),
      _practice('soon', DateTime(2026, 6)),
      _practice('running', DateTime(2026, 5, 10)),
      _practice('running, newer', DateTime(2026, 5, 14)),
      _practice('empty', DateTime(2026, 5, 14), days: 0),
    ], now);
    expect(ordered.map((p) => p.planId), [
      'running, newer',
      'running',
      'soon',
      'later',
      'over',
    ]);
  });

  test('with nothing running, the one that starts soonest is first', () {
    final ordered = inOrderOfUse([
      _practice('ended first', DateTime(2026, 2)),
      _practice('ended last', DateTime(2026, 4)),
      _practice('later', DateTime(2026, 7)),
      _practice('soon', DateTime(2026, 6)),
    ], DateTime(2026, 5, 15));
    expect(ordered.map((p) => p.planId), [
      'soon',
      'later',
      'ended last',
      'ended first',
    ]);
  });

  test('a one-day practice runs for that day only', () {
    final oneDay = _practice('one day', DateTime(2026, 5, 10), days: 1);
    expect(oneDay.isBeforeStart(DateTime(2026, 5, 9)), isTrue);
    expect(oneDay.isRunning(DateTime(2026, 5, 10, 23, 59)), isTrue);
    expect(oneDay.dayOn(DateTime(2026, 5, 10)), 1);
    expect(oneDay.isOver(DateTime(2026, 5, 11)), isTrue);
  });
}
