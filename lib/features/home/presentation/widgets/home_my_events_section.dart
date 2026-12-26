import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_events_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_space_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_event_card.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/home/domain/utils/home_event_groups.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/utils/home_analytics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// "Ongoing Events" and "Upcoming Events" on Home: the first few of each,
/// and "See all" into the full list. Events in the live carousel are not
/// repeated. A group with nothing in it does not show, nor does the section
/// while it loads or when it fails.
class HomeMyEventsSection extends ConsumerStatefulWidget {
  const HomeMyEventsSection({super.key});

  /// How many events Home lists in a group before "See all".
  static const shownCount = 2;

  @override
  ConsumerState<HomeMyEventsSection> createState() =>
      _HomeMyEventsSectionState();
}

class _HomeMyEventsSectionState extends ConsumerState<HomeMyEventsSection> {
  static const _filter = ConnectEventFormatFilter.all;

  /// Home reads no further than this to find upcoming events.
  static const _maxRead = 100;

  // The design's gaps, on top of the cards' own padding.
  static const _betweenCards = 16.0;
  static const _betweenGroups = 28.0;
  static const _bottom = 24.0;

  void _seeAll() {
    ref
        .read(homeAnalyticsProvider)
        .cardTapped(section: HomeSection.groupEvents, targetId: 'see_all');
    context.pushNamed('home-group-events');
  }

  /// The backend lists events by start, so the ongoing ones come first and
  /// can fill the first page: reads on until there are upcoming ones to show.
  bool _needsMore(ConnectEventsState state, HomeEventGroups groups) =>
      groups.upcoming.length < HomeMyEventsSection.shownCount &&
      state.hasLoaded &&
      state.hasMore &&
      state.error == null &&
      state.events.isNotEmpty &&
      state.events.length < _maxRead;

  @override
  Widget build(BuildContext context) {
    final provider = myConnectEventsProvider(_filter);
    final state = ref.watch(provider);
    final liveNow = ref.watch(homeLiveNowProvider);
    final joinedSpaces = ref.watch(joinedSpacesProvider).spaces;
    final joinedSpaceIds = {for (final space in joinedSpaces) space.id};
    final groups = HomeEventGroups.at(
      state.events,
      ref.watch(homeClockProvider),
      liveIds: {for (final event in liveNow) event.id},
      isOwn: (event) => isOwnEvent(event, joinedSpaceIds: joinedSpaceIds),
    );
    // The list is made again when the content language or the session
    // changes, and a new one only reads what was saved: each asks for its
    // events once. Watched itself, as a new one can start in the same state
    // as the old. Asking again is free.
    ref.watch(provider.notifier);
    final needsMore = _needsMore(state, groups);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(provider.notifier);
      notifier.ensureLoaded();
      if (needsMore) notifier.loadMore();
    });
    if (groups.isEmpty) return const SizedBox.shrink();

    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: _bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._group(l10n.home_ongoing_events, groups.ongoing),
          if (groups.ongoing.isNotEmpty && groups.upcoming.isNotEmpty)
            const SizedBox(height: _betweenGroups),
          ..._group(l10n.home_upcoming_events, groups.upcoming),
        ],
      ),
    );
  }

  List<Widget> _group(String title, List<GroupEvent> events) => [
    if (events.isNotEmpty) _GroupHeading(title: title, onSeeAll: _seeAll),
    for (final (index, event)
        in events.take(HomeMyEventsSection.shownCount).indexed) ...[
      if (index > 0) const SizedBox(height: _betweenCards),
      ConnectEventCard(
        key: ValueKey(event.id),
        event: event,
        source: 'home_events',
        onOpened:
            () => ref
                .read(homeAnalyticsProvider)
                .cardTapped(
                  section: HomeSection.groupEvents,
                  targetId: event.id,
                  position: index,
                ),
      ),
    ],
  ];
}

/// A group's title, in the style of "Live Events", with "See all" at the end.
class _GroupHeading extends StatelessWidget {
  const _GroupHeading({required this.title, required this.onSeeAll});

  final String title;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final seeAllColor =
        isDark ? AppColors.textTertiaryDark : AppColors.textSecondary;
    final seeAll = context.l10n.see_all;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                strutStyle: context.tibetanStrutStyle(18, compact: true),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  height: 22 / 18,
                ),
              ),
            ),
          ),
          TextButton(
            onPressed: onSeeAll,
            style: TextButton.styleFrom(
              foregroundColor: seeAllColor,
              padding: const EdgeInsets.only(left: 16),
              minimumSize: const Size(44, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              alignment: Alignment.centerRight,
            ),
            child: Text(
              seeAll,
              semanticsLabel: '$seeAll, $title',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: seeAllColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
