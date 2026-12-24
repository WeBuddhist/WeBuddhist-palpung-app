import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';

/// A button in the event page's action row.
enum GroupEventAction {
  /// Opens the in-person plan page read-only, without joining.
  viewInPerson,

  /// Opens the online plan page (live stream on top) read-only.
  viewOnline,

  /// Joins an event with nothing to open yet; the person stays on the page.
  join,

  /// Joins and goes straight in, in the format on the button.
  joinInPerson,
  joinOnline,
  practiceInPerson,
  practiceOnline,
}

/// Whether the event has anything to open once joined: a plan, a series or a
/// recitation collection to read, or a stream to watch.
bool canEnterGroupEvent(GroupEvent event) =>
    event.hasPuja || GroupEventLiveUtils.videoIdOf(event) != null;

/// The event page's buttons, in display order. Before joining there is one
/// Join per format, and it goes straight in; once joined, the practice
/// buttons open the event again. After the event, everyone gets view buttons
/// that open the plan read-only. Leaving lives in the ⋮ menu.
List<GroupEventAction> groupEventActionsFor(
  GroupEvent event, {
  required bool isAttending,
  required bool isPast,
}) {
  final hybrid = isGroupEventHybrid(event);
  final online = hybrid || isGroupEventOnline(event);
  final inPerson = hybrid || !isGroupEventOnline(event);

  if (isPast) {
    return [
      if (event.hasPuja && inPerson) GroupEventAction.viewInPerson,
      if (event.hasPuja && online) GroupEventAction.viewOnline,
    ];
  }

  if (!canEnterGroupEvent(event)) {
    return isAttending ? const [] : const [GroupEventAction.join];
  }
  if (isAttending) {
    return [
      if (inPerson) GroupEventAction.practiceInPerson,
      if (online) GroupEventAction.practiceOnline,
    ];
  }
  return [
    if (inPerson) GroupEventAction.joinInPerson,
    if (online) GroupEventAction.joinOnline,
  ];
}

/// The ⋮ menu only holds "Leave event", which the page allows while the
/// event is still on.
bool showsGroupEventMenu({required bool isAttending, required bool isPast}) =>
    isAttending && !isPast;
