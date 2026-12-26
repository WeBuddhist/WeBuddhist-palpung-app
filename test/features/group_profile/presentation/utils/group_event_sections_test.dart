import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_sections.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 26, 10);

GroupEvent _event(
  String id, {
  int? startsIn,
  int lasts = 1,
  bool isRecurring = false,
}) {
  final start = startsIn == null ? null : _now.add(Duration(hours: startsIn));
  return GroupEvent(
    id: id,
    groupId: 'g1',
    startDate: start,
    endDate: start?.add(Duration(hours: lasts)),
    isRecurring: isRecurring,
  );
}

List<(GroupEventPhase, String)> _sections(List<GroupEvent> events) => [
  for (final section in groupEventSections(events, _now))
    (section.phase, section.events.map((event) => event.id).join(' ')),
];

void main() {
  test('ongoing, upcoming, then ended newest first', () {
    expect(
      _sections([
        _event('ended-old', startsIn: -90),
        _event('soon', startsIn: 2),
        _event('ended-new', startsIn: -5),
        _event('later', startsIn: 200),
        _event('on-since-noon', startsIn: -1, lasts: 5),
        _event('on-for-days', startsIn: -50, lasts: 100),
      ]),
      [
        (GroupEventPhase.ongoing, 'on-for-days on-since-noon'),
        (GroupEventPhase.upcoming, 'soon later'),
        (GroupEventPhase.ended, 'ended-new ended-old'),
      ],
    );
  });

  test('ended ones go by when they ended, not when they began', () {
    expect(
      _sections([
        _event('short', startsIn: -48, lasts: 1),
        _event('long', startsIn: -300, lasts: 290),
      ]),
      [(GroupEventPhase.ended, 'long short')],
    );
  });

  test('events without a known next date close Upcoming, in their order', () {
    expect(
      _sections([
        _event('undated-1'),
        _event('repeating-over', startsIn: -100, isRecurring: true),
        _event('undated-2'),
        _event('dated', startsIn: 100),
      ]),
      [(GroupEventPhase.upcoming, 'dated undated-1 repeating-over undated-2')],
    );
  });

  test('an event on two pages shows once', () {
    expect(_sections([_event('a', startsIn: -5), _event('a', startsIn: -5)]), [
      (GroupEventPhase.ended, 'a'),
    ]);
  });

  test('no events, no sections', () => expect(_sections([]), isEmpty));
}
