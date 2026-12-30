import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_collection_prefetch.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_enrollment_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_provider.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/plan_list_view.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_plans_model.dart';
import 'package:flutter_pecha/features/plans/domain/entities/plan.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plans_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/recitation/data/models/recitation_live_position.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Why an event did not open on all it has; another try can help.
enum EventOpeningProblem { chantsMissing, notLoaded }

/// What an event opens on. Finding it out writes nothing: see
/// [findEventOpening].
sealed class EventOpening {
  const EventOpening();

  /// How the analytics name it; null when there is nothing to enter.
  GroupEventLiveTarget? get target;
}

/// Nothing to read or watch: what the event is. [problem] when there should
/// have been something.
class EventInfoOpening extends EventOpening {
  const EventInfoOpening({this.problem});

  final EventOpeningProblem? problem;

  @override
  GroupEventLiveTarget? get target => null;
}

/// The room of an event with a plan, its own or its series' first.
class EventPlanOpening extends EventOpening {
  const EventPlanOpening({
    required this.plan,
    required this.userPlan,
    required this.day,
    required this.online,
    this.seriesId,
    this.livePosition,
  });

  final Plan plan;

  /// The plan as the person's own, for once they take part in its series.
  final UserPlansModel userPlan;
  final int day;
  final bool online;
  final String? seriesId;
  final RecitationLivePosition? livePosition;

  @override
  GroupEventLiveTarget get target =>
      seriesId != null
          ? GroupEventLiveTarget.series
          : GroupEventLiveTarget.plan;
}

/// The room of an event without a plan: its chants, if it has any, and its
/// stream.
class EventCollectionOpening extends EventOpening {
  const EventCollectionOpening({
    required this.collections,
    required this.online,
  });

  final List<GroupRecitationCollection> collections;
  final bool online;

  @override
  GroupEventLiveTarget get target =>
      collections.isEmpty
          ? GroupEventLiveTarget.stream
          : GroupEventLiveTarget.collection;
}

/// How someone who joined [event] attends: in person in a hybrid one, until
/// they open its video or sound.
GroupEventParticipationType participationOf(GroupEvent event) =>
    event.myParticipationType ??
    (isGroupEventOnline(event)
        ? GroupEventParticipationType.online
        : GroupEventParticipationType.offline);

/// Whether [event] is followed online. Someone who has not [joined] looks in
/// from elsewhere, so they get the video of any event that has one.
bool _followsOnline(GroupEvent event, {required bool joined}) =>
    joined
        ? participationOf(event) == GroupEventParticipationType.online
        : isGroupEventOnline(event) ||
            GroupEventLiveUtils.videoIdOf(event) != null;

/// What [event] opens on at [now]: its plan, its chants or its stream, or
/// what it is about when it has none, or when they cannot be read, as a
/// private space's by a guest. Only reads: joining, enrolling and the like
/// are the caller's.
///
/// A finished event opens on the first day that was recorded, with the
/// recording on top, or on the text when there is none.
///
/// When some chants do not load it says so, for another try; that one opens
/// [evenIfMissing], with the others: a collection that never loads must not
/// keep anyone out of the event.
///
/// [fromLive]: they come from its stream, see [EventEntry.live].
///
/// Takes the container, as the page can be left meanwhile.
Future<EventOpening> findEventOpening(
  ProviderContainer container,
  GroupEvent event, {
  required bool joined,
  required DateTime now,
  bool evenIfMissing = false,
  bool fromLive = false,
}) async {
  if (!canEnterGroupEvent(event)) return const EventInfoOpening();
  final over = event.isOverAt(now);
  final hasVideo = GroupEventLiveUtils.videoIdOf(event) != null;
  // Without a plan, the recordings of a finished event are its own links.
  final online =
      over
          ? hasVideo
          : _followsOnline(event, joined: joined) ||
              fromLive &&
                  hasVideo &&
                  event.isOnAirAt(now) &&
                  container.read(eventLastViewProvider).of(event.id) == null;

  EventOpening withoutText(EventOpeningProblem? problem) =>
      hasVideo && (problem == null || evenIfMissing)
          ? EventCollectionOpening(collections: const [], online: online)
          : EventInfoOpening(problem: problem);

  final seriesId = event.series?.id ?? event.seriesId;
  final planId = event.plan?.id ?? event.planId;
  if (seriesId != null || planId != null) {
    final either =
        seriesId != null
            ? (await container.read(
              seriesByIdProvider(seriesId).future,
            )).map((series) => series.plans.firstOrNull)
            : await container.read(planByIdFutureProvider(planId!).future);
    final plan = either.fold((_) => null, (plan) => plan);
    if (plan == null) {
      return withoutText(
        either.fold(
          (failure) =>
              _isRefusal(failure) ? null : EventOpeningProblem.notLoaded,
          (_) => null,
        ),
      );
    }

    // Prefer the enrolled plan so flexible plans keep their saved start date.
    final auth = container.read(authProvider);
    final enrolled =
        auth.isLoggedIn && !auth.isGuest
            ? container
                .read(myPlansPaginatedProvider)
                .plans
                .where((p) => p.id == plan.id)
                .firstOrNull
            : null;
    final userPlan = enrolled ?? userPlanFromCatalogPlan(plan);
    if (over) {
      final recorded = await _firstRecordedDay(
        container,
        plan.id,
        plan.totalDays,
        seriesId: seriesId,
      );
      return EventPlanOpening(
        plan: plan,
        userPlan: userPlan,
        day: recorded ?? 1,
        online: recorded != null,
        seriesId: seriesId,
      );
    }
    return EventPlanOpening(
      plan: plan,
      userPlan: userPlan,
      day: selectedDayForStart(userPlan.effectiveStartDate, userPlan.totalDays),
      online: online,
      seriesId: seriesId,
      livePosition: await _livePositionInPlan(
        container,
        event,
        online: online,
        joined: joined,
        now: now,
      ),
    );
  }

  if (event.practiceCollectionIds.isEmpty) return withoutText(null);
  final (:collections, :missing) = await loadEventCollections(container, event);
  if (missing && !evenIfMissing) {
    return const EventInfoOpening(problem: EventOpeningProblem.chantsMissing);
  }
  if (collections.isEmpty) {
    return withoutText(missing ? EventOpeningProblem.chantsMissing : null);
  }
  return EventCollectionOpening(collections: collections, online: online);
}

/// It is gone, or not for this person: asking again gives the same answer.
bool _isRefusal(Failure failure) =>
    failure is NotFoundFailure || failure is AuthorizationFailure;

/// Puts the person in the event's series, which they read as their own from
/// then on. Null when they are, else why not. Only for someone who joined.
Future<SeriesEnrollmentFailure?> enrolInEventSeries(
  ProviderContainer container,
  String seriesId,
) async {
  final enrollments = await container.read(
    userSeriesEnrollmentsProvider.future,
  );
  if (enrollments.contains(seriesId)) return null;
  // Held while it runs: nothing else listens to it.
  final enrollment = container.listen(
    seriesEnrollmentProvider(seriesId),
    (_, _) {},
  );
  try {
    final enrolled =
        await container
            .read(seriesEnrollmentProvider(seriesId).notifier)
            .enroll();
    if (enrolled) return null;
    final state = enrollment.read();
    return state is SeriesEnrollmentFailure
        ? state
        : const SeriesEnrollmentFailure(UnknownFailure('Not enrolled'));
  } finally {
    enrollment.close();
  }
}

/// Where the live recitation is, for someone about to read along with a plan
/// or series: it opens on that text even when it is not in the plan's day. An
/// event's collections find it on their one page.
Future<RecitationLivePosition?> _livePositionInPlan(
  ProviderContainer container,
  GroupEvent event, {
  required bool online,
  required bool joined,
  required DateTime now,
}) async {
  if (!event.isLiveAt(now)) return null;
  final mode = eventStartMode(
    event: event,
    online: online,
    last: joined ? container.read(eventLastViewProvider).of(event.id) : null,
    now: now,
  );
  if (mode != GroupEventMode.text) return null;
  return currentLivePosition(container, event.id);
}

/// The first day of a finished event's plan with a recording, or null. When
/// it has none, the first in the other languages of [seriesId], each of which
/// has a plan of its own.
Future<int?> _firstRecordedDay(
  ProviderContainer container,
  String planId,
  int totalDays, {
  String? seriesId,
}) async {
  final repository = container.read(planDaysDomainRepositoryProvider);
  Future<List<PlanVideoModel>> videosOf(String planId, int day) async {
    final content = await repository.refreshDayContent(planId, day);
    return content.fold((_) => const [], (day) => day.videos);
  }

  // Held while searching; the page that opens reads the same plans.
  final plans =
      seriesId == null
          ? null
          : container.listen(
            seriesPlansByLanguageProvider(seriesId).future,
            (_, _) {},
          );
  // Asked for now, and none when the page is left before they load.
  final byLanguage = plans?.read().onError((_, _) => const {});
  try {
    return await EventReplays.firstRecordedDay(
      totalDays,
      (day) => videosOf(planId, day),
      otherwise:
          byLanguage == null
              ? null
              : (day) async {
                final videos = await Future.wait([
                  for (final plan in (await byLanguage).values)
                    if (plan.id != planId) videosOf(plan.id, day),
                ]);
                return videos.expand((list) => list).toList();
              },
    );
  } finally {
    plans?.close();
  }
}
