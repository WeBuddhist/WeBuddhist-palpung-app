import 'dart:async';

import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_attendance_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_collection_prefetch.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Joins [event], which also makes the user a member of its space, for
/// someone who came for it: from onboarding or from a link, as the event
/// page's Join does. Right when they attend it, also when they already did.
Future<Either<Failure, void>> joinEventAndItsSpace(
  ProviderContainer container,
  GroupEvent event,
) async {
  if (event.isJoined) return const Right(null);
  final participation = groupEventJoinParticipation(event);
  final result = await joinGroupEventEnsuringGroupMembership(
    container: container,
    event: event,
    participationType: participation,
  );
  if (result.isRight()) {
    container
        .read(groupEventAnalyticsProvider)
        .eventAttended(
          eventId: event.id,
          groupId: event.groupId,
          participation: participation,
        );
    unawaited(fetchEventCollectionsAhead(container, event));
    // The event page, open or about to be, shows the user as attending.
    container.invalidate(groupEventDetailProvider(event.id));
    container.invalidate(groupEventParticipantsProvider(event.id));
    if (event.groupId.isNotEmpty) {
      container.invalidate(groupEventsProvider(event.groupId));
    }
  }
  return result;
}
