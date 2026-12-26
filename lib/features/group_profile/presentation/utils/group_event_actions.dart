import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';

/// Whether the event has anything to open: a plan, a series or a
/// recitation collection to read, or a stream to watch.
bool canEnterGroupEvent(GroupEvent event) =>
    event.hasPuja || GroupEventLiveUtils.videoIdOf(event) != null;

/// What Join sends: a hybrid event is joined in person, until the person
/// opens its video or sound. The server fills in a single format.
GroupEventParticipationType? groupEventJoinParticipation(GroupEvent event) =>
    isGroupEventHybrid(event) ? GroupEventParticipationType.offline : null;
