import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/core/widgets/skeletons/skeletons.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_provider.dart';
import 'package:flutter_pecha/features/plans/data/utils/plan_utils.dart';
import 'package:flutter_pecha/features/plans/data/utils/series_plan_utils.dart';
import 'package:flutter_pecha/features/plans/domain/entities/plan.dart';
import 'package:flutter_pecha/features/plans/domain/day_lock.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plan_days_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_room_day_text.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/plan_analytics.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_days_model.dart';
import 'package:flutter_pecha/features/practice/presentation/providers/routine_api_providers.dart';
import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../day_carousel.dart';
import '../day_locked_view.dart';
import '../plan_cover_image.dart';
import '../plan_navigation/plan_embedded_host.dart';
import 'preview_activity_list.dart';

/// A preview screen for viewing plan content before enrollment.
/// Unlike PlanDetails, this screen:
/// - Uses Plan domain entity
/// - Has no completion status tracking
/// - Has no task toggle functionality (read-only preview)
/// - Has "Start Reading" button to begin reading without enrolling
class PlanPreviewDetails extends ConsumerStatefulWidget {
  const PlanPreviewDetails({
    super.key,
    required this.plan,
    this.seriesId,
    this.initialDay,
    this.eventId,
    this.showLiveStream = false,
    this.liveTextId,
    this.liveSegmentId,
    this.readOnly = false,
    this.joined = false,
    this.session,
    this.initialTab,
  });

  final Plan plan;
  final String? seriesId;

  /// The group event this preview was opened from: the page is then the
  /// event's room.
  final String? eventId;

  /// Followed online, so the event's room starts with the video.
  final bool showLiveStream;

  /// When set, the room's text is this live-tracked one.
  final String? liveTextId;
  final String? liveSegmentId;

  /// When non-null, the day carousel opens on this day instead of computing
  /// a default from the plan start date. Used by deep links so the recipient
  /// lands on the same day that was shared.
  final int? initialDay;

  /// A finished event looked back on: no "Add to Routine", and group
  /// accumulation tasks do not open the counter.
  final bool readOnly;

  /// Whether the person has joined the event: see [EventRoom.joined]. Until
  /// they do, its plan is not added to their practices and a group
  /// accumulation task does not open the counter, as in a finished event.
  final bool joined;

  /// The event's room, when another page of it can take over from this one.
  final EventRoomSession? session;

  /// The tab the event's room opens on.
  final EventRoomTab? initialTab;

  /// In an event the person takes no part in.
  bool get _onlyLooks => readOnly || eventId != null && !joined;

  @override
  ConsumerState<PlanPreviewDetails> createState() => _PlanPreviewDetailsState();
}

final _logger = AppLogger('PlanPreviewDetails');

class _PlanPreviewDetailsState extends ConsumerState<PlanPreviewDetails>
    with DayUnlockRebuild, EventRoomDayText {
  late int selectedDay;

  /// The day the page opened on; the room's text stays with it.
  late final int _roomDay;

  /// Hosts a task opened from the room's day list.
  late final _embedded = widget.session?.tasks ?? PlanEmbeddedController();

  @override
  void initState() {
    super.initState();
    // Use the explicit initial day when provided (e.g. from a plan-day deep
    // link), otherwise fall back to computing today's day from the start date.
    selectedDay =
        widget.initialDay?.clamp(1, widget.plan.totalDays) ??
        _defaultSelectedDay();
    _roomDay = selectedDay;
    selectedDay = widget.session?.pickedDay ?? selectedDay;
    ref
        .read(planAnalyticsProvider)
        .planPreviewed(
          planId: widget.plan.id,
          planName: widget.plan.title,
          totalDays: widget.plan.totalDays,
          source: _previewSource,
        );
  }

  @override
  void dispose() {
    if (widget.session == null) _embedded.dispose();
    super.dispose();
  }

  PlanDaysParams get _selectedDayParams =>
      PlanDaysParams(planId: widget.plan.id, dayNumber: selectedDay);

  /// Days the server refused as locked (403 `DAY_LOCKED`) during this visit,
  /// by day number. Kept up to date by [_selectedDayLock].
  final Map<int, DayLock> _serverLocks = {};

  /// The plan's days as last loaded, or null while loading or failed.
  List<PlanDaysModel>? _loadedDays() => ref
      .watch(planDaysByPlanIdFutureProvider(widget.plan.id))
      .valueOrNull
      ?.fold((_) => null, (days) => days);

  /// The author's lock keeping the selected day closed, or null when it is
  /// open. Read from the days list and the day itself (see [closingLock]),
  /// and from a 403 `DAY_LOCKED` refusal.
  DayLock? _selectedDayLock() {
    final dayAsync = ref.watch(
      planDayContentFutureProvider(_selectedDayParams),
    );
    final failure = dayAsync.valueOrNull?.fold((f) => f, (_) => null);
    if (failure is DayLockedFailure) {
      // Remembered for the day strip, which reads only the days list.
      _serverLocks[selectedDay] = failure.lock;
      return failure.lock;
    }
    if (dayAsync.valueOrNull?.isRight() ?? false) {
      _serverLocks.remove(selectedDay);
    }
    final listLock =
        _loadedDays()
            ?.where((day) => day.dayNumber == selectedDay)
            .firstOrNull
            ?.lock;
    final detailLock = dayAsync.valueOrNull?.fold((_) => null, (d) => d.lock);
    return closingLock(listLock: listLock, detailLock: detailLock);
  }

  /// Whether the server refuses the selected day although its unlock time has
  /// passed here: this device's clock is ahead of the server's.
  bool _refusedPastUnlock() {
    final failure = ref
        .watch(planDayContentFutureProvider(_selectedDayParams))
        .valueOrNull
        ?.fold((f) => f, (_) => null);
    return failure is DayLockedFailure && !failure.lock.isClosedByAuthor();
  }

  /// A lock may have opened: fetch the days list and the selected day again,
  /// and every day the server refused whose lock has passed.
  @override
  void onDayUnlockDue() {
    final opened = daysOpenedSince(_serverLocks);
    _serverLocks.removeWhere((day, _) => opened.contains(day));
    ref.invalidate(planDaysByPlanIdFutureProvider(widget.plan.id));
    for (final day in {selectedDay, ...opened}) {
      ref.invalidate(
        planDayContentFutureProvider(
          PlanDaysParams(planId: widget.plan.id, dayNumber: day),
        ),
      );
    }
  }

  PlanPreviewSource get _previewSource {
    if (widget.eventId != null) return PlanPreviewSource.event;
    if (widget.seriesId != null) return PlanPreviewSource.series;
    return PlanPreviewSource.catalog;
  }

  /// For fixed-date plans that have already started, default the carousel
  /// to today's plan day so an unenrolled visitor sees they'd be joining
  /// mid-stream. Before the start date (or for flexible plans without a
  /// start date), default to Day 1. After the plan has ended, clamp to the
  /// final day.
  int _defaultSelectedDay() {
    final startDate = widget.plan.startDate;
    if (startDate == null) return 1;
    final day = PlanUtils.dayNumberFor(
      startDate,
      DateTime.now(),
      widget.plan.totalDays,
    );
    final selected = day < 1 ? 1 : day;
    _logger.info(
      '[ENROLL-DAY] preview ${widget.plan.id} '
      'startDate=${startDate.toIso8601String()} '
      'totalDays=${widget.plan.totalDays} default=$selected',
    );
    return selected;
  }

  bool _isPlanInRoutine(RoutineData routineData) {
    return routineData.blocks.any(
      (block) => block.items.any(
        (item) => item.representsStandalonePlan(widget.plan.id),
      ),
    );
  }

  /// True when the plan has a fixed start date that is strictly after today's
  /// local calendar date. The backend blocks enrolling in future-dated plans,
  /// so the bottom "Add to Routine" button is hidden in that case to avoid a
  /// guaranteed-failure tap and the downstream "Plan not found" snackbar in
  /// the routine screen. Flexible plans (`startDate == null`) are unaffected.
  bool _isFuturePlan() {
    final startDate = widget.plan.startDate;
    if (startDate == null) return false;
    final today = DateUtils.dateOnly(DateTime.now());
    final start = DateUtils.dateOnly(startDate.toLocal());
    return start.isAfter(today);
  }

  void _handleAddToRoutine() {
    final isGuest = ref.read(authProvider).isGuest;
    if (isGuest) {
      LoginDrawer.show(context, ref, feature: 'plan_add_to_routine');
      return;
    }
    ref
        .read(planAnalyticsProvider)
        .planAddedToPractices(
          planId: widget.plan.id,
          planName: widget.plan.title,
        );
    context.pushNamed('edit-routine', extra: {'initialPlan': widget.plan});
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.plan.language;
    final authState = ref.watch(authProvider);
    final isGuest = authState.isGuest;
    final alreadyInRoutine = _isCurrentlyInRoutine();
    final isFuturePlan = _isFuturePlan();
    scheduleDayUnlock([
      ...?_loadedDays()?.map((day) => day.lock),
      if (_selectedDayLock() case final lock?) lock,
      ..._serverLocks.values,
    ], refusedPastUnlock: _refusedPastUnlock());

    final canAdd = !widget._onlyLooks && !alreadyInRoutine && !isFuturePlan;
    final eventId = widget.eventId;
    if (eventId != null) {
      return _buildEventRoom(eventId, language, isGuest, canAdd: canAdd);
    }

    return Scaffold(
      appBar: _buildAppBar(context, alreadyInRoutine),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PlanCoverImage(image: widget.plan.coverImage),
                  _buildDayCarouselSection(language),
                  _buildDayContentSection(context, language),
                ],
              ),
            ),
          ),
          if (canAdd) _buildBottomButton(context, isGuest),
        ],
      ),
    );
  }

  Widget _buildEventRoom(
    String eventId,
    String language,
    bool isGuest, {
    required bool canAdd,
  }) {
    final dayAsync = ref.watch(
      planDayContentFutureProvider(
        PlanDaysParams(planId: widget.plan.id, dayNumber: _roomDay),
      ),
    );
    final content = dayAsync.valueOrNull?.fold((_) => null, (day) => day);
    final lock = content?.lock;
    final isOpen =
        content != null && !(lock != null && lock.isClosedByAuthor());
    prepareRoomText(
      isOpen
          ? EventRoomDayTasks.ofPlan(
              content.tasks ?? const [],
              audioUrl: content.audioUrl,
            )
          : null,
      settled: dayAsync.hasValue || dayAsync.hasError,
      planId: widget.plan.id,
      dayNumber: _roomDay,
      planLanguage: language,
      eventId: eventId,
      liveTextId: widget.liveTextId,
      liveSegmentId: widget.liveSegmentId,
    );
    final pickedDay = ref
        .watch(planDayContentFutureProvider(_selectedDayParams))
        .valueOrNull
        ?.fold((_) => null, (day) => day);
    takeOverOpenTask(
      _embedded,
      pickedDay == null
          ? null
          : EventRoomDayTasks.ofPlan(
              pickedDay.tasks ?? const [],
              audioUrl: pickedDay.audioUrl,
            ),
      dayNumber: selectedDay,
    );
    return EventRoom(
      key: widget.session?.roomKey,
      eventId: eventId,
      title: widget.plan.title,
      online: widget.showLiveStream,
      readOnly: widget.readOnly,
      joined: widget.joined,
      initialTab: widget.initialTab,
      onLeft: widget.session?.onLeft,
      cover: ResponsiveCoverImage(
        image: widget.plan.coverImage,
        fit: BoxFit.cover,
      ),
      replaysOf: (_, liveVideoIds) => _dayReplays(liveVideoIds),
      dayHasBegun: _dayHasBegun,
      text: roomText,
      textLoading: roomTextLoading,
      day: EventRoomDay(
        controller: _embedded,
        builder: (context, openText) => Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    _buildDayCarouselSection(language),
                    _buildDayContentSection(
                      context,
                      language,
                      openRoomText: openText,
                    ),
                  ],
                ),
              ),
            ),
            if (canAdd) _buildBottomButton(context, isGuest),
          ],
        ),
      ),
    );
  }

  /// Whether the selected day's sessions can already have happened: any
  /// past day, or today once the event's start has passed (or is unknown).
  /// All of them have once the event is over, whatever date the plan starts
  /// on: one without dates starts on the day it is opened.
  bool _dayHasBegun(GroupEvent? event) {
    if (widget.readOnly) return true;
    final planStart = widget.plan.startDate;
    if (planStart != null) {
      final today = PlanUtils.daysBetween(planStart, DateTime.now()) + 1;
      if (selectedDay < today) return true;
      if (selectedDay > today) return false;
    }
    final start = event?.startDate;
    return start == null || !DateTime.now().isBefore(start);
  }

  /// The selected day's recordings, minus the streams that are live right
  /// now. Null while the day is still loading; a locked day offers none.
  List<EventReplay>? _dayReplays(Iterable<String> liveVideoIds) {
    if (_selectedDayLock() != null) return const [];
    final day =
        ref.watch(planDayContentFutureProvider(_selectedDayParams)).valueOrNull;
    if (day == null) return null;
    final videos = day.fold((_) => null, (content) => content.videos);
    if (videos == null || videos.isEmpty) return const [];
    return EventReplays.of(
      videos,
      dayNumber: selectedDay,
      excludeVideoIds: liveVideoIds,
    );
  }

  bool _isCurrentlyInRoutine() {
    final routineAsync = ref.watch(userRoutineProvider);
    final routineData = routineAsync.valueOrNull;
    if (routineData == null) return false;
    return _isPlanInRoutine(routineData);
  }

  AppBar _buildAppBar(BuildContext context, bool alreadyInRoutine) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(AppAssets.arrowLeft),
        onPressed: () => context.pop(),
      ),
      title: Text(widget.plan.title, style: const TextStyle(fontSize: 20)),
      elevation: 0,
      actions: const [],
    );
  }

  Widget _buildDayCarouselSection(String language) {
    final planDays = ref.watch(planDaysByPlanIdFutureProvider(widget.plan.id));

    return planDays.when(
      data: (daysEither) {
        return daysEither.fold(
          (failure) => _buildEmptyDayCarouselState(context),
          (days) {
            if (days.isEmpty) {
              return _buildEmptyDayCarouselState(context);
            }
            return _buildDayCarousel(language, days);
          },
        );
      },
      loading: () => const DayCarouselSkeleton(),
      error: (error, stackTrace) => const SizedBox.shrink(),
    );
  }

  Widget _buildDayCarousel(String language, List<PlanDaysModel> days) {
    return DayCarousel(
      language: language,
      days: days,
      selectedDay: selectedDay,
      lockFutureDays: true,
      serverLocks: Map.unmodifiable(_serverLocks),
      previewUnlockDayCount: _firstPlanPreviewUnlockDayCount(ref),
      startDate: widget.plan.startDate ?? DateTime.now(),
      dayCompletionStatus: null, // No completion status in preview mode
      onDaySelected: (day) {
        setState(() {
          selectedDay = day;
        });
        widget.session?.pickedDay = day;
      },
    );
  }

  int _firstPlanPreviewUnlockDayCount(WidgetRef ref) {
    final seriesId = widget.seriesId;
    if (seriesId != null) {
      final seriesAsync = ref.watch(seriesByIdProvider(seriesId));
      return seriesAsync.when(
        data:
            (either) => either.fold(
              (_) => _previewUnlockDayCountFromSeriesList(ref),
              (series) => SeriesPlanUtils.previewUnlockDayCountForPlan(
                widget.plan.id,
                series: series,
              ),
            ),
        loading: () => 0,
        error: (_, __) => _previewUnlockDayCountFromSeriesList(ref),
      );
    }
    return _previewUnlockDayCountFromSeriesList(ref);
  }

  int _previewUnlockDayCountFromSeriesList(WidgetRef ref) {
    final seriesAsync = ref.watch(seriesListFutureProvider);
    return seriesAsync.when(
      data:
          (either) => either.fold(
            (_) => 0,
            (seriesList) => SeriesPlanUtils.previewUnlockDayCountForPlan(
              widget.plan.id,
              seriesList: seriesList,
            ),
          ),
      loading: () => 0,
      error: (_, __) => 0,
    );
  }

  /// [openRoomText] shows the room's Text tab, where today's chant opens.
  Widget _buildDayContentSection(
    BuildContext context,
    String language, {
    VoidCallback? openRoomText,
  }) {
    final dayContent = ref.watch(
      planDayContentFutureProvider(
        PlanDaysParams(planId: widget.plan.id, dayNumber: selectedDay),
      ),
    );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDayTitle(context, language, selectedDay),
          if (_selectedDayLock() case final lock?)
            DayLockedView(lock: lock)
          else
            dayContent.when(
              data: (contentEither) {
                return contentEither.fold(
                  (failure) => _buildDayContentError(context),
                  (content) {
                    final tasks = content.tasks ?? [];
                    if (openRoomText != null && tasks.isEmpty) {
                      return const EventRoomEmptyDay();
                    }
                    return PreviewActivityList(
                      language: language,
                      tasks: tasks,
                      // An event's recordings live in the Replays menu.
                      videos: openRoomText != null ? const [] : content.videos,
                      today: selectedDay,
                      totalDays: widget.plan.totalDays,
                      planId: widget.plan.id,
                      dayNumber: selectedDay,
                      dayAudioUrl: content.audioUrl,
                      eventId: widget.eventId,
                      isOnlineAttendee: widget.showLiveStream,
                      onPracticeLocked:
                          widget._onlyLooks ? _showPracticeLocked : null,
                      onOpenTask:
                          openRoomText == null
                              ? null
                              : (taskId) {
                                if (selectedDay != _roomDay ||
                                    taskId != roomTextTaskId) {
                                  return false;
                                }
                                openRoomText();
                                return true;
                              },
                    );
                  },
                );
              },
              loading: () => const DayContentSkeleton(),
              error: (error, stackTrace) => _buildDayContentError(context),
            ),
        ],
      ),
    );
  }

  Widget _buildDayContentError(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.plan_day_tasks_load_error,
          style: TextStyle(color: Colors.red[600]),
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: () {
            ref.invalidate(planDayContentFutureProvider);
          },
          child: Text(context.l10n.retry),
        ),
      ],
    );
  }

  Widget _buildEmptyDayCarouselState(BuildContext context) {
    return Container(
      height: 80,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Center(child: Text(context.l10n.no_days_available)),
    );
  }

  Widget _buildDayTitle(BuildContext context, String language, int day) {
    return Align(
      alignment: Alignment.topLeft,
      child: Text(
        context.l10n.plan_day_of(day, widget.plan.totalDays),
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          fontFamily: "Inter",
        ),
      ),
    );
  }

  void _showPracticeLocked() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.connect_event_join_to_practice)),
    );
  }

  Widget _buildBottomButton(BuildContext context, bool isGuest) {
    return _AddToRoutineButton(
      label: context.l10n.routine_add_plan_to_routine,
      onPressed: _handleAddToRoutine,
    );
  }
}

class _AddToRoutineButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _AddToRoutineButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        isDark ? AppColors.surfaceWhite : AppColors.scaffoldBackgroundDark;
    final foregroundColor =
        isDark ? AppColors.textPrimary : AppColors.textPrimaryDark;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: backgroundColor,
              foregroundColor: foregroundColor,
              disabledBackgroundColor: backgroundColor.withValues(alpha: 0.5),
              disabledForegroundColor: foregroundColor.withValues(alpha: 0.5),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            child: Text(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}
