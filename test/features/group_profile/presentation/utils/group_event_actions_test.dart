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
  group('canEnterGroupEvent', () {
    test('a plan, series or collection opens, whatever the format', () {
      for (final format in ['hybrid', 'online', 'offline']) {
        expect(canEnterGroupEvent(_event(format)), isTrue, reason: format);
      }
      expect(
        canEnterGroupEvent(
          const GroupEvent(
            id: 'e1',
            groupId: 'g1',
            locationId: 'l1',
            series: _series,
          ),
        ),
        isTrue,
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
      expect(canEnterGroupEvent(event), isTrue);
    });

    test('nothing opens with neither', () {
      expect(canEnterGroupEvent(_event('hybrid', hasPuja: false)), isFalse);
      expect(canEnterGroupEvent(_event('online', hasPuja: false)), isFalse);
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
}
