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

  /// Joins and goes straight in.
  joinAndEnter,

  /// Opens a joined event again, at the person's last view.
  enter,
}

/// Whether the event has anything to open once joined: a plan, a series or a
/// recitation collection to read, or a stream to watch.
bool canEnterGroupEvent(GroupEvent event) =>
    event.hasPuja || GroupEventLiveUtils.videoIdOf(event) != null;

/// What Join sends: a hybrid event is joined in person, until the person
/// opens its video or sound. The server fills in a single format.
GroupEventParticipationType? groupEventJoinParticipation(GroupEvent event) =>
    isGroupEventHybrid(event) ? GroupEventParticipationType.offline : null;

/// Whether an event's row offers Continue: joined, on now, and with
/// something to open.
bool canContinueGroupEvent(GroupEvent event, DateTime now) =>
    event.isJoined && event.isLiveAt(now) && canEnterGroupEvent(event);

/// The event page's buttons, in display order. Before joining there is one
/// Join, which goes straight in; once joined, Continue opens the event
/// again. How to follow it is picked inside. After the event, everyone gets
/// view buttons that open the plan read-only. Leaving lives in the ⋮ menu.
List<GroupEventAction> groupEventActionsFor(
  GroupEvent event, {
  required bool isAttending,
  required bool isPast,
}) {
  if (isPast) {
    final hybrid = isGroupEventHybrid(event);
    final online = hybrid || isGroupEventOnline(event);
    final inPerson = hybrid || !isGroupEventOnline(event);
    return [
      if (event.hasPuja && inPerson) GroupEventAction.viewInPerson,
      if (event.hasPuja && online) GroupEventAction.viewOnline,
    ];
  }

  if (!canEnterGroupEvent(event)) {
    return isAttending ? const [] : const [GroupEventAction.join];
  }
  return [
    if (isAttending)
      GroupEventAction.enter
    else
      GroupEventAction.joinAndEnter,
  ];
}

/// The ⋮ menu only holds "Leave event", which the page allows while the
/// event is still on.
bool showsGroupEventMenu({required bool isAttending, required bool isPast}) =>
    isAttending && !isPast;
