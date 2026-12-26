import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:flutter_pecha/core/analytics/media_analytics.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/deep_linking/space_entry_coordinator.dart';
import 'package:flutter_pecha/core/deep_linking/space_entry_link.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/error/user_error_text.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/l10n/intl_format_locale.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/avatar_fallback.dart';
import 'package:flutter_pecha/core/widgets/cached_network_image_widget.dart';
import 'package:flutter_pecha/core/widgets/network_circle_avatar.dart';
import 'package:flutter_pecha/core/widgets/verified_tick.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/utils/auth_analytics.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/guest_name_sheet.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_attendance_utils.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_post_link_utils.dart';
import 'package:flutter_pecha/features/group_chat/domain/prayer_room_scope.dart';
import 'package:flutter_pecha/features/group_chat/presentation/widgets/prayer_requests_button.dart';
import 'package:flutter_pecha/features/group_chat/presentation/widgets/prayer_requests_sheet.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_post_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/screens/group_event_collection_live_screen.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_collection_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_collection_prefetch.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_link_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_time_format.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_ended_card.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_accumulations_panel.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_more_sheet.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_participants_drawer.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_enrollment_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_provider.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/plan_list_view.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/youtube_video_player.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plans_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_inline_markdown_view.dart';
import 'package:flutter_pecha/shared/utils/helper_functions.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/recitation/data/models/recitation_live_position.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import 'package:flutter_pecha/core/widgets/screen_cache_builder.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_analytics.dart';

enum _EventTab { videos, about, accumulations }

class GroupEventDetailScreen extends ConsumerStatefulWidget {
  final String eventId;

  /// Opens the prayer-request sheet once this event screen is on screen.
  /// Set from a prayer-request notification tap.
  final bool openPrayerRequests;

  /// Goes straight on into the event when the person has joined it. The
  /// event takes this page's place, so Back returns to where it was tapped.
  /// See [EnterGroupEvent].
  final bool enter;

  /// Where the event was opened from, carried on `group_event_viewed`.
  final String? source;

  const GroupEventDetailScreen({
    super.key,
    required this.eventId,
    this.openPrayerRequests = false,
    this.enter = false,
    this.source,
  });

  @override
  ConsumerState<GroupEventDetailScreen> createState() =>
      _GroupEventDetailScreenState();
}

class _GroupEventDetailScreenState
    extends ConsumerState<GroupEventDetailScreen> {
  _EventTab? _selectedTab;

  /// Tab shown until the user picks one, fixed on first load so joining here
  /// doesn't move them off what they're reading.
  _EventTab? _openingTab;
  bool? _attendingOverride;

  /// The action-row button whose work is in flight; it shows the spinner.
  GroupEventAction? _pendingAction;

  /// The buttons as they were when [_pendingAction] was tapped. Joining
  /// turns Join into Continue, which must not flash by while the same tap
  /// goes on to open the event.
  List<GroupEventAction> _pendingActions = const [];
  bool _isSubmitting = false;
  bool _isOpeningPuja = false;
  bool _viewTracked = false;

  /// The collections' texts are being fetched ahead.
  bool _collectionFetchedAhead = false;
  bool _didOpenPrayerRequests = false;

  /// On its way into the event ([GroupEventDetailScreen.enter]): the page
  /// only loads, and what opens replaces it.
  late bool _passingThrough = widget.enter;
  bool _spaceEntryPrompted = false;

  @override
  void initState() {
    super.initState();
    if (widget.enter) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_passThrough());
      });
    }
    _awaitSpaceEntryEvent();
    _awaitSpaceEntryJoin();
    if (!widget.openPrayerRequests) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _didOpenPrayerRequests) return;
      _didOpenPrayerRequests = true;
      // `/home` is guest-accessible, so the query alone is no proof of login;
      // the helper sends guests to login like the chip does.
      _openPrayerRequests(widget.eventId);
    });
  }

  /// Opened from a space's landing page link (#1274) by someone without a
  /// session: once the event has loaded, [_promptSignInForSpaceEntry]. An
  /// event the backend does not have is no reason to sign in: the link is
  /// dropped and the user goes to login, with a message.
  void _awaitSpaceEntryEvent() {
    if (!_isPendingSpaceEntry()) return;
    ref.listenManual<AsyncValue<Either<Failure, GroupEvent>>>(
      groupEventDetailProvider(widget.eventId),
      (_, next) {
        if (_spaceEntryPrompted || (next.isLoading && !next.hasValue)) return;
        _spaceEntryPrompted = true;
        final missing =
            next.valueOrNull?.fold(
              (failure) => failure is NotFoundFailure,
              (_) => false,
            ) ??
            false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_isPendingSpaceEntry()) return;
          if (missing) {
            ref.read(pendingSpaceEntryProvider.notifier).state = null;
            leaveMissingSpaceEntryEvent(context, AppRoutes.login);
          } else {
            _promptSignInForSpaceEntry();
          }
        });
      },
      fireImmediately: true,
    );
  }

  /// Once a space entry link has made the user part of this event, the live
  /// session opens over the page, as Join does (#1274). Only while the event is live
  /// and can be followed online; otherwise the page stays.
  void _awaitSpaceEntryJoin() {
    ref.listenManual<String?>(spaceEntryJoinedProvider, (_, eventId) {
      if (eventId != widget.eventId) return;
      // Not while the tree builds, which this can run in.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(spaceEntryJoinedProvider.notifier).state = null;
        unawaited(_openLiveAfterSpaceEntry());
      });
    }, fireImmediately: true);
  }

  Future<void> _openLiveAfterSpaceEntry() async {
    final event = await _loadInitialEvent();
    if (event == null || !event.isJoined || !mounted) return;
    // The user moved on, or a sign-in sheet is still closing over it.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (!event.isLiveAt(DateTime.now())) return;
    if (!isGroupEventHybrid(event) && !isGroupEventOnline(event)) return;
    await _enterPuja(event);
  }

  /// This page is the event of a space entry link and the user has no
  /// session yet.
  bool _isPendingSpaceEntry() =>
      ref.read(pendingSpaceEntryProvider)?.eventId == widget.eventId &&
      !ref.read(authProvider).hasSession;

  /// Signed out, the sign-in prompt ("Continue as guest" or sign in) shows
  /// over the event; a guest without an account is asked for their name.
  /// Either can be closed; every action on the page asks again, as it does
  /// for anyone without a session.
  void _promptSignInForSpaceEntry() {
    final auth = ref.read(authProvider);
    if (auth.isGuest) {
      unawaited(
        continueAsGuestAccount(context, ref, source: AuthSource.spaceEntry),
      );
      return;
    }
    LoginDrawer.show(context, ref, feature: 'space_entry');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final eventAsync = ref.watch(groupEventDetailProvider(widget.eventId));
    final loadedEvent = eventAsync.valueOrNull?.fold(
      (_) => null,
      (event) => event,
    );

    return PopScope(
      // Signed out, this page is open only from a space's landing page link
      // (#1274). The screen beneath is Home, which needs a session: Back goes
      // to login instead. A pop does not run the route guard, so it is done
      // here.
      canPop:
          !ref.watch(
            authProvider.select((auth) => !auth.isLoggedIn && !auth.isGuest),
          ),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Leaving the event says no to it: signing in from login afterwards
        // does not join it.
        ref.read(pendingSpaceEntryProvider.notifier).state = null;
        context.go(AppRoutes.login);
      },
      child: _buildScaffold(context, isDark, eventAsync, loadedEvent),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    bool isDark,
    AsyncValue<Either<Failure, GroupEvent>> eventAsync,
    GroupEvent? loadedEvent,
  ) {
    return Scaffold(
      backgroundColor: isDark
          ? AppColors.scaffoldBackgroundDark
          : AppColors.surfaceLight,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAppBar(context, isDark, loadedEvent),
            Expanded(
              child: _passingThrough
                  ? const Center(child: CircularProgressIndicator())
                  : ScreenCacheBuilder<GroupEvent>(
                      value: eventAsync,
                      skeleton: const Center(
                        child: CircularProgressIndicator(),
                      ),
                      onRetry: () => ref.invalidate(
                        groupEventDetailProvider(widget.eventId),
                      ),
                      data: (event) => _buildContent(context, event, isDark),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context, bool isDark, GroupEvent? event) {
    final menuEvent =
        event != null &&
            showsGroupEventMenu(
              isAttending: _attendingOverride ?? event.isJoined,
              isPast: isGroupEventPast(event),
            )
        ? event
        : null;
    // Group admins manage the event whether or not they attend it.
    final manageEvent =
        event != null &&
            (ref
                    .watch(groupMyPermissionProvider(event.groupId))
                    .valueOrNull
                    ?.isGroupAdmin ??
                false)
        ? event
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      // The toolbar keeps the title centred whether or not ⋮ shows.
      child: SizedBox(
        height: kMinInteractiveDimension,
        child: NavigationToolbar(
          leading: IconButton(
            icon: const Icon(AppAssets.arrowLeft),
            onPressed: () {
              final auth = ref.read(authProvider);
              if (!auth.isLoggedIn && !auth.isGuest) {
                // As system Back: leaving says no to the event.
                ref.read(pendingSpaceEntryProvider.notifier).state = null;
                context.go(AppRoutes.login);
              } else if (context.canPop()) {
                context.pop();
              } else {
                context.go(AppRoutes.home);
              }
            },
          ),
          middle: Text(
            context.l10n.connect_tab_events,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(AppAssets.share),
                onPressed: _shareEvent,
                iconSize: 22,
              ),
              if (menuEvent != null || manageEvent != null)
                IconButton(
                  icon: const Icon(AppAssets.dotsThreeVertical),
                  iconSize: 22,
                  // Leaving mid-entry would still navigate into the left
                  // event.
                  onPressed: _isSubmitting || _isOpeningPuja
                      ? null
                      : () => showGroupEventMoreSheet(
                          context,
                          onManage: manageEvent == null
                              ? null
                              : () => _openManage(manageEvent),
                          onLeave: menuEvent == null
                              ? null
                              : () => _confirmLeave(menuEvent),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, GroupEvent event, bool isDark) {
    final participantsState = ref.watch(
      groupEventParticipantsProvider(event.id),
    );
    final participants = participantsState.participants;

    _fetchCollectionsAhead(event);
    if (!_viewTracked) {
      _viewTracked = true;
      ref
          .read(groupEventAnalyticsProvider)
          .eventViewed(
            eventId: event.id,
            groupId: event.groupId,
            eventTitle: event.title,
            eventFormat: event.eventFormat,
            isRecurring: event.isRecurring,
            source: widget.source,
            status: GroupEventStatus.of(event),
          );
    }

    // Clear the optimistic override once the server confirms the change, so
    // subsequent state derives purely from the event.
    if (_attendingOverride != null && _attendingOverride == event.isJoined) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _attendingOverride = null);
      });
    }

    final isAttending = _attendingOverride ?? event.isJoined;
    final totalAttending = _attendeeCount(event, isAttending);
    final videos = _videoLinks(event);
    final accumulations = event.allAccumulations;
    final tabs = <_EventTab>[
      if (accumulations.isNotEmpty) _EventTab.accumulations,
      _EventTab.about,
      if (videos.isNotEmpty) _EventTab.videos,
    ];
    // Newcomers start on About; returning participants (`is_joined`, the same
    // rows `participant_count` counts) go straight to the accumulation.
    _openingTab ??= event.isJoined && accumulations.isNotEmpty
        ? _EventTab.accumulations
        : _EventTab.about;
    final selectedTab = tabs.contains(_selectedTab)
        ? _selectedTab!
        : tabs.contains(_openingTab)
        ? _openingTab!
        : _EventTab.about;
    final isPast = isGroupEventPast(event);
    final actions = groupEventActionsFor(
      event,
      isAttending: isAttending,
      isPast: isPast,
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        14,
        8,
        14,
        eventScrollBottomPadding(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _EventHeroCard(event: event, isDark: isDark),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: _AttendeesRow(
                  eventId: event.id,
                  participants: participants,
                  totalAttending: totalAttending,
                  isPast: isPast,
                  isDark: isDark,
                ),
              ),
              // Only attendees see the room; joining reveals it straight away.
              if (Brand.featurePrayerRequests &&
                  event.chatEnabled &&
                  isAttending) ...[
                const SizedBox(width: 12),
                PrayerRequestsButton(
                  scope: PrayerRoomScope.event(event.id),
                  count: event.prayerRequestCount,
                  padding: EdgeInsets.zero,
                  outlined: true,
                  onTap: () => _openPrayerRequests(event.id),
                ),
              ],
            ],
          ),
          // The organizer card opens the space, which goes with spaces.
          if (Brand.featureSpaces) ...[
            const SizedBox(height: 14),
            _EventGroupRow(event: event, isDark: isDark),
          ],
          if (isPast) ...[
            const SizedBox(height: 14),
            // The card names the last day of the when-range.
            EventEndedCard(
              endDate: event.endDate ?? event.startDate,
              isDark: isDark,
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildActionRow(event, actions, isDark),
          ],
          _EventLinksCard(event: event, isDark: isDark),
          const SizedBox(height: 16),
          _buildTabs(tabs, selectedTab, isDark),
          const SizedBox(height: 20),
          switch (selectedTab) {
            _EventTab.videos => _VideosPanel(
              videos: videos,
              event: event,
              isDark: isDark,
            ),
            _EventTab.about => _AboutPanel(event: event, isDark: isDark),
            _EventTab.accumulations => EventAccumulationsPanel(
              accumulations: accumulations,
              showFormat: isGroupEventHybrid(event),
              groupTitle: event.groupName,
              isAttending: isAttending,
              isDark: isDark,
            ),
          },
        ],
      ),
    );
  }

  /// Opens the event in this page's place for someone who has joined it;
  /// for anyone else, or when it cannot be opened, the page shows.
  Future<void> _passThrough() async {
    final event = await _loadInitialEvent();
    if (!mounted) return;
    if (event != null && event.isJoined && !isGroupEventPast(event)) {
      final position = await _livePositionInPlan(event);
      // The live check can take seconds. If the user moved on from this page
      // meanwhile, don't open the event over where they went.
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        final entered = await _enterPuja(
          event,
          liveTextId: position?.textId,
          liveSegmentId: position?.segmentId,
        );
        // On its way out: no event page while the event slides in over it.
        if (entered) return;
      }
    }
    if (mounted) setState(() => _passingThrough = false);
  }

  /// Where the live recitation is, for someone about to read along with a
  /// plan or series: it opens on that text even when it is not in the plan's
  /// day. An event's collections find it on their one page.
  Future<RecitationLivePosition?> _livePositionInPlan(GroupEvent event) async {
    if (!event.hasPuja || event.practiceCollectionIds.isNotEmpty) return null;
    final now = DateTime.now();
    if (!event.isLiveAt(now)) return null;
    final lastView = ref.read(eventLastViewProvider);
    await lastView.load(event.id);
    if (!mounted) return null;
    final mode = eventStartMode(
      event: event,
      online: _participationOf(event) == GroupEventParticipationType.online,
      last: lastView.of(event.id),
      now: now,
    );
    if (mode != GroupEventMode.text) return null;
    return currentLivePosition(ref, event.id);
  }

  /// The event once loaded; null when it fails to.
  Future<GroupEvent?> _loadInitialEvent() async {
    try {
      final either = await ref.read(
        groupEventDetailProvider(widget.eventId).future,
      );
      return either.fold((_) => null, (loaded) => loaded);
    } catch (_) {
      return null;
    }
  }

  Future<void> _openManage(GroupEvent event) =>
      manageGroupEvent(context, event);

  void _openPrayerRequests(String eventId) {
    final authState = ref.read(authProvider);
    if (authState.isGuest || !authState.isLoggedIn) {
      LoginDrawer.show(context, ref, feature: 'prayer_requests');
      return;
    }
    unawaited(
      PrayerRequestsSheet.show(
        context,
        scope: PrayerRoomScope.event(eventId),
        source: 'event_page',
      ),
    );
  }

  int _attendeeCount(GroupEvent event, bool isAttending) {
    var count = event.participantCount;
    if (isAttending && !event.isJoined) count++;
    if (!isAttending && event.isJoined) count--;
    return math.max(0, count);
  }

  /// How the person attends: in person in a hybrid event, until they open
  /// its video or sound.
  GroupEventParticipationType _participationOf(GroupEvent event) =>
      event.myParticipationType ??
      (isGroupEventOnline(event) && !isGroupEventHybrid(event)
          ? GroupEventParticipationType.online
          : GroupEventParticipationType.offline);

  /// One black pill, Join or Continue; a grey View opens a past event
  /// read-only.
  Widget _buildActionRow(
    GroupEvent event,
    List<GroupEventAction> current,
    bool isDark,
  ) {
    final l10n = context.l10n;
    final actions = _pendingAction == null ? current : _pendingActions;
    final isBusy = _isSubmitting || _isOpeningPuja;

    Widget button(GroupEventAction action) {
      final (String label, Future<void> Function() run) = switch (action) {
        GroupEventAction.view => (
          l10n.chant_book_view,
          () => _viewPastEvent(event),
        ),
        GroupEventAction.join => (l10n.join, () => _attendEvent(event)),
        GroupEventAction.joinAndEnter => (
          l10n.join,
          () => _attendEvent(event, enter: true),
        ),
        GroupEventAction.enter => (
          l10n.group_event_continue,
          () => _enterPuja(event),
        ),
      };
      return _EventActionButton(
        label: label,
        secondary: action == GroupEventAction.view,
        isPending: _pendingAction == action,
        isDark: isDark,
        onPressed: isBusy || _pendingAction != null
            ? null
            : () => _runAction(action, actions, run),
      );
    }

    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: button(actions[i])),
        ],
      ],
    );
  }

  /// Runs an action-row button's work with its spinner showing.
  Future<void> _runAction(
    GroupEventAction action,
    List<GroupEventAction> shown,
    Future<void> Function() run,
  ) async {
    setState(() {
      _pendingAction = action;
      _pendingActions = shown;
    });
    try {
      await run();
    } finally {
      if (mounted) setState(() => _pendingAction = null);
    }
  }

  Widget _buildTabs(List<_EventTab> tabs, _EventTab selected, bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 20),
            _EventTabButton(
              label: _tabLabel(tabs[i]),
              selected: tabs[i] == selected,
              isDark: isDark,
              onTap: () => setState(() => _selectedTab = tabs[i]),
            ),
          ],
        ],
      ),
    );
  }

  String _tabLabel(_EventTab tab) => switch (tab) {
    _EventTab.videos => context.l10n.connect_event_tab_videos,
    _EventTab.about => context.l10n.connect_event_tab_about,
    _EventTab.accumulations => context.l10n.connect_event_tab_accumulations,
  };

  /// Opens the event's puja: auto-enrolls in its series and opens the (only)
  /// plan's day list, previews the plan when the event has no series, or
  /// opens its recitation collections, or only its stream, when it has
  /// neither. It opens on what the person last chose (see [eventStartMode]).
  /// [evenIfMissing] as for [_openCollections].
  Future<bool> _enterPuja(
    GroupEvent event, {
    String? liveTextId,
    String? liveSegmentId,
    bool evenIfMissing = false,
  }) async {
    if (_isOpeningPuja) return false;
    final seriesId = event.series?.id ?? event.seriesId;
    final planId = event.plan?.id ?? event.planId;
    if (!canEnterGroupEvent(event)) return false;

    final authState = ref.read(authProvider);
    if (authState.isGuest || !authState.isLoggedIn) {
      LoginDrawer.show(context, ref, feature: 'event_puja_enter');
      return false;
    }

    final participation = _participationOf(event);
    final analytics = ref.read(groupEventAnalyticsProvider);
    setState(() => _isOpeningPuja = true);
    try {
      // The room reads it as it opens.
      await ref.read(eventLastViewProvider).load(event.id);
      if (!mounted) return false;
      final showLiveStream =
          participation == GroupEventParticipationType.online;
      final bool entered;
      final GroupEventLiveTarget target;
      if (seriesId != null) {
        target = GroupEventLiveTarget.series;
        entered = await _enterSeries(
          event,
          seriesId,
          showLiveStream: showLiveStream,
          liveTextId: liveTextId,
          liveSegmentId: liveSegmentId,
        );
      } else if (planId != null) {
        target = GroupEventLiveTarget.plan;
        entered = await _openPlanPreview(
          planId,
          eventId: event.id,
          showLiveStream: showLiveStream,
          liveTextId: liveTextId,
          liveSegmentId: liveSegmentId,
        );
      } else if (event.practiceCollectionIds.isEmpty) {
        target = GroupEventLiveTarget.stream;
        unawaited(_openRoom(event, online: showLiveStream));
        entered = true;
      } else {
        target = GroupEventLiveTarget.collection;
        entered = await _openCollections(
          event,
          online: showLiveStream,
          evenIfMissing: evenIfMissing,
          retry: () => _enterPuja(event, evenIfMissing: true),
        );
      }
      // Only an opened practice counts; a missing plan or a failed series
      // enrollment leaves the user here.
      if (entered) {
        analytics.eventLiveEntered(
          eventId: event.id,
          groupId: event.groupId,
          participation: participation,
          target: target,
        );
      }
      return entered;
    } finally {
      if (mounted) setState(() => _isOpeningPuja = false);
    }
  }

  /// Opens a finished event read-only: no series enrollment, no
  /// participation saved. It starts on the first day that was recorded, with
  /// the recording on top, or on the text when there is none. Needs a login
  /// like practising does.
  Future<void> _viewPastEvent(
    GroupEvent event, {
    bool evenIfMissing = false,
  }) async {
    if (_isOpeningPuja) return;
    final seriesId = event.series?.id ?? event.seriesId;
    final planId = event.plan?.id ?? event.planId;
    if (!event.hasPuja) return;

    final authState = ref.read(authProvider);
    if (authState.isGuest || !authState.isLoggedIn) {
      LoginDrawer.show(context, ref, feature: 'event_puja_explore');
      return;
    }

    setState(() => _isOpeningPuja = true);
    try {
      if (seriesId != null) {
        await _enterSeries(
          event,
          seriesId,
          showLiveStream: false,
          readOnly: true,
        );
      } else if (planId != null) {
        await _openPlanPreview(
          planId,
          eventId: event.id,
          readOnly: true,
        );
      } else {
        await _openCollections(
          event,
          // A collection has no days: its recordings are the event's links.
          online: GroupEventLiveUtils.videoIdOf(event) != null,
          readOnly: true,
          evenIfMissing: evenIfMissing,
          retry: () => _viewPastEvent(event, evenIfMissing: true),
        );
      }
    } finally {
      if (mounted) setState(() => _isOpeningPuja = false);
    }
  }

  /// The first day of a finished event's plan with a recording, or null.
  /// When it has none, the first in the other languages of [seriesId], each
  /// of which has a plan of its own.
  Future<int?> _firstRecordedDay(
    String planId,
    int totalDays, {
    String? seriesId,
  }) async {
    final repository = ref.read(planDaysDomainRepositoryProvider);
    Future<List<PlanVideoModel>> videosOf(String planId, int day) async {
      final content = await repository.refreshDayContent(planId, day);
      return content.fold((_) => const [], (day) => day.videos);
    }

    // Held while searching; the page that opens reads the same plans.
    final plans =
        seriesId == null
            ? null
            : ref.listenManual(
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

  /// Opens [path] over this page, or in its place while only passing
  /// through. Completes when what opened is left.
  Future<void> _open(String path, Object extra) => _passingThrough
      ? GoRouter.of(context).pushReplacement<void>(path, extra: extra)
      : context.push<void>(path, extra: extra);

  Future<bool> _openPlanPreview(
    String planId, {
    String? eventId,
    bool showLiveStream = false,
    String? liveTextId,
    String? liveSegmentId,
    bool readOnly = false,
  }) async {
    final either = await ref.read(planByIdFutureProvider(planId).future);
    if (!mounted) return false;
    final plan = either.fold((_) => null, (plan) => plan);
    if (plan == null) {
      _showError(context.l10n.notFound);
      return false;
    }
    final recordedDay =
        readOnly ? await _firstRecordedDay(plan.id, plan.totalDays) : null;
    if (!mounted) return false;
    unawaited(
      _open(AppRoutes.practicePlanPreview, {
        'plan': plan,
        if (readOnly) 'selectedDay': recordedDay ?? 1,
        if (eventId != null) 'eventId': eventId,
        'showLiveStream': showLiveStream || recordedDay != null,
        if (liveTextId != null) 'liveTextId': liveTextId,
        if (liveSegmentId != null) 'liveSegmentId': liveSegmentId,
        'readOnly': readOnly,
      }),
    );
    return true;
  }

  /// The texts of the event's collections are fetched ahead for whoever has
  /// joined it, and for anyone once it is live or about to be: see
  /// [fetchEventCollectionsAhead].
  void _fetchCollectionsAhead(GroupEvent event) {
    if (_collectionFetchedAhead || event.practiceCollectionIds.isEmpty) return;
    final now = DateTime.now();
    final joined = _attendingOverride ?? event.isJoined;
    if (isGroupEventPast(event) ||
        !joined &&
            !event.isLiveAt(now) &&
            !event.isLiveAt(now.add(const Duration(hours: 1)))) {
      return;
    }
    _collectionFetchedAhead = true;
    // Not while the tree builds, which this can run in.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        fetchEventCollectionsAhead(
          ProviderScope.containerOf(context, listen: false),
          event,
        ),
      );
    });
  }

  /// Opens the event's recitation collections in the reader, every text on
  /// one page, in the event's room. [readOnly] records no completions.
  ///
  /// When some do not load it stays here and offers [retry]. That one opens
  /// [evenIfMissing], with the others: a collection that never loads must not
  /// keep anyone out of the event.
  Future<bool> _openCollections(
    GroupEvent event, {
    required bool online,
    required VoidCallback retry,
    bool readOnly = false,
    bool evenIfMissing = false,
  }) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final (:collections, :missing) = await loadEventCollections(
      container,
      event,
    );
    if (!mounted) return false;
    if (missing) {
      final stay = collections.isEmpty || !evenIfMissing;
      _showError(
        context.l10n.event_room_chants_missing,
        retry: stay ? retry : null,
      );
      if (stay) return false;
    }
    if (collections.isEmpty) {
      _showError(context.l10n.notFound);
      return false;
    }

    // Kept alive until the room is left, so the chants its reader finishes
    // are recorded and shown as done the next time.
    final completions = {
      if (!readOnly)
        for (final collection in collections)
          collection.id: container.listen(
            groupRecitationCollectionCompletionProvider(
              GroupRecitationCollectionKey(
                groupId: event.groupId,
                collectionId: collection.id,
              ),
            ),
            (_, _) {},
          ),
    };
    final navigationContext = groupEventCollectionNavigationContext(
      eventId: event.id,
      groupId: event.groupId,
      collections: collections,
      completionOf: (id) =>
          completions[id]?.read() ??
          const GroupRecitationCollectionCompletionState(),
      groupName: event.groupName,
      readOnly: readOnly,
    );

    unawaited(
      _openRoom(
        event,
        online: online,
        navigationContext: navigationContext,
        readOnly: readOnly,
      ).whenComplete(() {
        for (final completion in completions.values) {
          completion.close();
        }
      }),
    );
    return true;
  }

  /// The room of an event without a plan; [navigationContext] is null when
  /// there is only the stream. Completes when the room is left.
  Future<void> _openRoom(
    GroupEvent event, {
    required bool online,
    NavigationContext? navigationContext,
    bool readOnly = false,
  }) {
    return _open(
      AppRoutes.groupEventCollectionPath(event.id),
      GroupEventCollectionLiveArgs(
        event: event,
        online: online,
        navigationContext: navigationContext,
        readOnly: readOnly,
      ),
    );
  }

  /// [readOnly] opens a finished event's plan without enrolling in the
  /// series, on its first recorded day.
  Future<bool> _enterSeries(
    GroupEvent event,
    String seriesId, {
    required bool showLiveStream,
    String? liveTextId,
    String? liveSegmentId,
    bool readOnly = false,
  }) async {
    final seriesEither = await ref.read(seriesByIdProvider(seriesId).future);
    if (!mounted) return false;
    final series = seriesEither.fold((_) => null, (s) => s);
    final plan = series?.plans.firstOrNull;
    if (plan == null) {
      _showError(context.l10n.notFound);
      return false;
    }

    if (!readOnly) {
      final enrollments = await ref.read(userSeriesEnrollmentsProvider.future);
      if (!mounted) return false;
      if (!enrollments.contains(seriesId)) {
        final ok = await ref
            .read(seriesEnrollmentProvider(seriesId).notifier)
            .enroll();
        if (!mounted) return false;
        if (!ok) {
          final state = ref.read(seriesEnrollmentProvider(seriesId));
          _showError(
            actionErrorTextOr(
              context.l10n,
              state is SeriesEnrollmentFailure ? state.failure : null,
              context.l10n.series_enroll_error,
            ),
          );
          return false;
        }
      }
    }

    // Prefer the enrolled plan so flexible plans keep their saved start date.
    final enrolled = ref
        .read(myPlansPaginatedProvider)
        .plans
        .where((p) => p.id == plan.id)
        .firstOrNull;
    final userPlan = enrolled ?? userPlanFromCatalogPlan(plan);
    final startDate = userPlan.effectiveStartDate;
    final recordedDay =
        readOnly
            ? await _firstRecordedDay(
              userPlan.id,
              userPlan.totalDays,
              seriesId: seriesId,
            )
            : null;
    if (!mounted) return false;
    unawaited(
      _open('/practice/details', {
        'plan': userPlan,
        'selectedDay':
            readOnly
                ? recordedDay ?? 1
                : selectedDayForStart(startDate, userPlan.totalDays),
        'startDate': startDate,
        'seriesId': seriesId,
        'eventId': event.id,
        'showLiveStream': showLiveStream || recordedDay != null,
        if (liveTextId != null) 'liveTextId': liveTextId,
        if (liveSegmentId != null) 'liveSegmentId': liveSegmentId,
        'readOnly': readOnly,
      }),
    );
    return true;
  }

  List<GroupEventLink> _videoLinks(GroupEvent event) {
    return event.links
        .where(
          (link) =>
              link.url.isNotEmpty &&
              GroupEventLinkUtils.kindOf(link) == GroupEventLinkKind.video,
        )
        .toList();
  }

  /// [enter] opens the event once joined, in the same tap.
  Future<void> _attendEvent(GroupEvent event, {bool enter = false}) async {
    if (isGroupEventPast(event)) return;

    final authState = ref.read(authProvider);
    if (authState.isGuest || !authState.isLoggedIn) {
      LoginDrawer.show(context, ref, feature: 'event_attend');
      return;
    }

    final participation = groupEventJoinParticipation(event);
    setState(() => _isSubmitting = true);
    final result = await joinGroupEventEnsuringGroupMembership(
      container: ProviderScope.containerOf(context, listen: false),
      event: event,
      participationType: participation,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final joined = result.fold(
      (failure) {
        _showError(
          actionErrorTextOr(
            context.l10n,
            failure,
            context.l10n.onboarding_live_events_join_failed,
          ),
        );
        return false;
      },
      (_) {
        setState(() => _attendingOverride = true);
        ref
            .read(groupEventAnalyticsProvider)
            .eventAttended(
              eventId: event.id,
              groupId: event.groupId,
              participation: participation,
            );
        _refreshEvent(event);
        return true;
      },
    );
    if (joined && enter) await _enterPuja(event);
  }

  /// From the ⋮ menu.
  Future<void> _confirmLeave(GroupEvent event) async {
    final left = await confirmLeaveGroupEvent(
      context,
      event: event,
      onFailed: _showError,
    );
    if (left && mounted) setState(() => _attendingOverride = false);
  }

  void _refreshEvent(GroupEvent event) => refreshGroupEvent(
    ProviderScope.containerOf(context, listen: false),
    event,
  );

  Future<void> _shareEvent() => shareGroupEvent(context, widget.eventId);

  void _showError(String message, {VoidCallback? retry}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          persist: false,
          action:
              retry == null
                  ? null
                  : SnackBarAction(
                    label: context.l10n.retry,
                    textColor: Colors.white,
                    onPressed: () {
                      if (mounted) retry();
                    },
                  ),
        ),
      );
  }
}

/// A pill in the event page's action row: black, or grey when [secondary].
/// A busy row keeps its colours; only the pending button shows a spinner.
class _EventActionButton extends StatelessWidget {
  final String label;
  final bool secondary;
  final bool isPending;
  final bool isDark;
  final VoidCallback? onPressed;

  const _EventActionButton({
    required this.label,
    required this.secondary,
    required this.isPending,
    required this.isDark,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final background = secondary
        ? (isDark ? AppColors.surfaceVariantDark : AppColors.grey100)
        : (isDark ? AppColors.surfaceWhite : AppColors.textPrimary);
    final foreground = secondary
        ? (isDark ? AppColors.textPrimaryDark : AppColors.textPrimary)
        : (isDark ? AppColors.textPrimary : AppColors.surfaceWhite);

    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        elevation: 0,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: background,
        disabledForegroundColor: foreground.withValues(alpha: 0.5),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        shape: const StadiumBorder(),
      ),
      child: isPending
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foreground,
              ),
            )
          : Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

class _EventHeroCard extends StatelessWidget {
  final GroupEvent event;
  final bool isDark;

  const _EventHeroCard({required this.event, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final cardColor = isDark
        ? AppColors.cardBackgroundDark
        : AppColors.surfaceWhite;
    final title = event.title.trim().isNotEmpty
        ? event.title.trim()
        : context.l10n.connect_event_fallback_title;

    return Material(
      color: cardColor,
      elevation: isDark ? 0 : 1,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 190,
            width: double.infinity,
            child: event.image != null && !event.image!.isEmpty
                ? ResponsiveCoverImage(image: event.image, fit: BoxFit.cover)
                : ColoredBox(
                    color: isDark
                        ? AppColors.surfaceVariantDark
                        : AppColors.grey100,
                    child: Icon(
                      AppAssets.calendarDots,
                      size: 42,
                      color: isDark ? AppColors.grey500 : AppColors.grey600,
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _AttendeesRow extends StatelessWidget {
  final String eventId;
  final List<GroupEventParticipant> participants;
  final int totalAttending;
  final bool isPast;
  final bool isDark;

  const _AttendeesRow({
    required this.eventId,
    required this.participants,
    required this.totalAttending,
    required this.isPast,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    if (totalAttending <= 0) {
      return const SizedBox.shrink();
    }

    final shown = participants.take(3).toList();
    final textColor = isDark
        ? AppColors.textTertiaryDark
        : AppColors.textSecondary;

    final double avatarSize = 28.0;
    final double overlap = 18.0;

    // Each avatar but the last only takes [overlap] of layout width and paints
    // past it, so the stack overlaps without measuring.
    Widget overlapped(Widget child) => SizedBox(
      width: overlap,
      height: avatarSize,
      child: OverflowBox(
        maxWidth: avatarSize,
        alignment: Alignment.centerLeft,
        child: child,
      ),
    );
    final stacked = [
      for (final participant in shown)
        _ParticipantAvatar(
          participant: participant,
          isDark: isDark,
          size: avatarSize,
        ),
    ];
    final int totalItems = stacked.length;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_promptSignedOutSignIn(context, feature: 'event_attendees')) return;
        GroupEventParticipantsDrawer.show(
          context,
          eventId: eventId,
          totalAttending: totalAttending,
          isPast: isPast,
        );
      },
      child: Row(
        children: [
          for (var i = 0; i < stacked.length; i++)
            i == stacked.length - 1 ? stacked[i] : overlapped(stacked[i]),
          if (totalItems > 0) const SizedBox(width: 8),
          // Shares the line with the prayer requests chip, so let it shrink.
          Flexible(
            child: Text(
              isPast
                  ? context.l10n.connect_event_participants_attended(
                      totalAttending,
                    )
                  : context.l10n.connect_event_participants_attending(
                      totalAttending,
                    ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ParticipantAvatar extends StatelessWidget {
  final GroupEventParticipant participant;
  final bool isDark;
  final double size;

  const _ParticipantAvatar({
    required this.participant,
    required this.isDark,
    this.size = 24.0,
  });

  @override
  Widget build(BuildContext context) {
    final avatarUrl = participant.avatarUrl;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark
              ? AppColors.scaffoldBackgroundDark
              : AppColors.surfaceLight,
          width: 2,
        ),
      ),
      child: ClipOval(
        child: avatarUrl != null && avatarUrl.isNotEmpty
            ? CachedNetworkImageWidget(
                imageUrl: avatarUrl,
                fit: BoxFit.cover,
                errorWidget: AvatarFallback(
                  isDark: isDark,
                  iconSize: size * 0.5,
                ),
              )
            : AvatarFallback(isDark: isDark, iconSize: size * 0.5),
      ),
    );
  }
}

class _EventGroupRow extends ConsumerWidget {
  final GroupEvent event;
  final bool isDark;

  const _EventGroupRow({required this.event, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref
        .watch(groupProfileProvider(event.groupId))
        .valueOrNull
        ?.fold((_) => null, (profile) => profile);
    // Blank profile fields fall through to the event's own copy.
    String firstNonEmpty(String? a, String? b) {
      final first = a?.trim() ?? '';
      return first.isNotEmpty ? first : (b?.trim() ?? '');
    }

    final title = firstNonEmpty(group?.title, event.groupName);
    final avatarUrl = firstNonEmpty(group?.avatarUrl, event.groupAvatarUrl);
    // Heading and card share one visibility so the label never stands alone.
    if (title.isEmpty) return const SizedBox.shrink();

    final subtitleColor = isDark
        ? AppColors.textTertiaryDark
        : AppColors.textSecondary;
    final cardColor = isDark
        ? AppColors.cardBackgroundDark
        : AppColors.surfaceWhite;

    final card = Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (_promptSignedOutSignIn(context, feature: 'event_space')) return;
          context.push(
            AppRoutes.groupProfilePath(
              event.groupId,
              source: GroupViewSource.eventPage,
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              NetworkCircleAvatar(
                imageUrl: avatarUrl,
                radius: 20,
                backgroundColor: isDark
                    ? AppColors.surfaceVariantDark
                    : AppColors.grey100,
                child: Icon(
                  AppAssets.usersThree,
                  size: 20,
                  color: isDark ? AppColors.grey500 : AppColors.grey600,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                // The event alone doesn't say; the tick waits for the profile.
                child: SpaceNameWithTick(
                  name: title,
                  isVerified: group?.isVerified ?? false,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(
                AppAssets.caretRight,
                color: isDark ? AppColors.grey500 : AppColors.grey600,
              ),
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _EventSectionLabel(
          text: context.l10n.connect_event_organizer,
          color: subtitleColor,
        ),
        const SizedBox(height: 8),
        card,
      ],
    );
  }
}

/// When and where the event happens: date range, time, venue and online.
class _EventInfoCard extends ConsumerWidget {
  final GroupEvent event;
  final bool isDark;

  const _EventInfoCard({required this.event, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cardColor = isDark
        ? AppColors.cardBackgroundDark
        : AppColors.surfaceWhite;
    final secondaryColor = isDark
        ? AppColors.textTertiaryDark
        : AppColors.textSecondary;
    final iconColor = isDark
        ? AppColors.textPrimaryDark
        : AppColors.textPrimary;
    final linkColor = isDark ? AppColors.blueDark : AppColors.blue;
    final dateText = _formatDateText(context, event);
    final recurrenceText = _formatRecurrenceText(context, event);
    final locationName = event.location?.name.trim() ?? '';
    final isOnline = isGroupEventOnline(event);
    final showLocation = !isOnline && locationName.isNotEmpty;
    final showOnline = isOnline || isGroupEventHybrid(event);
    final meetingLinks = event.links.where(
      (link) =>
          link.url.isNotEmpty &&
          GroupEventLinkUtils.kindOf(link) == GroupEventLinkKind.meeting,
    );
    final meetingLink = meetingLinks.isEmpty ? null : meetingLinks.first;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _EventSectionLabel(text: context.l10n.connect_event_when),
          const SizedBox(height: 8),
          if (dateText != null)
            _EventInfoRow(
              icon: AppAssets.clock,
              text: dateText,
              iconColor: iconColor,
            )
          else
            Text(
              context.l10n.connect_event_date_tba,
              style: TextStyle(fontSize: 14, color: secondaryColor),
            ),
          if (recurrenceText != null) ...[
            const SizedBox(height: 8),
            _EventInfoRow(
              icon: AppAssets.repeat,
              text: recurrenceText,
              iconColor: iconColor,
            ),
          ],
          if (showLocation || showOnline) ...[
            const SizedBox(height: 12),
            _EventSectionLabel(text: context.l10n.connect_event_where),
            const SizedBox(height: 8),
          ],
          if (showLocation)
            _EventInfoRow(
              icon: AppAssets.mapPin,
              text: locationName,
              iconColor: iconColor,
            ),
          if (showOnline) ...[
            if (showLocation) const SizedBox(height: 8),
            // Always link-coloured, per the design; opens the meeting room
            // when the event has one.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: meetingLink == null
                  ? null
                  : () {
                      ref
                          .read(groupEventAnalyticsProvider)
                          .eventLinkOpened(
                            eventId: event.id,
                            groupId: event.groupId,
                            kind: GroupEventLinkKind.meeting,
                          );
                      _openLink(meetingLink.url);
                    },
              child: _EventInfoRow(
                icon: AppAssets.globe,
                text: context.l10n.connect_online,
                iconColor: iconColor,
                textColor: linkColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String? _formatDateText(BuildContext context, GroupEvent event) {
    final start = event.startDate?.toLocal();
    if (start == null) return null;

    final locale = intlFormatLocaleOf(context);
    final end = event.endDate?.toLocal();
    final now = DateTime.now();
    String time(DateTime value) => formatGroupEventTime(value, locale);

    final startZone = _utcOffsetLabel(start);
    final endDate = end;
    // Single-day labels still drop the year when it is this year. A multi-day
    // range always keeps the year, once at the end unless the years differ.
    final dates = endDate != null && !DateUtils.isSameDay(start, endDate)
        ? formatGroupEventDayRange(start, endDate, locale, separator: ' – ')
        : DateFormat(
            start.year != now.year ||
                    (endDate != null && endDate.year != now.year)
                ? 'd MMM y'
                : 'd MMM',
            locale,
          ).format(start);
    if (end == null || end.isAtSameMomentAs(start)) {
      return '$dates · ${time(start)} · $startZone';
    }
    final endZone = _utcOffsetLabel(end);
    // A range crossing a DST switch has two offsets, so label each end.
    if (startZone != endZone) {
      return '$dates · ${time(start)} $startZone – ${time(end)} $endZone';
    }
    return '$dates · ${time(start)} – ${time(end)} · $startZone';
  }

  String _utcOffsetLabel(DateTime value) {
    final offset = value.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.inHours.abs().toString().padLeft(2, '0');
    final minutes = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return 'UTC $sign$hours:$minutes';
  }

  String? _formatRecurrenceText(BuildContext context, GroupEvent event) {
    final recurrence = event.recurrence;
    if (!event.isRecurring || recurrence == null) return null;

    final anchor = (event.occurrenceDate ?? event.startDate)?.toLocal();
    if (anchor == null) return null;

    final locale = intlFormatLocaleOf(context);
    return switch (recurrence.frequency.toUpperCase()) {
      'DAILY' => context.l10n.connect_event_every_day,
      'WEEKLY' => context.l10n.connect_event_every_weekday(
        DateFormat.EEEE(locale).format(anchor),
      ),
      'MONTHLY' => context.l10n.connect_event_every_month,
      'YEARLY' => context.l10n.connect_event_every_date(
        DateFormat('d MMM', locale).format(anchor),
      ),
      _ => null,
    };
  }
}

/// Meeting rooms and other resource links; empty when the event has none.
class _EventLinksCard extends StatelessWidget {
  final GroupEvent event;
  final bool isDark;

  const _EventLinksCard({required this.event, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final cardColor = isDark
        ? AppColors.cardBackgroundDark
        : AppColors.surfaceWhite;
    final links = event.links
        .where(
          (link) =>
              link.url.isNotEmpty &&
              GroupEventLinkUtils.kindOf(link) != GroupEventLinkKind.video,
        )
        .toList();
    if (links.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _EventSectionLabel(text: context.l10n.connect_event_links_title),
          for (final link in links) ...[
            const SizedBox(height: 10),
            _EventLinkText(
              link: link,
              eventId: event.id,
              groupId: event.groupId,
              isDark: isDark,
            ),
          ],
        ],
      ),
    );
  }
}

class _EventSectionLabel extends StatelessWidget {
  final String text;
  final Color color;

  const _EventSectionLabel({
    required this.text,
    this.color = AppColors.poemAuthor,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
        color: color,
      ),
    );
  }
}

class _EventInfoRow extends StatelessWidget {
  const _EventInfoRow({
    required this.icon,
    required this.text,
    required this.iconColor,
    this.leading,
    this.textColor,
    this.bold = false,
  });

  final IconData icon;
  final String text;
  final Color iconColor;

  /// Replaces [icon] when set, e.g. a brand logo image.
  final Widget? leading;
  final Color? textColor;
  final bool bold;

  static const double _iconSize = 16;
  static const double _iconSlotWidth = 18;
  static const TextStyle _textStyle = TextStyle(fontSize: 14, height: 1.35);

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _iconSlotWidth,
          height: _textStyle.fontSize! * _textStyle.height!,
          child: Align(
            alignment: Alignment.center,
            child: leading ?? Icon(icon, size: _iconSize, color: iconColor),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: _textStyle.copyWith(
              fontWeight: bold ? FontWeight.w700 : null,
              color: textColor,
            ),
            maxLines: textColor == null ? null : 1,
            overflow: textColor == null ? null : TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Meeting or web link under the "Online" row, shown as its short url with a
/// camera icon for meeting rooms and a globe for everything else.
class _EventLinkText extends ConsumerWidget {
  final GroupEventLink link;
  final String eventId;
  final String groupId;
  final bool isDark;

  const _EventLinkText({
    required this.link,
    required this.eventId,
    required this.groupId,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMeeting =
        GroupEventLinkUtils.kindOf(link) == GroupEventLinkKind.meeting;
    final secondaryColor = isDark
        ? AppColors.textTertiaryDark
        : AppColors.textSecondary;
    final brandIcon = _brandIcon();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        ref
            .read(groupEventAnalyticsProvider)
            .eventLinkOpened(
              eventId: eventId,
              groupId: groupId,
              kind: GroupEventLinkUtils.kindOf(link),
            );
        _openLink(link.url);
      },
      child: _EventInfoRow(
        icon: isMeeting ? AppAssets.videoCamera : AppAssets.globe,
        leading: brandIcon == null
            ? null
            : Image.asset(brandIcon, width: 16, height: 16),
        text: GroupEventLinkUtils.shortUrl(link.url),
        iconColor: secondaryColor,
        textColor: isDark ? AppColors.blueDark : AppColors.blue,
        bold: true,
      ),
    );
  }

  String? _brandIcon() {
    final provider = GroupEventLinkUtils.providerName(link) ?? link.type;
    return switch (provider.toLowerCase()) {
      'google meet' || 'google-meet' || 'meet' => AppAssets.googleMeetIcon,
      'zoom' => AppAssets.zoomIcon,
      _ => null,
    };
  }
}

class _EventTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _EventTabButton({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = selected
        ? (isDark ? AppColors.textPrimaryDark : AppColors.textPrimary)
        : (isDark ? AppColors.textTertiaryDark : AppColors.textSecondary);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: textColor,
                ),
              ),
            ),
            Container(
              height: 2,
              color: selected ? textColor : Colors.transparent,
            ),
          ],
        ),
      ),
    );
  }
}

class _VideosPanel extends StatelessWidget {
  final List<GroupEventLink> videos;
  final GroupEvent event;
  final bool isDark;

  const _VideosPanel({
    required this.videos,
    required this.event,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final shorts = <GroupEventLink>[];
    final sessions = <GroupEventLink>[];
    for (final link in videos) {
      if (ConnectPostLinkUtils.isYoutubeShort(link.url)) {
        shorts.add(link);
      } else {
        sessions.add(link);
      }
    }

    return Column(
      children: [
        for (var index = 0; index < sessions.length; index++) ...[
          if (index > 0) const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: _VideoLinkCard(
              link: sessions[index],
              event: event,
              isDark: isDark,
            ),
          ),
        ],
        if (sessions.isNotEmpty && shorts.isNotEmpty)
          const SizedBox(height: 16),
        if (shorts.isNotEmpty)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.72,
            ),
            itemCount: shorts.length,
            itemBuilder: (context, index) {
              return _VideoLinkCard(
                link: shorts[index],
                event: event,
                isDark: isDark,
              );
            },
          ),
      ],
    );
  }
}

Future<void> _openLink(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// YouTube thumbnail that plays in the in-app full-screen player; any other
/// video host falls back to the event image and opens externally.
class _VideoLinkCard extends ConsumerWidget {
  final GroupEventLink link;
  final GroupEvent event;
  final bool isDark;

  const _VideoLinkCard({
    required this.link,
    required this.event,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final videoId = YoutubePlayer.convertUrlToId(link.url);
    final placeholderColor = isDark
        ? AppColors.surfaceVariantDark
        : AppColors.grey100;
    final label = link.label?.trim() ?? '';

    return GestureDetector(
      onTap: () => _play(context, ref, videoId),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (videoId != null)
              CachedNetworkImageWidget(
                imageUrl: 'https://img.youtube.com/vi/$videoId/hqdefault.jpg',
                fit: BoxFit.cover,
                errorWidget: ColoredBox(color: placeholderColor),
              )
            else if (event.image != null && !event.image!.isEmpty)
              ResponsiveCoverImage(image: event.image, fit: BoxFit.cover)
            else
              ColoredBox(color: placeholderColor),
            Container(color: Colors.black.withValues(alpha: 0.18)),
            Center(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.82),
                ),
                child: const Icon(
                  AppAssets.play,
                  color: AppColors.primaryDark,
                  size: 24,
                ),
              ),
            ),
            if (label.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 16, 10, 8),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black54],
                    ),
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _play(BuildContext context, WidgetRef ref, String? videoId) {
    ref
        .read(groupEventAnalyticsProvider)
        .eventLinkOpened(
          eventId: event.id,
          groupId: event.groupId,
          kind: GroupEventLinkKind.video,
        );
    if (videoId == null) {
      _openLink(link.url);
      return;
    }
    ref
        .read(mediaAnalyticsProvider)
        .videoOpened(
          surface: VideoSurface.event,
          videoUrl: link.url,
          eventId: event.id,
        );
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'video-player'),
        builder: (_) => YoutubeVideoPlayer(
          videoUrl: link.url,
          title: link.label?.trim() ?? '',
        ),
      ),
    );
  }
}

class _AboutPanel extends StatelessWidget {
  final GroupEvent event;
  final bool isDark;

  const _AboutPanel({required this.event, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final cardColor = isDark
        ? AppColors.cardBackgroundDark
        : AppColors.surfaceWhite;
    final description = event.description?.trim();

    return Column(
      children: [
        _EventInfoCard(event: event, isDark: isDark),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: description != null && description.isNotEmpty
              ? PlanInlineMarkdownView(
                  content: description,
                  fontSize: getLocalizedFontSize(AppTextSize.body),
                )
              : Text(
                  context.l10n.connect_event_about_empty,
                  style: TextStyle(
                    color: isDark
                        ? AppColors.textTertiaryDark
                        : AppColors.textSecondary,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Signed out, this page is open only from a space's landing page link
/// (#1274), and every other page needs a session: instead of being sent to
/// login, the user gets the sign-in prompt again. True when it showed.
bool _promptSignedOutSignIn(BuildContext context, {required String feature}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final auth = container.read(authProvider);
  if (auth.isLoggedIn || auth.isGuest) return false;
  LoginDrawer.showOver(context, feature: feature);
  return true;
}
