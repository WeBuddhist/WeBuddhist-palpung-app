import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_space_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/recently_opened_events.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How often Home reads today's live events again while it shows them:
/// streams start and stop when they like, and only the server knows.
const homeLiveEventsRefreshInterval = Duration(minutes: 2);

/// The time Home and its list of events go by, a minute apart: sessions and
/// events start and end while they stay open.
final homeClockProvider = Provider.autoDispose<DateTime>((ref) {
  final timer = Timer(const Duration(minutes: 1), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return DateTime.now();
});

/// Today's events that are live now, public ones included. Read for guests
/// and signed-out people too: the endpoint is open to everyone.
final todayLiveEventsProvider = FutureProvider.autoDispose<List<GroupEvent>>((
  ref,
) async {
  // Someone else's session is in other spaces, and has joined other events.
  ref.watch(authProvider.select((auth) => auth.hasSession));
  final language = ref.watch(contentLanguageProvider);

  final timer = Timer(homeLiveEventsRefreshInterval, ref.invalidateSelf);
  ref.onDispose(timer.cancel);

  final result = await ref
      .watch(groupProfileRepositoryProvider)
      .getLiveEvents(language: language);
  return result.fold((_) {
    // One failed read must not take a stream off Home. What the server said
    // before is old by now, so the events shown stay by their schedule. Not
    // after a new session or language: those were read for another.
    final shown = ref.state.isRefreshing ? ref.state.valueOrNull : null;
    final now = DateTime.now();
    return [
      for (final event in shown ?? const <GroupEvent>[])
        if (event.isLiveAt(now)) event,
    ];
  }, (events) => events);
});

/// The spaces the user is a member of.
final _joinedSpaceIdsProvider = Provider.autoDispose<Set<String>>(
  (ref) => {
    for (final space in ref.watch(joinedSpacesProvider).spaces) space.id,
  },
);

/// Today's live events in the order Home shows them, see [liveEventsInOrder].
final homeLiveEventsProvider =
    Provider.autoDispose<AsyncValue<List<GroupEvent>>>((ref) {
      final joinedSpaceIds = ref.watch(_joinedSpaceIdsProvider);
      final recentlyOpened = ref.watch(recentlyOpenedEventsProvider);
      return ref
          .watch(todayLiveEventsProvider)
          .whenData(
            (events) => liveEventsInOrder(
              events,
              recentlyOpened: recentlyOpened,
              joinedSpaceIds: joinedSpaceIds,
            ),
          );
    });

/// [homeLiveEventsProvider]'s events that are on air now, looked at again
/// every minute: one the server cannot tell about ends by its schedule while
/// Home stays open. Empty while they load. The live section shows these.
final homeLiveNowProvider = Provider.autoDispose<List<GroupEvent>>((ref) {
  final now = ref.watch(homeClockProvider);
  return [
    for (final event
        in ref.watch(homeLiveEventsProvider).valueOrNull ??
            const <GroupEvent>[])
      if (event.isOnAirAt(now)) event,
  ];
});

/// Whether the user has joined one of the events live now. Then Home leads
/// with Live Events, all of them; otherwise they come after what is the
/// user's own.
final homeJoinedLiveNowProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(homeLiveNowProvider).any((event) => event.isJoined),
);

/// How long Home waits to learn whether a session is live before it shows
/// the verse of the day on top anyway: a slow network shouldn't leave the top
/// of Home as a placeholder.
const homeLiveSettleTimeout = Duration(seconds: 3);

/// Whether Home knows yet if a session is live: today's events are read (or
/// failed) and the spaces the user is in are known. Until then Home holds a
/// placeholder where the verse of the day goes, so the verse doesn't show on
/// top and then move below Live Events when a session turns up.
final homeLiveSettledProvider = Provider.autoDispose<bool>((ref) {
  final events = ref.watch(homeLiveEventsProvider);
  if (!events.hasValue && !events.hasError) return false;
  return !ref.watch(joinedSpacesProvider.select((spaces) => spaces.isLoading));
});

/// Whether the user is part of [event]: they joined it, or are a member of
/// its space.
bool isOwnEvent(GroupEvent event, {required Set<String> joinedSpaceIds}) =>
    event.isJoined || joinedSpaceIds.contains(event.groupId);

/// [events] with the most recently opened first, by [recentlyOpened]. Those
/// never opened follow: the ones the user joined, then those of
/// [joinedSpaceIds], then the others, each with the latest to start first.
@visibleForTesting
List<GroupEvent> liveEventsInOrder(
  List<GroupEvent> events, {
  required List<String> recentlyOpened,
  required Set<String> joinedSpaceIds,
}) {
  int openedRank(GroupEvent event) {
    final index = recentlyOpened.indexOf(event.id);
    return index < 0 ? recentlyOpened.length : index;
  }

  int ownRank(GroupEvent event) =>
      event.isJoined
          ? 0
          : isOwnEvent(event, joinedSpaceIds: joinedSpaceIds)
          ? 1
          : 2;

  final start = DateTime.utc(0);
  return [...events]..sort((a, b) {
    final byOpened = openedRank(a).compareTo(openedRank(b));
    if (byOpened != 0) return byOpened;
    final byOwn = ownRank(a).compareTo(ownRank(b));
    if (byOwn != 0) return byOwn;
    final byStart = (b.startDate ?? start).compareTo(a.startDate ?? start);
    // The same order at every read, so that no card changes places.
    return byStart != 0 ? byStart : a.id.compareTo(b.id);
  });
}
