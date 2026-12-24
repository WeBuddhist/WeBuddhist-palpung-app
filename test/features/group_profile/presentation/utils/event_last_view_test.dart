import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../reader/fakes/fake_local_storage.dart';

void main() {
  final now = DateTime(2026, 12, 24, 10);

  GroupEventMode start({
    String format = 'hybrid',
    bool chat = true,
    bool online = false,
    bool begun = true,
    GroupEventMode? last,
  }) => eventStartMode(
    event: GroupEvent(
      id: 'e1',
      groupId: 'g1',
      eventFormat: format,
      chatEnabled: chat,
      startDate: now.add(Duration(hours: begun ? -1 : 1)),
    ),
    online: online,
    last: last,
    now: now,
  );

  test('once begun: the text, or the video for an online attendee', () {
    expect(start(), GroupEventMode.text);
    expect(start(online: true), GroupEventMode.video);
  });

  test('before the start: the countdown, where there is something to do', () {
    expect(start(begun: false), GroupEventMode.video);
    expect(start(begun: false, chat: false), GroupEventMode.text);
    expect(start(begun: false, format: 'offline'), GroupEventMode.text);
  });

  test('what was picked last comes first', () {
    expect(
      start(online: true, last: GroupEventMode.text),
      GroupEventMode.text,
    );
    expect(
      start(begun: false, last: GroupEventMode.audio),
      GroupEventMode.audio,
    );
  });

  test('the pick is kept on the phone, for its own event', () async {
    final storage = FakeLocalStorage();
    EventLastView(storage).save('e1', GroupEventMode.audio);

    final reopened = EventLastView(storage);
    expect(reopened.of('e1'), isNull);
    await reopened.load('e1');
    await reopened.load('e2');
    expect(reopened.of('e1'), GroupEventMode.audio);
    expect(reopened.of('e2'), isNull);

    reopened.forget('e1');
    expect(reopened.of('e1'), isNull);
    expect(storage.values, isEmpty);
  });
}
