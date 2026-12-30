import 'package:flutter_pecha/features/connect/presentation/providers/connect_events_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_space_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/home/domain/utils/home_event_groups.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The list Home's "Ongoing Events" and "Upcoming Events" are read from.
const homeEventsFilter = ConnectEventFormatFilter.all;

/// How many events Home lists in a group before "See all".
const homeEventsShownCount = 2;

/// The user's events by group, without those in the live carousel. Empty
/// while they load; asking for them is up to the section that shows them.
final homeEventGroupsProvider = Provider.autoDispose<HomeEventGroups>((ref) {
  final joinedSpaceIds = {
    for (final space in ref.watch(joinedSpacesProvider).spaces) space.id,
  };
  return HomeEventGroups.at(
    ref.watch(
      myConnectEventsProvider(homeEventsFilter).select((s) => s.events),
    ),
    ref.watch(homeClockProvider),
    liveIds: {for (final event in ref.watch(homeLiveNowProvider)) event.id},
    isOwn: (event) => isOwnEvent(event, joinedSpaceIds: joinedSpaceIds),
  );
});

/// The events that have a card above "From the community": live, ongoing or
/// upcoming. The feed leaves these out. Those only "See all" shows are not
/// among them.
final homeListedEventIdsProvider = Provider.autoDispose<Set<String>>((ref) {
  final groups = ref.watch(homeEventGroupsProvider);
  return {
    for (final event in ref.watch(homeLiveNowProvider)) event.id,
    for (final event in groups.ongoing.take(homeEventsShownCount)) event.id,
    for (final event in groups.upcoming.take(homeEventsShownCount)) event.id,
  };
});
