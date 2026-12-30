import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_events_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_event_card.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/home/domain/utils/home_event_groups.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_event_groups_provider.dart';
import 'package:flutter_pecha/features/home/presentation/utils/home_analytics.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_section_heading.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// "Ongoing Events" and "Upcoming Events" on Home: the first few of each,
/// and "See all" into the full list. Events in the live carousel are not
/// repeated. A group with nothing in it does not show, nor does the section
/// while it loads or when it fails.
class HomeMyEventsSection extends ConsumerStatefulWidget {
  const HomeMyEventsSection({super.key});

  @override
  ConsumerState<HomeMyEventsSection> createState() =>
      _HomeMyEventsSectionState();
}

class _HomeMyEventsSectionState extends ConsumerState<HomeMyEventsSection> {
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
      groups.upcoming.length < homeEventsShownCount &&
      state.hasLoaded &&
      state.hasMore &&
      state.error == null &&
      state.events.isNotEmpty &&
      state.events.length < _maxRead;

  @override
  Widget build(BuildContext context) {
    final provider = myConnectEventsProvider(homeEventsFilter);
    final state = ref.watch(provider);
    final groups = ref.watch(homeEventGroupsProvider);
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
    if (events.isNotEmpty) HomeSectionHeading(title: title, onSeeAll: _seeAll),
    for (final (index, event) in events.take(homeEventsShownCount).indexed) ...[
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
