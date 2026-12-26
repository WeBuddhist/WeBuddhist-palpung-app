import 'dart:async';

import 'package:flutter/services.dart';
import 'package:fpdart/fpdart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/share_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/domain/entities/plan.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/plan_analytics.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/error/user_error_text.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/theme/font_config.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/core/widgets/skeletons/skeletons.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_accumulator_practice_launcher.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room.dart';
import 'package:flutter_pecha/features/home/presentation/providers/routine_info_provider.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plan_days_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plans_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_enrollment_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_provider.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_days_model.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_plans_model.dart';
import 'package:flutter_pecha/features/plans/data/utils/plan_utils.dart';
import 'package:flutter_pecha/features/plans/data/utils/series_plan_utils.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_subtasks_dto.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_tasks_dto.dart';
import 'package:flutter_pecha/features/plans/domain/day_lock.dart';
import 'package:flutter_pecha/features/plans/domain/subtask_navigation.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_room_day_text.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/plan_day_share.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/plan_group_collections.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_navigator.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/features/plans/data/models/response/user_plan_day_detail_response.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/shared/utils/helper_functions.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../day_completion_bottom_sheet.dart';
import '../plan_cover_image.dart';
import '../day_carousel.dart';
import '../day_locked_view.dart';
import '../plan_navigation/plan_subtask_completion.dart';
import '../plan_timer_row.dart';
import 'activity_list.dart';
import 'missed_days_badge.dart';

final _logger = AppLogger('PlanDetails');

class PlanDetails extends ConsumerStatefulWidget {
  const PlanDetails({
    super.key,
    required this.plan,
    required this.selectedDay,
    required this.startDate,
    this.seriesId,
    this.eventId,
    this.showLiveStream = true,
    this.liveTextId,
    this.liveSegmentId,
    this.readOnly = false,
    this.joined = false,
    this.session,
    this.initialTab,
  });
  final UserPlansModel plan;
  final int selectedDay;
  final DateTime startDate;
  final String? seriesId;

  /// Set when opened from an event: the page is then the event's room.
  final String? eventId;

  /// Joined online, so the room starts with the video; false for in-person
  /// attendees, who start with the text.
  final bool showLiveStream;

  /// When set, the room's text is this live-tracked one.
  final String? liveTextId;
  final String? liveSegmentId;

  /// A finished event looked back on: the days, tasks and recordings show,
  /// and tasks open to read or watch, but nothing is ticked, completed or
  /// counted.
  final bool readOnly;

  /// Whether the person has joined the event: see [EventRoom.joined].
  final bool joined;

  /// The event's room, when this page can take over from another of it.
  final EventRoomSession? session;

  /// The tab the event's room opens on.
  final EventRoomTab? initialTab;

  @override
  ConsumerState<PlanDetails> createState() => _PlanDetailsState();
}

class _PlanDetailsState extends ConsumerState<PlanDetails>
    with DayUnlockRebuild, EventRoomDayText {
  late int selectedDay;
  final Set<String> _togglingTaskIds = {};
  final Map<int, bool> _dayCompletionTracker = {};
  final Map<String, bool> _optimisticCompletions = {};
  final GlobalKey _shareButtonKey = GlobalKey();

  /// Nothing is ticked, completed or counted: see [PlanDetails.readOnly].
  /// Nor for someone who has left the event, until its preview takes over.
  bool get _onlyLooks =>
      widget.readOnly || widget.eventId != null && !widget.joined;
  bool _isSharing = false;

  /// The language picked for a finished event's recordings; null for the
  /// plan's own.
  String? _recordingLanguage;

  /// Hosts a task opened from the room's day list.
  late final _embedded = widget.session?.tasks ?? PlanEmbeddedController();
  Timer? _dayViewedTimer;

  @override
  void initState() {
    super.initState();
    selectedDay = widget.session?.pickedDay ?? widget.selectedDay;
    _logger.info(
      'PlanDetails opened — id: ${widget.plan.id} | title: "${widget.plan.title}"',
    );
    ref
        .read(planAnalyticsProvider)
        .planViewed(
          planId: widget.plan.id,
          planName: widget.plan.title,
          totalDays: widget.plan.totalDays,
          isEnrolled: !_onlyLooks,
          source: _viewSource,
        );
    _scheduleDayViewed();
  }

  @override
  void dispose() {
    _dayViewedTimer?.cancel();
    if (widget.session == null) _embedded.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PlanDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.eventId == null ||
        widget.readOnly ||
        oldWidget.joined == widget.joined) {
      return;
    }
    changeOpenTask(_embedded, counts: widget.joined);
  }

  /// [roomText] as [_onlyLooks] has it. Kept, as the open reader is given
  /// each new one.
  EventRoomText? _countingText;
  EventRoomText? _looksText;
  EventRoomText? get _shownRoomText {
    final text = roomText;
    if (!_onlyLooks || text == null) return text;
    if (!identical(_countingText, text)) {
      _countingText = text;
      _looksText = text.withoutCompletion();
    }
    return _looksText;
  }

  PlanSource? get _viewSource {
    if (widget.eventId != null) return PlanSource.event;
    if (widget.seriesId != null) return PlanSource.series;
    return null;
  }

  /// The day number today falls on, unclamped: 0 or less before the start.
  int get _todayDayNumber =>
      PlanUtils.daysBetween(widget.startDate, DateTime.now()) + 1;

  /// Whether the selected day's sessions can already have happened: any
  /// past day, or today once the event's start has passed (or is unknown).
  /// All of them have once the event is over, whatever date the plan starts
  /// on: one without dates starts on the day it is opened.
  bool _dayHasBegun(GroupEvent? event) {
    if (widget.readOnly) return true;
    final today = _todayDayNumber;
    if (selectedDay < today) return true;
    if (selectedDay > today) return false;
    final start = event?.startDate;
    return start == null || !DateTime.now().isBefore(start);
  }

  /// The loaded completion status, or null while it is still loading.
  Map<int, bool>? _completionStatus() =>
      ref
          .read(userPlanDaysCompletionStatusProvider(widget.plan.id))
          .valueOrNull
          ?.fold((_) => null, (status) => status);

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
      userPlanDayContentFutureProvider(_selectedDayParams),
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
        .watch(userPlanDayContentFutureProvider(_selectedDayParams))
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
        userPlanDayContentFutureProvider(
          PlanDaysParams(planId: widget.plan.id, dayNumber: day),
        ),
      );
    }
  }

  void _selectDay(int day) {
    // A picked recording keeps playing; changing day only changes the menu.
    setState(() => selectedDay = day);
    widget.session?.pickedDay = day;
    _scheduleDayViewed();
  }

  /// Fires once the carousel settles, so tapping through days counts once.
  void _scheduleDayViewed() {
    _dayViewedTimer?.cancel();
    _dayViewedTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      final day = selectedDay;
      final todayDay = _todayDayNumber;
      final completion = _completionStatus();
      ref
          .read(planAnalyticsProvider)
          .planDayViewed(
            planId: widget.plan.id,
            dayNumber: day,
            isToday: day == todayDay,
            isMissed:
                completion == null
                    ? null
                    : day < todayDay && completion[day] != true,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.plan.language;
    final localizations = context.l10n;

    // Nothing completes on a read-only page, so no day-done sheet either.
    if (!_onlyLooks) _listenForDayCompletion();
    scheduleDayUnlock([
      ...?_loadedDays()?.map((day) => day.lock),
      if (_selectedDayLock() case final lock?) lock,
      ..._serverLocks.values,
    ], refusedPastUnlock: _refusedPastUnlock());

    final eventId = widget.eventId;
    if (eventId != null) return _buildEventRoom(eventId, language);

    return Scaffold(
      appBar: _buildAppBar(context),
      body: _buildPlanBody(language, localizations),
    );
  }

  /// The day the page opened on; the room's text stays with it while the
  /// day list moves to other days.
  PlanDaysParams get _roomDayParams =>
      PlanDaysParams(planId: widget.plan.id, dayNumber: widget.selectedDay);

  Widget _buildEventRoom(String eventId, String language) {
    final dayAsync = ref.watch(userPlanDayContentFutureProvider(_roomDayParams));
    final content = dayAsync.valueOrNull?.fold((_) => null, (day) => day);
    final openContent = content != null && !_isClosed(content.lock)
        ? content
        : null;
    prepareRoomText(
      openContent == null
          ? null
          : EventRoomDayTasks.ofUser(
              openContent.tasks,
              audioUrl: openContent.audioUrl,
              withCompletion: !_onlyLooks,
            ),
      settled: dayAsync.hasValue || dayAsync.hasError,
      planId: widget.plan.id,
      dayNumber: widget.selectedDay,
      planLanguage: language,
      eventId: eventId,
      liveTextId: widget.liveTextId,
      liveSegmentId: widget.liveSegmentId,
    );
    final pickedDay = ref
        .watch(userPlanDayContentFutureProvider(_selectedDayParams))
        .valueOrNull
        ?.fold((_) => null, (day) => day);
    takeOverOpenTask(
      _embedded,
      pickedDay == null
          ? null
          : EventRoomDayTasks.ofUser(
              pickedDay.tasks,
              audioUrl: pickedDay.audioUrl,
              withCompletion: !_onlyLooks,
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
      recordingLanguages: _recordingLanguages(),
      dayHasBegun: _dayHasBegun,
      text: _shownRoomText,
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
            _buildStartReadingButton(context, context.l10n),
          ],
        ),
      ),
    );
  }

  bool _isClosed(DayLock? lock) => lock != null && lock.isClosedByAuthor();

  /// The selected day's recordings (issue #869 copies the event's YouTube
  /// links onto the day), minus [liveVideoIds], the streams that are live
  /// right now. Null while the day is still loading. A locked day offers
  /// none, so its sessions can't be watched (or auto-played) while its tasks
  /// are closed.
  List<EventReplay>? _dayReplays(Iterable<String> liveVideoIds) {
    if (_selectedDayLock() != null) return const [];
    final byLanguage = _dayVideos();
    final language = _shownRecordingLanguage(byLanguage);
    if (language == null) return null;
    return EventReplays.of(
      byLanguage[language] ?? const [],
      dayNumber: selectedDay,
      excludeVideoIds: liveVideoIds,
    );
  }

  String get _planLanguage => widget.plan.language.trim().toLowerCase();

  /// The selected day's videos in the plan's language and, once the event is
  /// over, in the series' other languages: each language has a plan, and so
  /// recordings, of its own. Null for a language still loading.
  Map<String, List<PlanVideoModel>?> _dayVideos() {
    final own = ref.watch(userPlanDayContentFutureProvider(_selectedDayParams));
    final seriesId = widget.seriesId;
    final plans =
        widget.readOnly && seriesId != null
            ? ref.watch(seriesPlansByLanguageProvider(seriesId))
            : null;
    List<PlanVideoModel>? otherVideos(String planId) {
      final day = ref.watch(
        planDayContentFutureProvider(
          PlanDaysParams(planId: planId, dayNumber: selectedDay),
        ),
      );
      if (day.hasError) return const [];
      return day.valueOrNull?.fold(
        (_) => const [],
        (day) => _isClosed(day.lock) ? const [] : day.videos,
      );
    }

    return {
      _planLanguage: own.valueOrNull?.fold(
        (_) => const [],
        (day) => day.videos,
      ),
      if (plans != null && plans.isLoading && !plans.hasValue) '': null,
      for (final MapEntry(key: language, value: plan)
          in (plans?.valueOrNull ?? const <String, Plan>{}).entries)
        if (language != _planLanguage) language: otherVideos(plan.id),
    };
  }

  /// The languages in [videos] with something to play, in menu order.
  List<String> _recordedLanguages(Map<String, List<PlanVideoModel>?> videos) {
    final recorded = [
      for (final MapEntry(key: language, value: list) in videos.entries)
        if (list != null &&
            list.any((video) => EventReplays.videoIdOf(video) != null))
          language,
    ];
    return [
      ...GroupEventLiveUtils.languages.where(recorded.contains),
      ...recorded.where((code) => !GroupEventLiveUtils.languages.contains(code)),
    ];
  }

  /// The language the day's recordings show in: the one picked, or another
  /// when the day was not recorded in it. Null while that is not known yet.
  String? _shownRecordingLanguage(Map<String, List<PlanVideoModel>?> videos) {
    final wanted = _recordingLanguage ?? _planLanguage;
    final recorded = _recordedLanguages(videos);
    if (recorded.contains(wanted)) return wanted;
    if (videos.values.contains(null)) return null;
    return GroupEventLiveUtils.pickLanguage(recorded, wanted);
  }

  /// What the room offers to pick the recordings' language from.
  EventRoomLanguages? _recordingLanguages() {
    if (!widget.readOnly || _selectedDayLock() != null) return null;
    final videos = _dayVideos();
    final selected = _shownRecordingLanguage(videos);
    if (selected == null) return null;
    return EventRoomLanguages(
      selected: selected,
      available: _recordedLanguages(videos),
      onChanged:
          (language) => setState(() => _recordingLanguage = language),
    );
  }

  Widget _buildPlanBody(
    String language,
    AppLocalizations localizations,
  ) {
    return Column(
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
        _buildStartReadingButton(context, localizations),
      ],
    );
  }

  void _listenForDayCompletion() {
    ref.listen(
      userPlanDayContentFutureProvider(
        PlanDaysParams(planId: widget.plan.id, dayNumber: selectedDay),
      ),
      (previous, next) {
        // Handle Either type
        final dayContentEither = next.valueOrNull;
        if (dayContentEither == null) return;

        dayContentEither.fold(
          (failure) {
            _logger.error('Error loading day content: ${failure.message}');
          },
          (dayContent) {
            final day = dayContent.dayNumber;
            if (_dayCompletionTracker.containsKey(day)) {
              final wasCompleted = _dayCompletionTracker[day]!;
              if (!wasCompleted && dayContent.isCompleted) {
                _onDayCompleted(dayContent);
              }
            }
            _dayCompletionTracker[day] = dayContent.isCompleted;
          },
        );
      },
    );
  }

  void _onReaderClosed() {
    if (!mounted) return;
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      ref.invalidate(
        userPlanDayContentFutureProvider(
          PlanDaysParams(planId: widget.plan.id, dayNumber: selectedDay),
        ),
      );
      ref.invalidate(userPlanDaysCompletionStatusProvider(widget.plan.id));
    });
  }

  Future<void> _onDayCompleted(UserPlanDayDetailResponse dayContent) async {
    try {
      final completionStatusEither = await ref.read(
        userPlanDaysCompletionStatusProvider(widget.plan.id).future,
      );
      if (!mounted) return;

      completionStatusEither.fold(
        (failure) {
          _logger.error('Error fetching completion status: ${failure.message}');
        },
        (completionStatus) {
          final completedDays = completionStatus.values.where((v) => v).length;

          final analytics = ref.read(planAnalyticsProvider);
          analytics.planDayCompleted(
            planId: widget.plan.id,
            planName: widget.plan.title,
            dayNumber: dayContent.dayNumber,
            totalDays: widget.plan.totalDays,
            completedDays: completedDays,
            isOnTime: dayContent.dayNumber == _todayDayNumber,
          );
          if (completedDays >= widget.plan.totalDays) {
            analytics.planCompleted(
              planId: widget.plan.id,
              totalDays: widget.plan.totalDays,
              daysElapsed: PlanUtils.daysBetween(
                widget.startDate,
                DateTime.now(),
              ),
            );
          }

          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder:
                (_) => DayCompletionBottomSheet(
                  dayNumber: dayContent.dayNumber,
                  totalDays: widget.plan.totalDays,
                  completedDays: completedDays,
                  fallbackImageUrl: widget.plan.imageUrl,
                  thumbnailUrl: dayContent.thumbnailUrl,
                  shareableImageUrl: dayContent.shareableImageUrl,
                  planTitle: widget.plan.title,
                  planId: widget.plan.id,
                  planLanguage: widget.plan.language,
                ),
          );
        },
      );
    } catch (e) {
      _logger.error('Error showing day completion', e);
    }
  }

  AppBar _buildAppBar(BuildContext context) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(AppAssets.arrowLeft),
        onPressed: () {
          if (context.canPop()) {
            context.pop();
          } else {
            // Opened via deep link with no route beneath — go home.
            context.go(AppRoutes.home);
          }
        },
      ),
      title: Text(widget.plan.title, style: TextStyle(fontSize: 20)),
      elevation: 0,
    );
  }

  Widget _buildDayCarouselSection(String language) {
    final planDays = ref.watch(planDaysByPlanIdFutureProvider(widget.plan.id));

    return planDays.when(
      data: (daysEither) {
        return daysEither.fold(
          (failure) {
            _logger.error('Error loading plan days: ${failure.message}');
            return _buildEmptyDayCarouselState(context);
          },
          (days) {
            if (days.isEmpty) {
              return _buildEmptyDayCarouselState(context);
            }
            return _buildDayCarouselWithStatus(language, days);
          },
        );
      },
      loading: () => DayCarouselSkeleton(),
      error: (error, stackTrace) => const SizedBox.shrink(),
    );
  }

  Widget _buildDayCarouselWithStatus(
    String language,
    List<PlanDaysModel> days,
  ) {
    final dayCompletionStatus = ref.watch(
      userPlanDaysCompletionStatusProvider(widget.plan.id),
    );

    return dayCompletionStatus.when(
      data: (completionStatusEither) {
        return completionStatusEither.fold(
          (failure) {
            _logger.error(
              'Error loading completion status: ${failure.message}',
            );
            return _buildDayCarousel(language, days, null);
          },
          (completionStatus) {
            return _buildDayCarousel(language, days, completionStatus);
          },
        );
      },
      loading: () => _buildDayCarousel(language, days, null),
      error: (error, stackTrace) => _buildDayCarousel(language, days, null),
    );
  }

  Widget _buildDayCarousel(
    String language,
    List<PlanDaysModel> days,
    Map<int, bool>? completionStatus,
  ) {
    return DayCarousel(
      language: language,
      days: days,
      selectedDay: selectedDay,
      startDate: widget.startDate,
      dayCompletionStatus: completionStatus,
      lockFutureDays: true,
      serverLocks: Map.unmodifiable(_serverLocks),
      previewUnlockDayCount: _firstPlanPreviewUnlockDayCount(ref),
      onDaySelected: _selectDay,
    );
  }

  int _firstPlanPreviewUnlockDayCount(WidgetRef ref) {
    final fromList = _previewUnlockDayCountFromSeriesList(ref);
    if (fromList > 0) return fromList;

    if (widget.seriesId != null) {
      final fromExplicit = _previewUnlockFromSeriesById(ref, widget.seriesId!);
      if (fromExplicit > 0) return fromExplicit;
    }

    return _previewUnlockFromEnrolledSeries(ref);
  }

  int _previewUnlockFromSeriesById(WidgetRef ref, String seriesId) {
    final seriesAsync = ref.watch(seriesByIdProvider(seriesId));
    return seriesAsync.when(
      data:
          (either) => either.fold(
            (_) => 0,
            (series) => SeriesPlanUtils.previewUnlockDayCountForPlan(
              widget.plan.id,
              series: series,
            ),
          ),
      loading: () => 0,
      error: (_, __) => 0,
    );
  }

  int _previewUnlockFromEnrolledSeries(WidgetRef ref) {
    final enrollments =
        ref.watch(userSeriesEnrollmentsProvider).valueOrNull ?? {};
    for (final seriesId in enrollments) {
      final count = _previewUnlockFromSeriesById(ref, seriesId);
      if (count > 0) return count;
    }
    return 0;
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
    final userPlanDayContent = ref.watch(
      userPlanDayContentFutureProvider(
        PlanDaysParams(planId: widget.plan.id, dayNumber: selectedDay),
      ),
    );
    final completionStatus = ref.watch(
      userPlanDaysCompletionStatusProvider(widget.plan.id),
    );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDayTitle(
            context,
            language,
            selectedDay,
            completionStatus.valueOrNull,
          ),
          if (_selectedDayLock() case final lock?)
            DayLockedView(lock: lock)
          else
            userPlanDayContent.when(
              data: (dayContentEither) {
                return dayContentEither.fold(
                  (failure) => _buildDayContentError(),
                  (dayContent) {
                    final tasks = _applyOptimisticState(dayContent.tasks);
                    if (openRoomText != null && tasks.isEmpty) {
                      return const EventRoomEmptyDay();
                    }
                    return ActivityList(
                      language: language,
                      tasks: tasks,
                      // An event's recordings live in the Replays menu
                      // above, not in the shorts carousel.
                      videos:
                          openRoomText != null ? const [] : dayContent.videos,
                      today: selectedDay,
                      totalDays: tasks.length,
                      planId: widget.plan.id,
                      dayNumber: selectedDay,
                      dayAudioUrl: dayContent.audioUrl,
                      eventId: widget.eventId,
                      // Only in-person readers follow the live recitation: the
                      // stream already carries the text as hardcoded overlays.
                      isOnlineAttendee: widget.showLiveStream,
                      onActivityToggled:
                          (taskId) =>
                              _handleTaskToggle(taskId, dayContent.tasks),
                      onGroupAccumulationPracticed:
                          (taskId) => _completeTask(taskId, dayContent.tasks),
                      onReaderClosed: _onReaderClosed,
                      readOnly: _onlyLooks,
                      onPracticeLocked: _showPracticeLocked,
                      onOpenTask:
                          openRoomText == null
                              ? null
                              : (taskId) {
                                if (selectedDay != widget.selectedDay ||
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
              error: (error, stackTrace) => _buildDayContentError(),
            ),
        ],
      ),
    );
  }

  Widget _buildDayContentError() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.plan_no_tasks_error,
          style: TextStyle(color: Colors.red[600]),
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: () {
            ref.invalidate(userPlanDayContentFutureProvider);
          },
          child: Text(context.l10n.retry),
        ),
      ],
    );
  }

  Widget _buildEmptyDayCarouselState(BuildContext context) {
    final localizations = context.l10n;
    return Container(
      height: 80,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Center(child: Text(localizations.no_days_available)),
    );
  }

  Widget _buildDayTitle(
    BuildContext context,
    String language,
    int day,
    Either<Failure, Map<int, bool>>? completionStatusEither,
  ) {
    // Extract Map from Either, or null if not available
    final completionStatus = completionStatusEither?.fold(
      (failure) => null,
      (status) => status,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          context.l10n.plan_day_of(day, widget.plan.totalDays),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            fontFamily: "Inter",
          ),
        ),
        // An event page shows no backlog: the count runs from Day 1, so
        // late joiners would only see days they never signed up for.
        if (completionStatus != null && widget.eventId == null)
          MissedDaysBadge(
            planStartDate: widget.startDate,
            totalDays: widget.plan.totalDays,
            completionStatus: completionStatus,
            lockedDays: {
              for (final planDay in _loadedDays() ?? const <PlanDaysModel>[])
                if (planDay.lock.isClosedByAuthor()) planDay.dayNumber,
              for (final MapEntry(key: lockedDay, value: lock)
                  in _serverLocks.entries)
                if (lock.isClosedByAuthor()) lockedDay,
            },
            onTap: (firstMissedDay) {
              HapticFeedback.lightImpact();
              _selectDay(firstMissedDay);
            },
          ),
      ],
    );
  }

  // Marks a task complete after a group accumulation session, never unticks.
  Future<void> _completeTask(String taskId, List<UserTasksDto> tasks) async {
    final task = tasks.where((t) => t.id == taskId).firstOrNull;
    if (task == null) return;
    final isCompleted = _optimisticCompletions[taskId] ?? task.isCompleted;
    if (isCompleted) return;
    await _handleTaskToggle(taskId, tasks);
  }

  Future<void> _handleTaskToggle(
    String taskId,
    List<UserTasksDto> tasks,
  ) async {
    if (_togglingTaskIds.contains(taskId)) return;

    if (tasks.isEmpty) {
      _showErrorSnackbar(context.l10n.noTasks);
      return;
    }

    final taskIndex = tasks.indexWhere((t) => t.id == taskId);
    if (taskIndex == -1) {
      _showErrorSnackbar(context.l10n.taskNotFound);
      return;
    }

    final task = tasks[taskIndex];
    final newValue = !task.isCompleted;
    final dayNumber = selectedDay;

    setState(() {
      _togglingTaskIds.add(taskId);
      _optimisticCompletions[taskId] = newValue;
    });

    try {
      final resultEither =
          newValue
              ? await ref.read(completeTaskFutureProvider(taskId).future)
              : await ref.read(deleteTaskFutureProvider(taskId).future);

      resultEither.fold(
        (failure) {
          _logger.error('Error toggling task: ${failure.message}');
          if (mounted) {
            setState(() => _optimisticCompletions.remove(taskId));
            _showErrorSnackbar(context.l10n.updateTaskError);
          }
        },
        (success) {
          if (success && mounted) {
            ref
                .read(planAnalyticsProvider)
                .planTaskToggled(
                  planId: widget.plan.id,
                  dayNumber: dayNumber,
                  taskId: taskId,
                  taskType: PlanAnalytics.taskTypeOf(task),
                  completed: newValue,
                );
            ref.invalidate(
              userPlanDayContentFutureProvider(
                PlanDaysParams(planId: widget.plan.id, dayNumber: selectedDay),
              ),
            );
            ref.invalidate(
              userPlanDaysCompletionStatusProvider(widget.plan.id),
            );
          } else if (!success && mounted) {
            setState(() => _optimisticCompletions.remove(taskId));
            _showErrorSnackbar(context.l10n.updateTaskError);
          }
        },
      );
    } catch (e) {
      _logger.error('Error toggling task', e);
      if (mounted) {
        setState(() => _optimisticCompletions.remove(taskId));
        _showErrorSnackbar(
          actionErrorTextOr(context.l10n, e, context.l10n.updateTaskError),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _togglingTaskIds.remove(taskId));
      }
    }
  }

  List<UserTasksDto> _applyOptimisticState(List<UserTasksDto> tasks) {
    if (_optimisticCompletions.isEmpty) return tasks;
    final keysToRemove = <String>[];
    final result =
        tasks.map((task) {
          if (_optimisticCompletions.containsKey(task.id)) {
            if (task.isCompleted == _optimisticCompletions[task.id]) {
              keysToRemove.add(task.id);
              return task;
            }
            return task.copyWith(isCompleted: _optimisticCompletions[task.id]!);
          }
          return task;
        }).toList();
    if (keysToRemove.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            for (final key in keysToRemove) {
              _optimisticCompletions.remove(key);
            }
          });
        }
      });
    }
    return result;
  }

  // TODO: Wire up this dialog to a menu button in the AppBar
  // ignore: unused_element
  void _showUnenrollDialog(BuildContext context) {
    final localizations = context.l10n;
    final locale = ref.watch(localeProvider);
    final language = locale.languageCode;
    final isTibetan = AppFontConfig.isTibetanLanguage(language);
    final fontSize = getLocalizedFontSize(AppTextSize.label);
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text(localizations.plan_unenroll),
          content: Text(
            isTibetan
                ? '${widget.plan.title} ${localizations.unenroll_confirmation}\n\n ${localizations.unenroll_message}'
                : '${localizations.unenroll_confirmation} "${widget.plan.title}"?\n\n ${localizations.unenroll_message}',
            style: TextStyle(fontSize: fontSize),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                localizations.cancel,
                style: TextStyle(fontSize: fontSize),
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _handleUnenroll();
              },
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(
                localizations.plan_unenroll,
                style: TextStyle(fontSize: fontSize),
              ),
            ),
          ],
        );
      },
    );
  }

  // ignore: unused_element
  Future<void> _handleUnenroll() async {
    try {
      final resultEither = await ref.read(
        userPlanUnsubscribeFutureProvider(widget.plan.id).future,
      );
      if (!mounted) return;

      resultEither.fold(
        (failure) {
          _logger.error('Error unenrolling: ${failure.message}');
          if (mounted) {
            _showErrorSnackbar(context.l10n.unenrollError);
          }
        },
        (success) {
          if (success) {
            ref
                .read(planAnalyticsProvider)
                .planUnenrolled(
                  planId: widget.plan.id,
                  planName: widget.plan.title,
                  daysCompleted:
                      _completionStatus()?.values.where((v) => v).length,
                  daysSinceEnrolled: PlanUtils.daysBetween(
                    widget.plan.startedAt,
                    DateTime.now(),
                  ),
                );
            // Invalidate plans to refresh the list and home stats
            ref.invalidate(myPlansPaginatedProvider);
            ref.invalidate(findPlansPaginatedProvider);
            ref.invalidate(userPlansFutureProvider);
            ref.invalidate(routineInfoFutureProvider);

            if (mounted) {
              // Pop back to plans list
              Navigator.of(context).pop();

              // Show success message
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    context.l10n.unenrollSuccess(widget.plan.title),
                  ),
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  behavior: SnackBarBehavior.floating,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
          } else {
            if (mounted) {
              _showErrorSnackbar(context.l10n.unenrollError);
            }
          }
        },
      );
    } catch (e) {
      _logger.error('Error unenrolling from plan', e);
      if (mounted) {
        _showErrorSnackbar(context.l10n.unenrollGenericError);
      }
    }
  }

  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  /// A read-only page counts nothing; practising waits for joining.
  void _showPracticeLocked() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.connect_event_join_to_practice)),
    );
  }

  Future<void> _startReading(
    BuildContext context,
    List<UserTasksDto> tasks, {
    String? audioUrl,
  }) async {
    final accumulationTask = _nextGroupAccumulationTask(tasks);
    final accumulatorId =
        accumulationTask == null
            ? null
            : PlanSubtaskNavigation.groupAccumulationIdForUserTask(
              accumulationTask,
            );
    if (accumulationTask != null && accumulatorId != null) {
      if (_onlyLooks) {
        _showPracticeLocked();
        return;
      }
      openGroupAccumulatorPractice(
        context,
        ref,
        accumulatorId: accumulatorId,
        eventId: widget.eventId,
        taskIsLive: accumulationTask.settings?.isLive ?? false,
      ).then((practiced) {
        if (practiced) _completeTask(accumulationTask.id, tasks);
        _onReaderClosed();
      });
      return;
    }

    // Only timers are left in the next open task: run one.
    final next = _nextOpenTask(tasks);
    final timer =
        next == null
            ? null
            : PlanSubtaskNavigation.timerToStartForUserTask(next);
    if (next != null && timer != null) {
      await _runTimer(context, next, timer);
      return;
    }

    final collections = await loadPlanGroupCollectionsToOpen(
      ref,
      PlanSubtaskNavigation.groupCollectionIdsForUserTasks(tasks),
    );
    if (collections == null || !context.mounted) return;

    final planTextItems = PlanSubtaskNavigation.fromUserTasks(
      tasks,
      withCompletion: !_onlyLooks,
      collections: collections,
    );
    if (planTextItems.isEmpty) return;

    // Find first uncompleted item of any content type; fall back to first.
    final targetIndex = planTextItems.indexWhere((item) => !item.isCompleted);
    final index = targetIndex >= 0 ? targetIndex : 0;
    final target = planTextItems[index];

    final navigationContext = NavigationContext(
      source: NavigationSource.plan,
      planId: widget.plan.id,
      dayNumber: selectedDay,
      targetSegmentId: target.firstSegmentId,
      planTextItems: planTextItems,
      currentTextIndex: index,
      dayAudioUrl: audioUrl,
      eventId: widget.eventId,
    );

    PlanNavigator.push(
      context,
      target,
      navigationContext,
    ).then((_) => _onReaderClosed());
  }

  /// Runs [timer]; its subtask is completed when the bell rings.
  Future<void> _runTimer(
    BuildContext context,
    UserTasksDto task,
    UserSubtasksDto timer,
  ) async {
    await runPlanTimer(
      context,
      task: task,
      timer: timer,
      completion:
          _onlyLooks ? null : ref.read(planSubtaskCompletionProvider),
      planId: widget.plan.id,
      dayNumber: selectedDay,
    );
    _onReaderClosed();
  }

  // The first open navigable task, else the first navigable one.
  UserTasksDto? _nextOpenTask(List<UserTasksDto> tasks) {
    final sorted = List<UserTasksDto>.from(tasks)
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    final navigable = sorted.where(PlanSubtaskNavigation.isUserTaskNavigable);
    if (navigable.isEmpty) return null;
    return navigable.firstWhere(
      (t) => !t.isCompleted,
      orElse: () => navigable.first,
    );
  }

  // The next open task when it is a group accumulation, else null.
  UserTasksDto? _nextGroupAccumulationTask(List<UserTasksDto> tasks) {
    final next = _nextOpenTask(tasks);
    if (next == null ||
        PlanSubtaskNavigation.groupAccumulationIdForUserTask(next) == null) {
      return null;
    }
    return next;
  }

  Widget _buildStartReadingButton(
    BuildContext context,
    AppLocalizations localizations,
  ) {
    if (_onlyLooks) return const SizedBox.shrink();
    if (_selectedDayLock() != null) return const SizedBox.shrink();
    final dayContent = ref.watch(
      userPlanDayContentFutureProvider(
        PlanDaysParams(planId: widget.plan.id, dayNumber: selectedDay),
      ),
    );

    // Extract tasks and audioUrl from Either type
    final dayData = dayContent.valueOrNull?.fold((failure) => null, (d) => d);
    final tasks = dayData?.tasks ?? <UserTasksDto>[];
    final audioUrl = dayData?.audioUrl;

    final hasReadableContent =
        tasks.isNotEmpty &&
        tasks.any(PlanSubtaskNavigation.isUserTaskNavigable);

    final shareableImageUrl = dayData?.shareableImageUrl?.trim();
    final showShareButton =
        dayData != null &&
        dayData.isCompleted &&
        shareableImageUrl != null &&
        shareableImageUrl.isNotEmpty;

    // From an event the user is already practicing; only Share remains.
    if (!showShareButton && widget.eventId != null) {
      return const SizedBox.shrink();
    }

    final buttonStyle = FilledButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.onSurface,
      foregroundColor: Theme.of(context).colorScheme.surface,
      disabledBackgroundColor: Theme.of(
        context,
      ).colorScheme.onSurface.withValues(alpha: 0.5),
      disabledForegroundColor: Theme.of(
        context,
      ).colorScheme.surface.withValues(alpha: 0.85),
      padding: const EdgeInsets.symmetric(vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SizedBox(
          width: double.infinity,
          child:
              showShareButton
                  ? FilledButton.icon(
                    key: _shareButtonKey,
                    onPressed:
                        _isSharing
                            ? null
                            : () =>
                                _shareDay(shareableImageUrl, dayData.dayNumber),
                    style: buttonStyle,
                    icon:
                        _isSharing
                            ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(
                                  context,
                                ).colorScheme.surface.withValues(alpha: 0.85),
                              ),
                            )
                            : const Icon(AppAssets.share, size: 22),
                    label: Text(
                      localizations.share,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.3,
                      ),
                    ),
                  )
                  : FilledButton(
                    onPressed:
                        hasReadableContent
                            ? () => _startReading(
                              context,
                              tasks,
                              audioUrl: audioUrl,
                            )
                            : null,
                    style: buttonStyle,
                    child: Text(
                      localizations.start_reading,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
        ),
      ),
    );
  }

  Future<void> _shareDay(String shareableImageUrl, int dayNumber) async {
    if (_isSharing) return;

    setState(() => _isSharing = true);

    try {
      final shared = await sharePlanDayImage(
        context: context,
        shareableImageUrl: shareableImageUrl,
        dayNumber: dayNumber,
        planId: widget.plan.id,
        planLanguage: widget.plan.language,
        shareButtonKey: _shareButtonKey,
      );
      if (shared && mounted) {
        ref
            .read(shareAnalyticsProvider)
            .contentShared(
              surface: ShareSurface.planDay,
              targetId: widget.plan.id,
              format: 'image',
            );
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }
}
