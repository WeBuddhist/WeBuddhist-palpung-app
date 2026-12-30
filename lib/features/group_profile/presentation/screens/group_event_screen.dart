import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/deep_linking/space_entry_coordinator.dart';
import 'package:flutter_pecha/core/deep_linking/space_entry_link.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/error/user_error_text.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/core/widgets/screen_cache_builder.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/utils/auth_analytics.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/guest_name_sheet.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_attendance_utils.dart';
import 'package:flutter_pecha/features/group_chat/domain/prayer_room_scope.dart';
import 'package:flutter_pecha/features/group_chat/presentation/widgets/prayer_requests_button.dart';
import 'package:flutter_pecha/features/group_chat/presentation/widgets/prayer_requests_sheet.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/screens/group_event_collection_live_screen.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_opening.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_collection_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_collection_prefetch.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/recently_opened_events.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_join_bar.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_provider.dart';
import 'package:flutter_pecha/features/plans/domain/day_lock.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plan_days_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plans_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_preview/plan_preview_details.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_track/plan_details.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:go_router/go_router.dart';

/// An event, opened directly: its room, or what it is about when there is
/// nothing to read or watch in it.
///
/// Someone who has not joined it looks around, with Join in a bar at the
/// bottom. Opening it never joins them, enrols them in its series, or marks
/// anything as read. Joining leaves them where they are: the bar goes, and
/// what is only for those who joined comes in around the open text and video.
class GroupEventScreen extends ConsumerStatefulWidget {
  const GroupEventScreen({
    super.key,
    required this.eventId,
    this.openPrayerRequests = false,
    this.joinOnOpen = false,
    this.fromLive = false,
    this.source,
  });

  final String eventId;

  /// Shows the event's prayer requests once it is open. Set from a
  /// prayer-request notification tap.
  final bool openPrayerRequests;

  /// The person pressed Join where they opened the event from: they are
  /// joined once it has opened.
  final bool joinOnOpen;

  /// The person comes from the event's live stream: see [EventEntry.live].
  final bool fromLive;

  /// Where the event was opened from, carried on `group_event_viewed`.
  final String? source;

  @override
  ConsumerState<GroupEventScreen> createState() => _GroupEventScreenState();
}

class _GroupEventScreenState extends ConsumerState<GroupEventScreen> {
  /// For work that goes on when the page is left.
  late final ProviderContainer _container;

  /// The event as last loaded: a refresh that fails leaves it on screen.
  GroupEvent? _event;

  /// Joined here, until the server's answer says so too.
  bool? _joinedOverride;
  bool get _isJoined => _joinedOverride ?? _event?.isJoined ?? false;

  /// What the event opened on; null while that is being found out.
  EventOpening? _opening;

  /// Counts the tries, so a late answer to an earlier one is dropped.
  int _tries = 0;
  bool _isFinding = false;

  /// The event was over as it opened: it is only looked back on.
  bool _isPast = false;

  /// Whether the person was in the event when it last opened or changed
  /// over; [_isJoined] can have moved on since.
  bool _openedJoined = false;

  /// The event's plan shows as the person's own, with what they completed,
  /// rather than as a preview.
  bool _showsOwnPlan = false;

  /// Keeps the room as it is while [_showsOwnPlan] changes.
  late final _session = EventRoomSession(onLeft: _onLeftEvent);

  /// A page of the info shown in the room's place is open over its About.
  bool _infoPageOpen = false;

  /// The event's chants for the reader, made anew as the person joins.
  NavigationContext? _chants;

  /// Kept alive until the event is left, so the chants its reader finishes
  /// are recorded and shown as done the next time.
  final Map<String, ProviderSubscription<Object?>> _completions = {};

  bool _isJoining = false;
  late bool _joinWanted = widget.joinOnOpen;
  bool _viewTracked = false;
  bool _collectionsFetchedAhead = false;
  bool _spaceEntryPrompted = false;

  /// A notification's prayer requests are still to be shown.
  late bool _requestsWanted = widget.openPrayerRequests;
  bool _startsOnRequests = false;

  /// Takes Join away once the event is over.
  late final Timer _overCheck;
  bool _shownOver = false;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    ref.listenManual<AsyncValue<Either<Failure, GroupEvent>>>(
      groupEventDetailProvider(widget.eventId),
      (_, next) {
        final event = ScreenCacheBuilder.loadedOf(next);
        if (event != null) _afterFrame(() => _onEvent(event));
      },
      fireImmediately: true,
    );
    _awaitSpaceEntryEvent();
    _awaitSpaceEntryJoin();
    if (_requestsWanted && !_hasSession) {
      // `/home` is guest-accessible, so the query alone is no proof of login.
      _requestsWanted = false;
      _afterFrame(
        () => LoginDrawer.show(context, ref, feature: 'prayer_requests'),
      );
    }
    _overCheck = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isOver != _shownOver) setState(() {});
    });
  }

  @override
  void dispose() {
    _overCheck.cancel();
    for (final completion in _completions.values) {
      completion.close();
    }
    _session.dispose();
    super.dispose();
  }

  /// Not while the tree builds, which providers can tell of a change in.
  void _afterFrame(VoidCallback run) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) run();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool get _hasSession {
    final auth = ref.read(authProvider);
    return auth.isLoggedIn && !auth.isGuest;
  }

  bool get _isOver => _event?.isOverAt(DateTime.now()) ?? false;

  // ── From a space's landing page (#1274) ────────────────────────────────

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
        _afterFrame(() {
          if (!_isPendingSpaceEntry()) return;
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

  /// Once a space entry link has made the user part of this event, it is
  /// theirs on the spot, as when they press Join (#1274).
  void _awaitSpaceEntryJoin() {
    ref.listenManual<String?>(spaceEntryJoinedProvider, (_, eventId) {
      if (eventId != widget.eventId) return;
      _afterFrame(() {
        ref.read(spaceEntryJoinedProvider.notifier).state = null;
        setState(() => _joinedOverride = true);
        unawaited(_followJoined());
      });
    }, fireImmediately: true);
  }

  /// This page is the event of a space entry link and the user has no
  /// session yet.
  bool _isPendingSpaceEntry() =>
      ref.read(pendingSpaceEntryProvider)?.eventId == widget.eventId &&
      !ref.read(authProvider).hasSession;

  /// Signed out, the sign-in prompt ("Continue as guest" or sign in) shows
  /// over the event; a guest without an account is asked for their name.
  /// Either can be closed; Join asks again, as it does for anyone without a
  /// session.
  void _promptSignInForSpaceEntry() {
    if (ref.read(authProvider).isGuest) {
      unawaited(
        continueAsGuestAccount(context, ref, source: AuthSource.spaceEntry),
      );
      return;
    }
    LoginDrawer.show(context, ref, feature: 'space_entry');
  }

  // ── Opening ────────────────────────────────────────────────────────────

  void _onEvent(GroupEvent event) {
    setState(() {
      _event = event;
      // The server has caught up with what was done here.
      if (_joinedOverride == event.isJoined) _joinedOverride = null;
    });
    if (!_viewTracked) {
      _viewTracked = true;
      unawaited(
        ref.read(recentlyOpenedEventsProvider.notifier).opened(event.id),
      );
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
    _fetchCollectionsAhead(event);
    switch (_opening) {
      case null:
        if (!_isFinding) unawaited(_open());
      // The copy kept on the phone had nothing to open yet.
      case EventInfoOpening(problem: null) when canEnterGroupEvent(event):
        if (!_isFinding) unawaited(_open());
      default:
        unawaited(_followJoined());
    }
  }

  /// The texts of the event's collections are fetched ahead for whoever has
  /// joined it, and for anyone once it is live or about to be: see
  /// [fetchEventCollectionsAhead].
  void _fetchCollectionsAhead(GroupEvent event) {
    if (_collectionsFetchedAhead || event.practiceCollectionIds.isEmpty) return;
    final now = DateTime.now();
    if (event.isOverAt(now) ||
        !_isJoined &&
            !event.isLiveAt(now) &&
            !event.isLiveAt(now.add(const Duration(hours: 1)))) {
      return;
    }
    _collectionsFetchedAhead = true;
    unawaited(fetchEventCollectionsAhead(_container, event));
  }

  /// Finds what the event opens on, and shows it. See [findEventOpening] for
  /// [evenIfMissing].
  Future<void> _open({bool evenIfMissing = false}) async {
    final event = _event!;
    final joined = _isJoined;
    final tryId = ++_tries;
    _isFinding = true;
    if (evenIfMissing) {
      // Asked again: the answer they had is kept otherwise.
      if (_seriesIdOf(event) case final id?) {
        ref.invalidate(seriesByIdProvider(id));
      }
      if (_planIdOf(event) case final id?) {
        ref.invalidate(planByIdFutureProvider(id));
      }
    }
    // The room reads it as it opens.
    if (joined) await ref.read(eventLastViewProvider).load(event.id);
    EventOpening opening;
    try {
      opening = await findEventOpening(
        _container,
        event,
        joined: joined,
        fromLive: widget.fromLive,
        now: DateTime.now(),
        evenIfMissing: evenIfMissing,
      );
    } catch (_) {
      opening = const EventInfoOpening(problem: EventOpeningProblem.notLoaded);
    }
    if (!mounted || tryId != _tries) return;

    final past = event.isOverAt(DateTime.now());
    var ownPlan = false;
    if (opening case EventPlanOpening(seriesId: final seriesId?)) {
      // Looking back enrols no one, but shows the recordings in every
      // language, which only the plan page does.
      ownPlan = past ? _hasSession : joined && await _enrol(seriesId);
      if (!mounted || tryId != _tries) return;
    }
    final hasRequests =
        joined &&
        event.chatEnabled &&
        Brand.featurePrayerRequests &&
        opening is! EventInfoOpening;
    setState(() {
      _isFinding = false;
      _opening = opening;
      _infoPageOpen = false;
      _isPast = past;
      _openedJoined = joined;
      _showsOwnPlan = ownPlan;
      _chants = _chantsOf(event, opening, takesPart: joined && !past);
      _startsOnRequests = _requestsWanted && hasRequests;
      if (_startsOnRequests) _requestsWanted = false;
    });
    if (joined) _onTakingPart(event, opening);
    unawaited(_followJoined());
    if (_joinWanted) {
      _joinWanted = false;
      if (!_isJoined) unawaited(_join());
    }
  }

  /// The person is in the event now, whether it opened so or they just joined.
  void _onTakingPart(GroupEvent event, EventOpening opening) {
    final target = opening.target;
    if (target != null && !_isPast) {
      ref
          .read(groupEventAnalyticsProvider)
          .eventLiveEntered(
            eventId: event.id,
            groupId: event.groupId,
            participation: participationOf(event),
            target: target,
          );
    }
    if (_requestsWanted) {
      _requestsWanted = false;
      unawaited(
        PrayerRequestsSheet.show(
          context,
          scope: PrayerRoomScope.event(event.id),
          source: 'event_page',
        ),
      );
    }
  }

  /// Changes the open room over when the person has joined or left the event
  /// since: here, from what the event is about, or on the server.
  Future<void> _followJoined() async {
    final event = _event;
    final opening = _opening;
    final joined = _isJoined;
    if (event == null || opening == null || _isFinding) return;
    if (joined == _openedJoined) return;
    if (joined && !_isPast && _lacksItsText(event, opening)) {
      // Kept from them before they joined, as a private space's is.
      return _open(evenIfMissing: true);
    }
    final tryId = ++_tries;
    setState(() {
      _openedJoined = joined;
      _chants = _chantsOf(event, opening, takesPart: joined && !_isPast);
    });
    if (joined) {
      _fetchCollectionsAhead(event);
      _onTakingPart(event, opening);
    }
    if (_isPast) return;
    if (opening case EventPlanOpening(seriesId: final seriesId?)) {
      if (joined && !await _enrol(seriesId)) return;
      if (!mounted || tryId != _tries) return;
      // Only once its day is in, for the room to go on without a gap. Until
      // then, or when it does not load, the plan stays as it was.
      final (:loaded, :release) = await _loadDay(opening, own: joined);
      if (mounted && tryId == _tries && loaded) {
        setState(() => _showsOwnPlan = joined);
      }
      // Once the page that took over reads it itself.
      _afterFrame(release);
      if (!mounted) release();
    }
  }

  /// Whether [opening] is the stream alone of an [event] that has a plan or
  /// chants as well.
  static bool _lacksItsText(GroupEvent event, EventOpening opening) =>
      opening is EventCollectionOpening &&
      opening.collections.isEmpty &&
      (_seriesIdOf(event) != null ||
          _planIdOf(event) != null ||
          event.practiceCollectionIds.isNotEmpty);

  static String? _seriesIdOf(GroupEvent event) =>
      event.series?.id ?? event.seriesId;
  static String? _planIdOf(GroupEvent event) => event.plan?.id ?? event.planId;

  /// Loads the day the room's text is of, and holds it until `release`.
  Future<({bool loaded, VoidCallback release})> _loadDay(
    EventPlanOpening opening, {
    required bool own,
  }) async {
    final day = PlanDaysParams(planId: opening.plan.id, dayNumber: opening.day);
    Future<bool> settled<T>(Future<Either<Failure, T>> content) async {
      try {
        return (await content).fold(
          (failure) => failure is DayLockedFailure,
          (_) => true,
        );
      } catch (_) {
        return false;
      }
    }

    if (own) {
      final held = _container.listen(
        userPlanDayContentFutureProvider(day).future,
        (_, _) {},
      );
      return (loaded: await settled(held.read()), release: held.close);
    }
    final held = _container.listen(
      planDayContentFutureProvider(day).future,
      (_, _) {},
    );
    return (loaded: await settled(held.read()), release: held.close);
  }

  /// Puts someone who joined in the event's series. When that fails they go
  /// on with the preview of its plan, and it is tried again the next time.
  Future<bool> _enrol(String seriesId) async {
    final failure = await enrolInEventSeries(_container, seriesId);
    if (failure == null) return true;
    if (mounted) {
      _showError(
        actionErrorTextOr(
          context.l10n,
          failure.failure,
          context.l10n.series_enroll_error,
        ),
      );
    }
    return false;
  }

  /// The event's chants on one page; without completions unless the person
  /// [takesPart].
  NavigationContext? _chantsOf(
    GroupEvent event,
    EventOpening opening, {
    required bool takesPart,
  }) {
    if (opening is! EventCollectionOpening) return null;
    final collections = opening.collections;
    if (collections.isEmpty) return null;
    final completions = {
      if (takesPart)
        for (final collection in collections)
          collection.id: _completionOf(event, collection),
    };
    return groupEventCollectionNavigationContext(
      eventId: event.id,
      groupId: event.groupId,
      collections: collections,
      completionOf:
          (id) =>
              completions[id] ??
              const GroupRecitationCollectionCompletionState(),
      groupName: event.groupName,
      readOnly: !takesPart,
    );
  }

  GroupRecitationCollectionCompletionState _completionOf(
    GroupEvent event,
    GroupRecitationCollection collection,
  ) {
    final provider = groupRecitationCollectionCompletionProvider(
      GroupRecitationCollectionKey(
        groupId: event.groupId,
        collectionId: collection.id,
      ),
    );
    _completions[collection.id] ??= _container.listen(provider, (_, _) {});
    return _container.read(provider);
  }

  // ── Joining ────────────────────────────────────────────────────────────

  Future<void> _join() async {
    final event = _event;
    if (event == null || _isJoining || _isOver) return;
    if (!_hasSession) {
      LoginDrawer.show(context, ref, feature: 'event_attend');
      return;
    }

    final participation = groupEventJoinParticipation(event);
    setState(() => _isJoining = true);
    final result = await joinGroupEventEnsuringGroupMembership(
      container: _container,
      event: event,
      participationType: participation,
    );
    final failure = result.fold((failure) => failure, (_) => null);
    if (failure == null) {
      _container
          .read(groupEventAnalyticsProvider)
          .eventAttended(
            eventId: event.id,
            groupId: event.groupId,
            participation: participation,
          );
      refreshGroupEvent(_container, event);
    }
    if (!mounted) return;
    setState(() {
      _isJoining = false;
      if (failure == null) {
        _joinedOverride = true;
        // They stay where they are; the notification was not for them.
        _requestsWanted = false;
      }
    });
    if (failure == null) {
      await _followJoined();
    } else {
      _showError(
        actionErrorTextOr(
          context.l10n,
          failure,
          context.l10n.onboarding_live_events_join_failed,
        ),
      );
    }
  }

  /// They left the event, and stay on its page, with Join again. Said at
  /// once: nothing may take them for joined, and join them again, meanwhile.
  void _onLeftEvent() {
    if (!mounted) return;
    setState(() => _joinedOverride = false);
    unawaited(_followJoined());
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
  }

  /// Back where the event was opened from, or Home when nothing is under it.
  Future<void> _leave() async {
    if (await Navigator.maybePop(context) || !mounted) return;
    context.go(AppRoutes.home);
  }

  // ── What shows ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final eventAsync = ref.watch(groupEventDetailProvider(widget.eventId));
    _shownOver = _isOver;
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
        // Blocked by what is open in the page, which Back closes: a task in
        // the Plan tab, or a page of the event's info.
        if (ref.read(authProvider).hasSession ||
            _session.tasks.isOpen ||
            _opening is EventInfoOpening && _infoPageOpen) {
          return;
        }
        // Leaving the event says no to it: signing in from login afterwards
        // does not join it.
        ref.read(pendingSpaceEntryProvider.notifier).state = null;
        context.go(AppRoutes.login);
      },
      // The bar is outside the room, so nothing in it changes place, or is
      // built anew, as the bar comes and goes.
      child: Scaffold(
        body: _buildBody(eventAsync),
        bottomNavigationBar: _buildBottomBar(),
      ),
    );
  }

  Widget? _buildBottomBar() {
    if (_opening == null) return null;
    final problem = switch (_opening) {
      EventInfoOpening(:final problem) => problem,
      _ => null,
    };
    final bars = [
      if (problem != null)
        EventRetryBar(
          message: switch (problem) {
            EventOpeningProblem.chantsMissing =>
              context.l10n.event_room_chants_missing,
            EventOpeningProblem.notLoaded => context.l10n.something_went_wrong,
          },
          onRetry: _retry,
        ),
      if (!_isJoined && !_shownOver)
        EventJoinBar(onJoin: _join, isJoining: _isJoining),
    ];
    return switch (bars) {
      [] => null,
      [final bar] => bar,
      _ => Column(mainAxisSize: MainAxisSize.min, children: bars),
    };
  }

  /// Another try at what did not load, with what does.
  void _retry() {
    setState(() => _opening = null);
    unawaited(_open(evenIfMissing: true));
  }

  Widget _buildBody(AsyncValue<Either<Failure, GroupEvent>> eventAsync) {
    final event = _event;
    final opening = _opening;
    if (event == null) {
      return _buildPage(
        ScreenCacheBuilder<GroupEvent>(
          value: eventAsync,
          skeleton: const _Loading(),
          onRetry:
              () => ref.invalidate(groupEventDetailProvider(widget.eventId)),
          // Shown from the next frame, once taken in.
          data: (_) => const _Loading(),
        ),
      );
    }
    final joined = _isJoined;
    final initialTab = _startsOnRequests ? EventRoomTab.requests : null;
    return switch (opening) {
      null => _buildPage(const _Loading()),
      EventInfoOpening() => _buildPage(
        EventInfoView(
          eventId: event.id,
          event: event,
          onLeft: _onLeftEvent,
          onPageChanged: (open) => _infoPageOpen = open,
          header:
              event.image == null || event.image!.isEmpty
                  ? null
                  : AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ResponsiveCoverImage(
                      image: event.image,
                      fit: BoxFit.cover,
                    ),
                  ),
        ),
      ),
      EventPlanOpening() when _showsOwnPlan => PlanDetails(
        plan: opening.userPlan,
        selectedDay: opening.day,
        startDate: opening.userPlan.effectiveStartDate,
        seriesId: opening.seriesId,
        eventId: event.id,
        showLiveStream: opening.online,
        liveTextId: opening.livePosition?.textId,
        liveSegmentId: opening.livePosition?.segmentId,
        readOnly: _isPast,
        joined: joined,
        session: _session,
        initialTab: initialTab,
      ),
      EventPlanOpening() => PlanPreviewDetails(
        plan: opening.plan,
        seriesId: opening.seriesId,
        initialDay: opening.day,
        eventId: event.id,
        showLiveStream: opening.online,
        liveTextId: opening.livePosition?.textId,
        liveSegmentId: opening.livePosition?.segmentId,
        readOnly: _isPast,
        joined: joined,
        session: _session,
        initialTab: initialTab,
      ),
      EventCollectionOpening() => GroupEventCollectionLiveScreen(
        event: event,
        online: opening.online,
        navigationContext: _chants,
        readOnly: _isPast,
        joined: joined,
        initialTab: initialTab,
        onLeft: _onLeftEvent,
      ),
    };
  }

  /// [child] under a bar to leave by, where there is no room to bring its own.
  Widget _buildPage(Widget child) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                SizedBox(
                  width: kToolbarHeight,
                  child: IconButton(
                    icon: const Icon(AppAssets.arrowLeft),
                    tooltip: context.l10n.back,
                    onPressed: _leave,
                  ),
                ),
                const Spacer(),
                // In a room they have a tab.
                if (Brand.featurePrayerRequests &&
                    _opening is EventInfoOpening &&
                    _isJoined)
                  PrayerRequestsIconButton(eventId: widget.eventId),
                const SizedBox(width: 4),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}
