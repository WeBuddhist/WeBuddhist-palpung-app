import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_actions.dart';
import 'package:flutter_test/flutter_test.dart';

const _series = GroupEventPracticeRef(id: 's1', name: '21 Taras');

GroupEvent _event(String format, {bool hasPuja = true}) => GroupEvent(
  id: 'e1',
  groupId: 'g1',
  eventFormat: format,
  series: hasPuja ? _series : null,
);

void main() {
  group('groupEventActionsFor, not joined', () {
    test('offers one Join on an upcoming hybrid event', () {
      expect(
        groupEventActionsFor(
          _event('hybrid'),
          isAttending: false,
          isPast: false,
        ),
        [GroupEventAction.joinAndEnter],
      );
    });

    test('offers its one Join on a single-format event', () {
      expect(
        groupEventActionsFor(
          _event('online'),
          isAttending: false,
          isPast: false,
        ),
        [GroupEventAction.joinAndEnter],
      );
      expect(
        groupEventActionsFor(
          _event('offline'),
          isAttending: false,
          isPast: false,
        ),
        [GroupEventAction.joinAndEnter],
      );
    });

    test('offers a plain Join when there is nothing to open', () {
      expect(
        groupEventActionsFor(
          _event('hybrid', hasPuja: false),
          isAttending: false,
          isPast: false,
        ),
        [GroupEventAction.join],
      );
    });

    test('a stream alone is enough to go in', () {
      const event = GroupEvent(
        id: 'e1',
        groupId: 'g1',
        eventFormat: 'online',
        youtube: [
          GroupEventLink(
            id: 'y1',
            type: 'youtube',
            url: 'https://youtu.be/BNDTusn8TO8',
          ),
        ],
      );
      expect(
        groupEventActionsFor(event, isAttending: false, isPast: false),
        [GroupEventAction.joinAndEnter],
      );
      expect(
        groupEventActionsFor(event, isAttending: true, isPast: false),
        [GroupEventAction.enter],
      );
    });

    test('keeps the views but drops Join once the event is over', () {
      expect(
        groupEventActionsFor(
          _event('hybrid'),
          isAttending: false,
          isPast: true,
        ),
        [GroupEventAction.viewInPerson, GroupEventAction.viewOnline],
      );
      expect(
        groupEventActionsFor(
          _event('online', hasPuja: false),
          isAttending: false,
          isPast: true,
        ),
        isEmpty,
      );
    });
  });

  group('groupEventActionsFor, joined', () {
    test('offers one Continue on an upcoming hybrid event', () {
      expect(
        groupEventActionsFor(
          _event('hybrid'),
          isAttending: true,
          isPast: false,
        ),
        [GroupEventAction.enter],
      );
    });

    test('offers it on a single-format event too', () {
      expect(
        groupEventActionsFor(
          _event('online'),
          isAttending: true,
          isPast: false,
        ),
        [GroupEventAction.enter],
      );
      expect(
        groupEventActionsFor(
          _event('offline'),
          isAttending: true,
          isPast: false,
        ),
        [GroupEventAction.enter],
      );
    });

    test('shows no buttons when there is no plan', () {
      expect(
        groupEventActionsFor(
          _event('hybrid', hasPuja: false),
          isAttending: true,
          isPast: false,
        ),
        isEmpty,
      );
    });

    test('shows the view buttons once the event is over', () {
      expect(
        groupEventActionsFor(
          _event('hybrid'),
          isAttending: true,
          isPast: true,
        ),
        [GroupEventAction.viewInPerson, GroupEventAction.viewOnline],
      );
      expect(
        groupEventActionsFor(
          _event('online', hasPuja: false),
          isAttending: true,
          isPast: true,
        ),
        isEmpty,
      );
    });
  });

  test('a hybrid event is joined in person, the rest as they are', () {
    expect(
      groupEventJoinParticipation(_event('hybrid')),
      GroupEventParticipationType.offline,
    );
    expect(groupEventJoinParticipation(_event('online')), isNull);
    expect(groupEventJoinParticipation(_event('offline')), isNull);
  });

  test('a row offers Continue to who joined, while the event is on', () {
    final now = DateTime(2026, 12, 24, 10);
    GroupEvent event({bool joined = true, bool hasPuja = true}) => GroupEvent(
      id: 'e1',
      groupId: 'g1',
      isJoined: joined,
      startDate: now.subtract(const Duration(hours: 1)),
      endDate: now.add(const Duration(hours: 1)),
      series: hasPuja ? _series : null,
    );
    expect(canContinueGroupEvent(event(), now), isTrue);
    expect(canContinueGroupEvent(event(joined: false), now), isFalse);
    expect(canContinueGroupEvent(event(hasPuja: false), now), isFalse);
    expect(
      canContinueGroupEvent(event(), now.add(const Duration(hours: 2))),
      isFalse,
    );
  });

  test('an event without a format but with a location can be joined', () {
    const event = GroupEvent(
      id: 'e1',
      groupId: 'g1',
      locationId: 'l1',
      series: _series,
    );
    expect(
      groupEventActionsFor(
        event,
        isAttending: false,
        isPast: false,
      ),
      [GroupEventAction.joinAndEnter],
    );
  });

  group('showsGroupEventMenu', () {
    test('only for an attendee of an event that is not over', () {
      expect(showsGroupEventMenu(isAttending: true, isPast: false), isTrue);
      expect(showsGroupEventMenu(isAttending: true, isPast: true), isFalse);
      expect(showsGroupEventMenu(isAttending: false, isPast: false), isFalse);
      expect(showsGroupEventMenu(isAttending: false, isPast: true), isFalse);
    });
  });
}
