import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_signal_providers.dart';
import 'package:flutter_pecha/features/home/presentation/home_screen_constants.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_live_events_section.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/verse_of_day_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The top of Home, above the feed, in an order that follows
/// what is live now. With an event live that the user has joined
/// ([homeJoinedLiveNowProvider]), the live carousel leads:
///
/// Live Events → Today's practice → Verse of the day → shortcuts → Events
///
/// With none of the live events joined, one of the user's own spaces
/// included, the carousel comes after what is the user's own:
///
/// Today's practice → Verse of the day → shortcuts → Live Events → Events
///
/// A brand with a community of its own puts [community] above all of it.
///
/// With none, the same without Live Events. Someone with no routine has no
/// Today's practice: the My practices pill follows the shortcuts instead.
///
/// Until Home knows whether a session is live ([homeLiveSettledProvider]) and
/// whether there is a routine ([practicesSettled]), or for
/// [homeLiveSettleTimeout] at most, a placeholder the verse's size leads, so
/// the verse never shows on top and then moves down.
///
/// The verse keeps its state (the page the user swiped to) when it moves,
/// and so do Today's practice and the live carousel (the stream playing).
///
/// Coming back to the app, Home reads its events again: streams start and
/// stop while it is away.
///
/// A null section is left out with the gap below it: the brand has that
/// feature off. Live Events go with spaces.
class HomeLeadSections extends ConsumerStatefulWidget {
  const HomeLeadSections({
    super.key,
    this.community,
    required this.verseOfDay,
    this.todaysPractice,
    this.practicesSettled = true,
    required this.shortcuts,
    required this.myPractices,
    required this.myEvents,
  });

  final Widget? community;
  final Widget verseOfDay;

  /// The user's own practices for today; null without a routine.
  final Widget? todaysPractice;

  /// Whether Home knows yet if the user has a routine.
  final bool practicesSettled;
  final Widget? shortcuts;
  final Widget? myPractices;
  final Widget? myEvents;

  @override
  ConsumerState<HomeLeadSections> createState() => _HomeLeadSectionsState();
}

class _HomeLeadSectionsState extends ConsumerState<HomeLeadSections> {
  /// Move the sections with their state, rather than building them afresh,
  /// when a session starts or ends.
  final _todaysPracticeKey = GlobalKey();
  final _verseOfDayKey = GlobalKey();
  final _liveEventsKey = GlobalKey();

  /// Home knows whether a session is live, or has stopped waiting to know.
  /// Once true it stays true: a later read keeps the order it gave.
  bool _settled = false;
  Timer? _settleTimeout;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _settleTimeout = Timer(homeLiveSettleTimeout, () {
      if (mounted) setState(() => _settled = true);
    });
    if (Brand.featureSpaces) {
      _lifecycle = AppLifecycleListener(onShow: _refreshEvents);
    }
  }

  @override
  void dispose() {
    _settleTimeout?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  void _refreshEvents() {
    // The clock may have stood still in the background.
    ref.invalidate(homeClockProvider);
    refreshEventListsIfShown(ProviderScope.containerOf(context, listen: false));
  }

  @override
  Widget build(BuildContext context) {
    // Without spaces there is no live session to wait for.
    if (!_settled &&
        widget.practicesSettled &&
        (!Brand.featureSpaces || ref.watch(homeLiveSettledProvider))) {
      _settled = true;
      _settleTimeout?.cancel();
    }
    const gap = SizedBox(height: HomeScreenConstants.cardSpacing);
    final community = widget.community;
    final todaysPractice = widget.todaysPractice;
    final shortcuts = widget.shortcuts;
    final myPractices = widget.myPractices;
    final myEvents = widget.myEvents;
    if (!_settled) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (community != null) ...[community, gap],
          const VerseOfDaySkeleton(),
          gap,
          if (shortcuts != null) ...[shortcuts, gap],
          // Someone with a routine does not get the pill: not until it is
          // known, else it shows and goes.
          if (myPractices != null && widget.practicesSettled) ...[
            myPractices,
            gap,
          ],
          if (myEvents != null) myEvents,
        ],
      );
    }

    final liveNow =
        Brand.featureSpaces &&
        ref.watch(homeLiveNowProvider.select((events) => events.isNotEmpty));
    final verseOfDay = KeyedSubtree(
      key: _verseOfDayKey,
      child: widget.verseOfDay,
    );
    final leadsWithLive = liveNow && ref.watch(homeJoinedLiveNowProvider);
    // With its own spacing around it.
    final liveEvents = HomeLiveEventsSection(key: _liveEventsKey);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (community != null) ...[community, gap],
        if (leadsWithLive) liveEvents,
        if (todaysPractice != null) ...[
          KeyedSubtree(key: _todaysPracticeKey, child: todaysPractice),
          gap,
        ],
        verseOfDay,
        gap,
        if (shortcuts != null) ...[shortcuts, gap],
        if (myPractices != null) ...[myPractices, gap],
        if (liveNow && !leadsWithLive) ...[
          liveEvents,
          const SizedBox(height: 12),
        ],
        if (myEvents != null) myEvents,
      ],
    );
  }
}
