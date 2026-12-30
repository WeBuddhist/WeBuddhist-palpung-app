import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/analytics/app_open_analytics.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_notifier.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/deep_linking/space_entry_link.dart';
import 'package:flutter_pecha/core/di/core_providers.dart'
    show authServiceProvider;
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/auth/auth_service.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_events_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/group_chat/presentation/widgets/prayer_requests_sheet.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/screens/group_event_collection_live_screen.dart';
import 'package:flutter_pecha/features/group_profile/presentation/screens/group_event_screen.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_watch_store.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_join_bar.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_player.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_not_started_card.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_prayer_requests_tab.dart';
import 'package:flutter_pecha/features/home/domain/entities/series.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_enrollment_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_provider.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_days_model.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_subtasks_model.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_tasks_model.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/data/models/response/user_plan_day_detail_response.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_subtasks_dto.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_tasks_dto.dart';
import 'package:flutter_pecha/features/plans/domain/entities/plan.dart';
import 'package:flutter_pecha/features/plans/domain/repositories/plan_days_repository.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/my_plans_paginated_provider.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plan_days_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plans_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_navigation_bottom_bar.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_subtask_completion.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_preview/plan_preview_details.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_track/plan_details.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_fonts_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_pecha/features/reader/presentation/screens/reader_screen.dart';
import 'package:flutter_pecha/features/recitation/presentation/providers/recitation_live_notifier.dart';
import 'package:flutter_pecha/features/texts/data/models/section.dart';
import 'package:flutter_pecha/features/texts/data/models/segment.dart';
import 'package:flutter_pecha/features/texts/data/models/text/reader_response.dart';
import 'package:flutter_pecha/features/texts/data/models/text/toc.dart';
import 'package:flutter_pecha/features/texts/data/models/text_detail.dart';
import 'package:flutter_pecha/features/texts/presentation/providers/texts_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/analytics/recording_analytics_service.dart';
import '../../../reader/fakes/fake_local_storage.dart';
import '../../../reader/fakes/fake_reader_settings_datasource.dart';
import '../widgets/fake_in_app_webview_platform.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A text of sixty verses, all on one page.
ReaderResponse _textOf(String textId) => ReaderResponse(
  textDetail: TextDetail(
    id: textId,
    title: 'Text $textId',
    language: 'en',
    type: 'text',
    groupId: '',
    isPublished: true,
    createdDate: '',
    updatedDate: '',
    publishedDate: '',
    publishedBy: '',
  ),
  content: Toc(
    id: textId,
    textId: textId,
    sections: [
      Section(
        id: textId,
        sectionNumber: 1,
        segments: [
          for (var n = 1; n <= 60; n++)
            Segment(
              segmentId: '$textId-$n',
              segmentNumber: n,
              content: '$textId verse $n. ${'Om tare tuttare. ' * 4}',
            ),
        ],
        sections: const [],
      ),
    ],
  ),
  size: 60,
  paginationDirection: 'next',
  currentSegmentPosition: 1,
  lastSegmentPosition: 60,
  totalSegments: 60,
);

class _Completions extends PlanSubtaskCompletionService {
  _Completions(super.ref, this._completed);

  final List<String> _completed;

  @override
  Future<void> completeCurrent(NavigationContext? navContext) async =>
      _completed.addAll(navContext?.currentItem?.subtaskIds ?? const []);
}

class _NoToken extends Fake implements AuthService {
  @override
  Future<String?> getValidAccessToken() async => null;
}

class _WatchStore implements AppOpenStore {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> remove(String key) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Enrollment extends StateNotifier<SeriesEnrollmentState>
    implements SeriesEnrollmentNotifier {
  _Enrollment(this._seriesId, this._backend)
    : super(const SeriesEnrollmentIdle());

  final String _seriesId;
  final _Backend _backend;

  @override
  Future<bool> enroll({String? groupId}) async {
    _backend.enrolled.add(_seriesId);
    await _backend.enrolGate;
    final fails = _backend.enrolFails;
    if (mounted) {
      state =
          fails
              ? const SeriesEnrollmentFailure(NetworkFailure('offline'))
              : const SeriesEnrollmentSuccess();
    }
    return !fails;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What the API answers, and everything the app asks it to write.
class _Backend implements GroupProfileRepositoryInterface {
  _Backend(GroupEvent event) : event = Right(event);

  Either<Failure, GroupEvent> event;

  /// The event's joins, by how the person attends.
  final joins = <GroupEventParticipationType?>[];
  final enrolled = <String>[];

  /// The plan's subtasks marked as read.
  final completed = <String>[];
  Failure? joinFails;
  bool enrolFails = false;

  /// The days of a plan that is not the person's own do not load.
  bool previewFails = false;
  Future<void>? joinGate;
  Future<void>? enrolGate;

  /// What a chant collection loads as.
  Either<Failure, GroupRecitationCollection> Function(String id) collection =
      (_) => const Right(_collection);
  Either<Failure, Series> series = Right(_series);
  Either<Failure, Plan?> plan = Right(_series.plans.first);

  /// Whether the person is in the event, as the API says from now on.
  void setJoined(bool joined) =>
      event = event.map((event) => _with(event, joined: joined));

  @override
  Future<Either<Failure, void>> joinGroupEvent(
    String eventId, {
    GroupEventParticipationType? participationType,
  }) async {
    joins.add(participationType);
    await joinGate;
    if (joinFails case final failure?) return Left(failure);
    setJoined(true);
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> leaveGroupEvent(String eventId) async {
    setJoined(false);
    return const Right(null);
  }

  @override
  Future<Either<Failure, Set<String>>> getTodayRecitationCollectionCompletions({
    required String collectionId,
  }) async => const Right({});

  @override
  GroupEventParticipantsPage? readStoredGroupEventParticipants(
    String eventId,
  ) => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoParticipants extends StateNotifier<GroupEventParticipantsState>
    implements GroupEventParticipantsNotifier {
  _NoParticipants() : super(const GroupEventParticipantsState(hasMore: false));

  @override
  Future<void> refresh() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Counts how often a list of events on screen is read again.
class _RecordingEventList extends StateNotifier<ConnectEventsState>
    implements ConnectEventsNotifier {
  _RecordingEventList() : super(const ConnectEventsState(hasLoaded: true));

  int refreshes = 0;

  @override
  Future<void> refreshLatest() async => refreshes++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Recordings on [recorded] days of the plan, and on [inChinese] days of
/// the series' Chinese one.
class _Days implements PlanDaysRepositoryInterface {
  _Days(this.recorded, this.inChinese, this.gate);

  final Set<int> recorded;
  final Set<int> inChinese;

  /// Holds every day back until it completes.
  final Future<void>? gate;

  @override
  Future<Either<Failure, PlanDaysModel>> refreshDayContent(
    String planId,
    int dayNumber,
  ) async {
    await gate;
    return Right(_dayOf(planId, dayNumber));
  }

  PlanDaysModel _dayOf(String planId, int dayNumber) => PlanDaysModel(
    id: 'day-$dayNumber',
    dayNumber: dayNumber,
    tasks: [
      PlanTasksModel(
        id: 'task-1',
        title: 'Tara of the day',
        subtasks: const [
          PlanSubtasksModel(
            id: 'sub-1',
            contentType: 'SOURCE_REFERENCE',
            content: '',
            sourceTextId: 'tara',
          ),
        ],
      ),
      PlanTasksModel(
        id: 'task-3',
        title: 'Praise of the day',
        subtasks: const [
          PlanSubtasksModel(
            id: 'sub-3',
            contentType: 'SOURCE_REFERENCE',
            content: '',
            sourceTextId: 'praise',
          ),
        ],
      ),
      PlanTasksModel(
        id: 'task-2',
        title: 'Tara Sadhana',
        subtasks: const [
          PlanSubtasksModel(
            id: 'sub-2',
            contentType: 'GROUP_ACCUMULATION',
            content: '',
            referenceId: 'accumulator-1',
          ),
        ],
      ),
    ],
    videos: [
      if ((planId == 'plan-zh' ? inChinese : recorded).contains(dayNumber))
        PlanVideoModel(
          id: 'v1',
          url: 'https://youtu.be/aaaaaaaaaaa',
          videoId: 'aaaaaaaaaaa',
          displayOrder: 1,
        ),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Not enrolled in anything, so the catalog plan is what opens.
class _NoMyPlans extends StateNotifier<MyPlansState>
    implements MyPlansNotifier {
  _NoMyPlans() : super(const MyPlansState(hasMore: false));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _eventId = 'event-1';
const _seriesId = 'series-1';

final _series = Series(
  id: _seriesId,
  title: 'Green Tara',
  description: '',
  plans: [
    Plan(
      id: 'plan-1',
      title: 'Green Tara',
      description: 'Test plan',
      authorId: 'author-1',
      totalDays: 21,
      difficulty: DifficultyLevel.beginner,
      startDate: DateTime.now(),
    ),
  ],
);

const _collection = GroupRecitationCollection(
  id: 'collection-1',
  groupId: 'group-1',
  name: 'Tara chants',
  items: [
    GroupRecitationCollectionItem(
      id: 'chant-1',
      textId: 'text-1',
      title: 'Praises',
      language: 'en',
      type: 'chant',
      displayOrder: 1,
    ),
  ],
);

final _day = UserPlanDayDetailResponse(
  id: 'day-1',
  dayNumber: 1,
  tasks: [
    UserTasksDto(
      id: 'task-1',
      title: 'Tara of the day',
      estimatedTime: null,
      displayOrder: 1,
      isCompleted: false,
      subTasks: [
        UserSubtasksDto(
          id: 'sub-1',
          isCompleted: false,
          contentType: 'SOURCE_REFERENCE',
          content: '',
          sourceTextId: 'tara',
        ),
      ],
    ),
    UserTasksDto(
      id: 'task-3',
      title: 'Praise of the day',
      estimatedTime: null,
      displayOrder: 2,
      isCompleted: false,
      subTasks: [
        UserSubtasksDto(
          id: 'sub-3',
          isCompleted: false,
          contentType: 'SOURCE_REFERENCE',
          content: '',
          sourceTextId: 'praise',
        ),
      ],
    ),
  ],
  isCompleted: false,
);

const _signedIn = AuthState(isLoggedIn: true);
const _guest = AuthState(isLoggedIn: true, isGuest: true);
const _signedOut = AuthState(isLoggedIn: false);

final _now = DateTime.now();

/// Before, during and after.
final _times = {
  'before': (
    _now.add(const Duration(days: 1)),
    _now.add(const Duration(days: 2)),
  ),
  'during': (
    _now.subtract(const Duration(hours: 1)),
    _now.add(const Duration(hours: 1)),
  ),
  'after': (
    _now.subtract(const Duration(days: 3)),
    _now.subtract(const Duration(days: 2)),
  ),
};

/// An event with what [has] says: a series, plan, collection, stream or
/// nothing.
GroupEvent _event(
  String has, {
  String format = 'hybrid',
  String time = 'during',
  bool joined = false,
  bool video = false,
  bool chat = false,
  bool accumulator = false,
  GroupEventParticipationType? participation,
}) => GroupEvent(
  accumulations: [
    if (accumulator)
      const GroupEventAccumulation(id: 'a1', groupAccumulatorId: 'acc-1'),
  ],
  id: _eventId,
  groupId: 'group-1',
  title: 'Green Tara Puja',
  startDate: _times[time]!.$1,
  endDate: _times[time]!.$2,
  isJoined: joined,
  eventFormat: format,
  chatEnabled: chat,
  myParticipationType: participation,
  seriesId: has == 'series' ? _seriesId : null,
  series:
      has == 'series'
          ? const GroupEventPracticeRef(id: _seriesId, name: 'Green Tara')
          : null,
  planId: has == 'plan' ? 'plan-1' : null,
  plan:
      has == 'plan'
          ? const GroupEventPracticeRef(id: 'plan-1', name: 'Green Tara')
          : null,
  groupRecitationCollectionId: has == 'collection' ? 'collection-1' : null,
  youtube: [
    if (has == 'stream' || video)
      const GroupEventLink(
        id: 'y1',
        type: 'youtube',
        url: 'https://youtu.be/BNDTusn8TO8',
        label: 'live',
      ),
  ],
);

GroupEvent _with(GroupEvent event, {bool? joined, DateTime? end}) => GroupEvent(
  id: event.id,
  groupId: event.groupId,
  title: event.title,
  startDate: event.startDate,
  endDate: end ?? event.endDate,
  isJoined: joined ?? event.isJoined,
  eventFormat: event.eventFormat,
  chatEnabled: event.chatEnabled,
  seriesId: event.seriesId,
  series: event.series,
  planId: event.planId,
  plan: event.plan,
  groupRecitationCollectionId: event.groupRecitationCollectionId,
  groupRecitationCollections: event.groupRecitationCollections,
  youtube: event.youtube,
);

class _Page {
  _Page(this.backend, this.analytics, this.storage, this.router);

  final _Backend backend;
  final RecordingAnalyticsService analytics;
  final FakeLocalStorage storage;
  final GoRouter router;

  int events(String name) =>
      analytics.events.where((event) => event.name == name).length;
}

/// The event's page over Home, or on its own.
Future<_Page> _pump(
  WidgetTester tester,
  _Backend backend, {
  AuthState auth = _signedIn,
  bool overHome = true,
  bool openPrayerRequests = false,
  bool joinOnOpen = false,
  bool fromLive = false,
  String? source,
  SpaceEntryLink? spaceEntry,
  Map<String, String> stored = const {},
  Set<int> recorded = const {},
  Set<int> recordedInChinese = const {},
  Future<void>? daysGate,
  bool settle = true,
}) async {
  tester.view.physicalSize = Size(
    // The test font does not fit the sign-in buttons on a phone.
    auth == _signedIn ? 390 : 480,
    844,
  );
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  FakeInAppWebViewPlatform.install();
  final analytics = RecordingAnalyticsService();
  final storage = FakeLocalStorage()..values.addAll(stored);

  final router = GoRouter(
    initialLocation: overHome ? '/home' : '/event',
    routes: [
      GoRoute(
        path: '/home',
        builder:
            (context, state) => TextButton(
              onPressed: () => context.push('/event'),
              child: const Text('Home'),
            ),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const Scaffold(body: Text('Login page')),
      ),
      GoRoute(
        path: '/event',
        builder:
            (context, state) => GroupEventScreen(
              eventId: _eventId,
              openPrayerRequests: openPrayerRequests,
              joinOnOpen: joinOnOpen,
              fromLive: fromLive,
              source: source,
            ),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsServiceProvider.overrideWithValue(analytics),
        localStorageServiceProvider.overrideWithValue(storage),
        groupEventLiveWatchStoreProvider.overrideWithValue(
          GroupEventLiveWatchStore(_WatchStore()),
        ),
        authProvider.overrideWith((ref) => _Auth(auth)),
        planSubtaskCompletionProvider.overrideWith(
          (ref) => _Completions(ref, backend.completed),
        ),
        // No token: the live recitation is not asked for its place.
        authServiceProvider.overrideWithValue(_NoToken()),
        readerSettingsRemoteDatasourceProvider.overrideWithValue(
          FakeReaderSettingsDatasource(
            languages: const [],
            versions: const {'en': []},
          ),
        ),
        readerPendingFontsProvider.overrideWithValue(() async {}),
        textDetailsFutureProvider.overrideWith(
          (ref, params) async =>
              Right<Failure, ReaderResponse>(_textOf(params.textId)),
        ),
        pendingSpaceEntryProvider.overrideWith((ref) => spaceEntry),
        groupProfileRepositoryProvider.overrideWithValue(backend),
        groupEventDetailProvider.overrideWith(
          () =>
              GroupEventDetailNotifier((ref, id, bind) async => backend.event),
        ),
        groupEventParticipantsProvider.overrideWith(
          (ref, id) => _NoParticipants(),
        ),
        groupProfileProvider.overrideWith(
          () => GroupProfileNotifier.fixed(const Left(NetworkFailure('test'))),
        ),
        // Already in the event's group, so a join goes straight to the event.
        pendingJoinedGroupsProvider.overrideWith(
          (ref) => const [GroupProfile(id: 'group-1')],
        ),
        seriesByIdProvider.overrideWith(
          () => AutoDisposeScreenCacheFamilyNotifier(
            (ref, id, bind) async => backend.series,
          ),
        ),
        planByIdFutureProvider.overrideWith(
          () =>
              ScreenCacheFamilyNotifier((ref, id, bind) async => backend.plan),
        ),
        groupRecitationCollectionDetailProvider.overrideWith(
          () => GroupRecitationCollectionDetailNotifier(
            (ref, key, bind) async => backend.collection(key.collectionId),
          ),
        ),
        seriesListFutureProvider.overrideWith(
          () => ScreenCacheNotifier.fixed(const Left(NetworkFailure('test'))),
        ),
        userSeriesEnrollmentsProvider.overrideWith(
          () => ScreenCacheNotifier.fixed(<String>{}),
        ),
        seriesEnrollmentProvider.overrideWith(
          (ref, seriesId) => _Enrollment(seriesId, backend),
        ),
        myPlansPaginatedProvider.overrideWith((ref) => _NoMyPlans()),
        myConnectEventsProvider.overrideWith(
          (ref, filter) => _RecordingEventList(),
        ),
        groupEventInLanguageProvider.overrideWith(
          () => GroupEventInLanguageNotifier(
            (ref, key, bind) async => backend.event,
          ),
        ),
        groupEventStreamLanguagesProvider.overrideWith(
          (ref, eventId) => const AsyncData(<String>[]),
        ),
        recitationLiveProvider.overrideWith(
          (ref, eventId) => RecitationLiveNotifier(
            eventId: eventId,
            restBaseUrl: 'https://api.example.com/api/v1',
            getToken: () async => null,
            observeLifecycle: false,
          ),
        ),
        userPlanDayContentFutureProvider.overrideWith(
          () => AutoDisposeScreenCacheFamilyNotifier.fixed(Right(_day)),
        ),
        userPlanDaysCompletionStatusProvider.overrideWith(
          () => AutoDisposeScreenCacheFamilyNotifier.fixed(
            const Right({1: false}),
          ),
        ),
        planDaysDomainRepositoryProvider.overrideWithValue(
          _Days(recorded, recordedInChinese, daysGate),
        ),
        planDayContentFutureProvider.overrideWith(
          () => AutoDisposeScreenCacheFamilyNotifier(
            (ref, day, bind) async =>
                backend.previewFails
                    ? const Left(NetworkFailure('offline'))
                    : Right(
                      _Days(
                        recorded,
                        recordedInChinese,
                        null,
                      )._dayOf(day.planId, day.dayNumber),
                    ),
          ),
        ),
        seriesPlansByLanguageProvider.overrideWith(
          (ref, id) async => {
            'en': _series.plans.first,
            if (recordedInChinese.isNotEmpty)
              'zh': const Plan(
                id: 'plan-zh',
                title: '綠度母',
                description: '',
                authorId: 'author-1',
                totalDays: 21,
                difficulty: DifficultyLevel.beginner,
                language: 'zh',
              ),
          },
        ),
        planDaysByPlanIdFutureProvider.overrideWith(
          () => AutoDisposeScreenCacheFamilyNotifier.fixed(
            const Right(<PlanDaysModel>[]),
          ),
        ),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  if (overHome) await tester.tap(find.text('Home'));
  if (settle) await _settle(tester);
  return _Page(backend, analytics, storage, router);
}

// The player's shimmer never settles.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await _settle(tester);
}

/// The day's text that is not the room's own opens in the Plan tab.
Future<void> _openSecondText(WidgetTester tester) async {
  await _tap(tester, 'Plan');
  await _tap(tester, 'Praise of the day');
}

const _addToPractices = 'Add to routine';
final _joinBar = find.byType(EventJoinBar);
final _requestsTab = find.byIcon(AppAssets.handsPraying);
final _dayText = find.byType(ReaderScreen);

/// The verses of the open text on screen, by where they are.
Map<String, double> _verses(WidgetTester tester) => {
  for (final element
      in find
          .textContaining(RegExp(r'verse \d+\.'), findRichText: true)
          .evaluate())
    if (element.widget case final RichText verse)
      RegExp(r'verse \d+').firstMatch(verse.text.toPlainText())![0]!:
          tester.getTopLeft(find.byWidget(verse)).dy,
};

EventRoom _room(WidgetTester tester) => tester.widget(find.byType(EventRoom));

GroupEventMode _mode(WidgetTester tester) =>
    tester.widget<GroupEventModeSwitch>(find.byType(GroupEventModeSwitch)).mode;

void main() {
  setUp(
    () => dotenv.testLoad(
      fileInput:
          'BASE_API_URL=https://api.example.com/api/v1\n'
          'LIBRARY_API_URL=https://library.example.com/api\n',
    ),
  );

  // Every kind of event: what it has, how one can follow it, and when.
  group('every kind of event opens at once:', () {
    for (final has in ['series', 'plan', 'collection', 'stream', 'nothing']) {
      for (final format in ['offline', 'online', 'hybrid']) {
        for (final time in _times.keys) {
          for (final joined in [false, true]) {
            testWidgets('$has, $format, $time, ${joined ? 'joined' : 'new'}', (
              tester,
            ) async {
              final backend = _Backend(
                _event(has, format: format, time: time, joined: joined),
              );
              final page = await _pump(tester, backend, source: 'home');

              final over = time == 'after';
              expect(_joinBar, joined || over ? findsNothing : findsOneWidget);
              if (has == 'nothing') {
                expect(find.byType(EventRoom), findsNothing);
                expect(find.byType(EventInfoView), findsOneWidget);
              } else {
                final room = _room(tester);
                expect(room.eventId, _eventId);
                expect(room.joined, joined);
                expect(room.readOnly, over);
                expect(
                  room.online,
                  has == 'stream'
                      ? over || !joined || format == 'online'
                      : !over && format == 'online',
                );
                final ownPlan = has == 'series' && (joined || over);
                expect(
                  find.byType(PlanDetails),
                  ownPlan ? findsOneWidget : findsNothing,
                );
                expect(
                  find.byType(PlanPreviewDetails),
                  has == 'plan' || has == 'series' && !ownPlan
                      ? findsOneWidget
                      : findsNothing,
                );
              }

              // Opening joins no one, and enrols only who joined. Someone in
              // a hybrid event that is only a stream does watch it online.
              expect(
                backend.joins,
                has == 'stream' &&
                        format == 'hybrid' &&
                        time == 'during' &&
                        joined
                    ? [GroupEventParticipationType.online]
                    : isEmpty,
              );
              expect(
                backend.enrolled,
                has == 'series' && joined && !over ? [_seriesId] : isEmpty,
              );
              final viewed = page.analytics.events.singleWhere(
                (event) => event.name == 'group_event_viewed',
              );
              expect(viewed.properties['source'], 'home');
              expect(
                page.events('group_event_live_entered'),
                joined && !over && has != 'nothing' ? 1 : 0,
              );
              expect(tester.takeException(), isNull);
            });
          }
        }
      }
    }
  });

  group('without joining', () {
    for (final has in ['series', 'plan', 'collection']) {
      testWidgets('a $has with a video writes nothing, whatever is picked', (
        tester,
      ) async {
        final backend = _Backend(_event(has, video: true, chat: true));
        final page = await _pump(tester, backend);
        expect(_mode(tester), GroupEventMode.video);

        for (final icon in [
          AppAssets.headphones,
          AppAssets.bookOpenText,
          AppAssets.monitorPlay,
        ]) {
          await tester.tap(find.byIcon(icon));
          await _settle(tester);
        }
        expect(backend.joins, isEmpty);
        expect(backend.enrolled, isEmpty);
        expect(page.storage.values.keys, isNot(contains(contains(_eventId))));
        expect(_requestsTab, findsNothing);
        expect(_joinBar, findsOneWidget);
        expect(page.events('group_event_live_entered'), 0);
      });
    }

    for (final has in ['series', 'plan']) {
      testWidgets('the days of a $has can be read, not practised', (
        tester,
      ) async {
        await _pump(tester, _Backend(_event(has)));
        await _tap(tester, 'Plan');
        expect(find.text('Tara Sadhana'), findsOneWidget);
        expect(find.text(_addToPractices), findsNothing);
        await _tap(tester, 'Tara Sadhana');
        expect(find.text('Join the event to practice'), findsOneWidget);
        expect(find.byType(EventRoom), findsOneWidget);
      });
    }

    testWidgets('a plan is added to the practices once joined', (tester) async {
      await _pump(tester, _Backend(_event('plan')));
      await _tap(tester, 'Plan');
      await _tap(tester, 'Join');
      expect(find.text(_addToPractices), findsOneWidget);
    });

    testWidgets('before the start, the countdown shows over the text', (
      tester,
    ) async {
      await _pump(tester, _Backend(_event('series', time: 'before')));
      expect(find.byType(GroupEventNotStartedCard), findsOneWidget);
      expect(_dayText, findsOneWidget);
      expect(_joinBar, findsOneWidget);
    });

    testWidgets('chants carry nothing to complete', (tester) async {
      await _pump(tester, _Backend(_event('collection')));
      final screen = tester.widget<GroupEventCollectionLiveScreen>(
        find.byType(GroupEventCollectionLiveScreen),
      );
      expect(screen.navigationContext!.collectionId, isNull);
    });
  });

  group('joining', () {
    testWidgets('a hybrid series stays in its text, and becomes theirs', (
      tester,
    ) async {
      final backend = _Backend(_event('series', chat: true));
      final page = await _pump(tester, backend);
      expect(_dayText, findsOneWidget);
      final room = tester.state(find.byType(EventRoom));
      final text = tester.state(_dayText);
      await tester.drag(_dayText, const Offset(0, -900));
      await _settle(tester);
      final place = _verses(tester);
      expect(place, isNotEmpty);
      expect(place.keys, isNot(contains('verse 1')));

      await _tap(tester, 'Join');

      expect(backend.joins, [GroupEventParticipationType.offline]);
      expect(backend.enrolled, [_seriesId]);
      expect(_joinBar, findsNothing);
      expect(_requestsTab, findsOneWidget);
      expect(find.byType(PlanDetails), findsOneWidget);
      expect(find.byType(PlanPreviewDetails), findsNothing);
      // The same room, on the same text.
      expect(tester.state(find.byType(EventRoom)), same(room));
      expect(_dayText, findsOneWidget);
      expect(tester.state(_dayText), same(text));
      // The bar gone, more of it shows below.
      expect(
        _verses(tester),
        containsPair(place.keys.first, place.values.first),
      );
      expect(_verses(tester).keys, containsAll(place.keys));
      expect(page.events('group_event_attended'), 1);
      expect(page.events('group_event_live_entered'), 1);
    });

    for (final joins in [false, true]) {
      testWidgets('a text open from before counts once read '
          '${joins ? 'after joining' : 'only by those who joined'}', (
        tester,
      ) async {
        final backend = _Backend(_event('series'));
        await _pump(tester, backend);
        if (joins) await _tap(tester, 'Join');
        await tester.tap(
          find
              .descendant(
                of: find.byType(PlanNavigationBottomBar),
                matching: find.byType(IconButton),
              )
              .last,
        );
        await _settle(tester);
        // On to the day's next text.
        expect(tester.widget<ReaderScreen>(_dayText).textId, 'praise');
        expect(backend.completed, joins ? ['sub-1'] : isEmpty);
      });
    }

    testWidgets('a task open in the Plan tab goes on, and counts from then '
        'until they leave', (tester) async {
      final backend = _Backend(_event('series'));
      await _pump(tester, backend);
      await _openSecondText(tester);
      final tasks = _room(tester).day!.controller;
      final generation = tasks.generation;
      expect(tasks.item!.subtaskIds, isEmpty);

      await _tap(tester, 'Join');
      expect(find.byType(PlanDetails), findsOneWidget);
      expect(tasks.item!.textId, 'praise');
      expect(tasks.item!.subtaskIds, ['sub-3']);
      expect(tasks.navigationContext!.currentItem, same(tasks.item));
      expect(tasks.generation, generation);

      backend.setJoined(false);
      ProviderScope.containerOf(
        tester.element(find.byType(GroupEventScreen)),
        listen: false,
      ).invalidate(groupEventDetailProvider(_eventId));
      await _settle(tester);
      expect(find.byType(PlanPreviewDetails), findsOneWidget);
      expect(tasks.item!.textId, 'praise');
      expect(tasks.item!.subtaskIds, isEmpty);
      expect(tasks.generation, generation);
    });

    for (final has in ['series', 'plan']) {
      testWidgets('brings the text of a $has kept from them before', (
        tester,
      ) async {
        final backend =
            _Backend(_event(has, video: true))
              ..series = const Left(AuthorizationFailure('private'))
              ..plan = const Left(AuthorizationFailure('private'));
        await _pump(tester, backend);
        expect(find.byType(GroupEventCollectionLiveScreen), findsOneWidget);
        backend
          ..series = Right(_series)
          ..plan = Right(_series.plans.first);

        await _tap(tester, 'Join');
        expect(find.byType(GroupEventCollectionLiveScreen), findsNothing);
        expect(
          find.byType(has == 'series' ? PlanDetails : PlanPreviewDetails),
          findsOneWidget,
        );
        expect(_joinBar, findsNothing);
      });
    }

    testWidgets('a text still kept from them leaves the stream on', (
      tester,
    ) async {
      final backend = _Backend(_event('series', video: true))
        ..series = const Left(AuthorizationFailure('private'));
      await _pump(tester, backend);
      await _tap(tester, 'Join');
      expect(find.byType(GroupEventCollectionLiveScreen), findsOneWidget);
      expect(_joinBar, findsNothing);
    });

    testWidgets('an event with nothing to open brings its prayer requests', (
      tester,
    ) async {
      await _pump(tester, _Backend(_event('nothing', chat: true)));
      expect(_requestsTab, findsNothing);
      await _tap(tester, 'Join');
      await tester.tap(_requestsTab);
      await _settle(tester);
      expect(find.byType(PrayerRequestsSheet), findsOneWidget);
    });

    testWidgets('keeps the video playing, and counts it as online', (
      tester,
    ) async {
      final backend = _Backend(_event('series', video: true, chat: true));
      await _pump(tester, backend);
      final player = tester.state(find.byType(GroupEventLivePlayer));

      await _tap(tester, 'Join');

      expect(tester.state(find.byType(GroupEventLivePlayer)), same(player));
      expect(_mode(tester), GroupEventMode.video);
      expect(backend.joins, [
        GroupEventParticipationType.offline,
        GroupEventParticipationType.online,
      ]);
    });

    for (final has in ['plan', 'collection', 'stream']) {
      testWidgets('a $has stays in the same room', (tester) async {
        final backend = _Backend(
          _event(has, format: 'online', video: true, chat: true),
        );
        await _pump(tester, backend);
        final room = tester.state(find.byType(EventRoom));
        await _tap(tester, 'Join');
        expect(tester.state(find.byType(EventRoom)), same(room));
        // The server fills in an event's only format.
        expect(backend.joins, [null]);
        expect(backend.enrolled, isEmpty);
        // Alone under a stream, they need no tab.
        expect(
          has == 'stream'
              ? find.byType(GroupEventPrayerRequestsTab)
              : _requestsTab,
          findsOneWidget,
        );
        expect(_joinBar, findsNothing);
      });
    }

    testWidgets('chants count from then on', (tester) async {
      await _pump(tester, _Backend(_event('collection')));
      await _tap(tester, 'Join');
      final screen = tester.widget<GroupEventCollectionLiveScreen>(
        find.byType(GroupEventCollectionLiveScreen),
      );
      expect(screen.navigationContext!.collectionId, 'collection-1');
    });

    testWidgets('an event with nothing to open stays what it is about', (
      tester,
    ) async {
      await _pump(tester, _Backend(_event('nothing')));
      await _tap(tester, 'Join');
      expect(find.byType(EventInfoView), findsOneWidget);
      expect(_joinBar, findsNothing);
    });

    testWidgets('the lists under the page are read again, for their Continue', (
      tester,
    ) async {
      await _pump(tester, _Backend(_event('series')));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(GroupEventScreen)),
        listen: false,
      );
      final list = myConnectEventsProvider(ConnectEventFormatFilter.all);
      addTearDown(container.listen(list, (_, _) {}).close);
      final events = container.read(list.notifier) as _RecordingEventList;

      await _tap(tester, 'Join');
      expect(events.refreshes, 1);
    });

    testWidgets('the button waits, and is not pressed twice', (tester) async {
      final gate = Completer<void>();
      final backend = _Backend(_event('series'))..joinGate = gate.future;
      await _pump(tester, backend);
      await _tap(tester, 'Join');
      expect(find.text('Join'), findsNothing);
      await tester.tap(
        find.descendant(of: _joinBar, matching: find.byType(FilledButton)),
      );
      await _settle(tester);
      expect(backend.joins, hasLength(1));
      gate.complete();
      await _settle(tester);
      expect(_joinBar, findsNothing);
    });

    testWidgets('pressed on the way in, they are joined once it is open', (
      tester,
    ) async {
      final backend = _Backend(_event('series'));
      await _pump(tester, backend, joinOnOpen: true);
      expect(backend.joins, hasLength(1));
      expect(_room(tester).joined, isTrue);
      expect(_joinBar, findsNothing);
    });

    testWidgets('pressed on the way in, someone already in it is not joined '
        'again', (tester) async {
      final backend = _Backend(_event('series'))..setJoined(true);
      await _pump(tester, backend, joinOnOpen: true);
      expect(backend.joins, isEmpty);
      expect(_room(tester).joined, isTrue);
    });

    testWidgets('pressed on the way in and refused, Join is there to press', (
      tester,
    ) async {
      final backend = _Backend(_event('series'))
        ..joinFails = const NetworkFailure('offline');
      await _pump(tester, backend, joinOnOpen: true);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
    });

    testWidgets('pressed on the way in, a guest is asked to sign in', (
      tester,
    ) async {
      final backend = _Backend(_event('series'));
      await _pump(tester, backend, auth: _guest, joinOnOpen: true);
      expect(find.byType(LoginDrawer), findsOneWidget);
      expect(backend.joins, isEmpty);
    });

    testWidgets('when it fails it says so, and can be pressed again', (
      tester,
    ) async {
      final backend = _Backend(_event('series'))
        ..joinFails = const NetworkFailure('offline');
      await _pump(tester, backend);
      await _tap(tester, 'Join');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
      expect(_room(tester).joined, isFalse);
      expect(backend.enrolled, isEmpty);

      backend.joinFails = null;
      await _tap(tester, 'Join');
      expect(_room(tester).joined, isTrue);
    });

    testWidgets('joined but not enrolled, they read on in the preview', (
      tester,
    ) async {
      final backend = _Backend(_event('series', chat: true))..enrolFails = true;
      await _pump(tester, backend);
      await _tap(tester, 'Join');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byType(PlanPreviewDetails), findsOneWidget);
      expect(_joinBar, findsNothing);
      expect(_requestsTab, findsOneWidget);
    });

    testWidgets('leaving the page meanwhile breaks nothing', (tester) async {
      final gate = Completer<void>();
      final backend = _Backend(_event('series'))..enrolGate = gate.future;
      final page = await _pump(tester, backend);
      await _tap(tester, 'Join');
      page.router.pop();
      await _settle(tester);
      gate.complete();
      await _settle(tester);
      expect(find.text('Home'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('leaving the event', () {
    for (final has in ['series', 'collection']) {
      testWidgets('a $has brings Join back, and nothing joins again', (
        tester,
      ) async {
        final backend = _Backend(
          _event(has, joined: true, video: true, chat: true),
        );
        await _pump(tester, backend);
        expect(_joinBar, findsNothing);
        backend
          ..setJoined(false)
          ..joins.clear()
          ..enrolled.clear();
        ProviderScope.containerOf(
          tester.element(find.byType(GroupEventScreen)),
          listen: false,
        ).invalidate(groupEventDetailProvider(_eventId));
        await _settle(tester);

        expect(_joinBar, findsOneWidget);
        expect(_requestsTab, findsNothing);
        expect(find.byType(PlanDetails), findsNothing);
        await tester.tap(find.byIcon(AppAssets.headphones));
        await _settle(tester);
        expect(backend.joins, isEmpty);
        expect(backend.enrolled, isEmpty);
      });
    }

    for (final has in ['series', 'collection', 'nothing']) {
      testWidgets('of $has, from its info, stays on it', (tester) async {
        final backend = _Backend(_event(has, joined: true, video: false));
        await _pump(tester, backend);
        if (has != 'nothing') {
          await tester.tap(find.byIcon(AppAssets.about));
          await _settle(tester);
        }
        await tester.ensureVisible(find.text('Leave event'));
        await tester.pump();
        await _tap(tester, 'Leave event');
        await tester.tap(find.text('Leave event').last);
        await _settle(tester);
        await _settle(tester);

        expect(find.byType(GroupEventScreen), findsOneWidget);
        expect(_joinBar, findsOneWidget);
        expect(find.text('Leave event'), findsNothing);
        expect(find.byType(PlanDetails), findsNothing);
        expect(backend.joins, isEmpty);
      });
    }

    testWidgets('having joined here, leaving and joining again work', (
      tester,
    ) async {
      final backend = _Backend(_event('series', chat: true));
      await _pump(tester, backend);
      await _tap(tester, 'Join');
      backend.setJoined(false);
      ProviderScope.containerOf(
        tester.element(find.byType(GroupEventScreen)),
        listen: false,
      ).invalidate(groupEventDetailProvider(_eventId));
      await _settle(tester);
      expect(_joinBar, findsOneWidget);
      await _tap(tester, 'Join');
      expect(_joinBar, findsNothing);
      expect(find.byType(PlanDetails), findsOneWidget);
    });
  });

  group('leaving when the preview of the plan does not load', () {
    Future<void> leave(WidgetTester tester, _Backend backend) async {
      backend.setJoined(false);
      ProviderScope.containerOf(
        tester.element(find.byType(GroupEventScreen)),
        listen: false,
      ).invalidate(groupEventDetailProvider(_eventId));
      await _settle(tester);
      expect(_joinBar, findsOneWidget);
      expect(find.byType(PlanDetails), findsOneWidget);
    }

    for (final rejoins in [false, true]) {
      testWidgets('the open text '
          '${rejoins ? 'counts again once joined again' : 'stops counting'}', (
        tester,
      ) async {
        final backend = _Backend(_event('series', joined: true))
          ..previewFails = true;
        await _pump(tester, backend);
        final text = tester.state(_dayText);
        await leave(tester, backend);
        if (rejoins) await _tap(tester, 'Join');
        expect(tester.state(_dayText), same(text));
        await tester.tap(
          find
              .descendant(
                of: find.byType(PlanNavigationBottomBar),
                matching: find.byType(IconButton),
              )
              .last,
        );
        await _settle(tester);
        expect(tester.widget<ReaderScreen>(_dayText).textId, 'praise');
        expect(backend.completed, rejoins ? ['sub-1'] : isEmpty);
      });
    }

    testWidgets('a task open in the Plan tab does the same', (tester) async {
      final backend = _Backend(_event('series', joined: true))
        ..previewFails = true;
      await _pump(tester, backend);
      await _openSecondText(tester);
      final tasks = _room(tester).day!.controller;
      final generation = tasks.generation;
      expect(tasks.item!.subtaskIds, ['sub-3']);

      await leave(tester, backend);
      expect(tasks.item!.textId, 'praise');
      expect(
        tasks.navigationContext!.planTextItems!.expand((i) => i.subtaskIds),
        isEmpty,
      );

      await _tap(tester, 'Join');
      expect(tasks.item!.subtaskIds, ['sub-3']);
      expect(tasks.generation, generation);
    });
  });

  group('someone who joined', () {
    testWidgets('gets it as they attend, without joining again', (
      tester,
    ) async {
      final backend = _Backend(
        _event(
          'series',
          video: true,
          time: 'before',
          joined: true,
          participation: GroupEventParticipationType.online,
        ),
      );
      await _pump(tester, backend);
      expect(_room(tester).online, isTrue);
      expect(backend.joins, isEmpty);
      expect(
        tester.widget<PlanDetails>(find.byType(PlanDetails)).readOnly,
        isFalse,
      );
    });

    for (final has in ['series', 'plan', 'collection']) {
      testWidgets('in person, coming from the live stream of a $has, goes on '
          'with it', (tester) async {
        final event = _event(
          has,
          video: true,
          joined: true,
          participation: GroupEventParticipationType.offline,
        );
        final page = await _pump(tester, _Backend(event), fromLive: true);
        expect(_mode(tester), GroupEventMode.video);
        expect(page.backend.joins, isEmpty);
        expect(page.storage.values['recently_opened_events'], _eventId);

        // Picking a way to follow it here is what makes them online.
        await tester.tap(find.byIcon(AppAssets.headphones));
        await _settle(tester);
        expect(page.backend.joins, [GroupEventParticipationType.online]);
      });
    }

    testWidgets('in person, coming from elsewhere, reads along', (
      tester,
    ) async {
      await _pump(
        tester,
        _Backend(
          _event(
            'series',
            video: true,
            joined: true,
            participation: GroupEventParticipationType.offline,
          ),
        ),
      );
      expect(_mode(tester), GroupEventMode.text);
    });

    testWidgets('from the live stream too, their own choice counts', (
      tester,
    ) async {
      await _pump(
        tester,
        _Backend(_event('series', video: true, joined: true)),
        fromLive: true,
        stored: {'event_last_view:$_eventId': 'text'},
      );
      expect(_mode(tester), GroupEventMode.text);
    });

    testWidgets('finds it as they last followed it', (tester) async {
      await _pump(
        tester,
        _Backend(
          _event(
            'series',
            video: true,
            joined: true,
            participation: GroupEventParticipationType.online,
          ),
        ),
        stored: {'event_last_view:$_eventId': 'text'},
      );
      expect(_mode(tester), GroupEventMode.text);
    });
  });

  group('an event with several chant collections', () {
    GroupEvent event({bool joined = true}) => GroupEvent(
      id: _eventId,
      groupId: 'group-1',
      title: 'Green Tara Puja',
      startDate: _times['before']!.$1,
      endDate: _times['before']!.$2,
      isJoined: joined,
      eventFormat: 'offline',
      groupRecitationCollections: const [
        GroupEventPracticeRef(id: 'c1', name: 'Morning'),
        GroupEventPracticeRef(id: 'c2', name: 'Evening'),
      ],
    );
    const missing = "Some chants couldn't be loaded";

    GroupRecitationCollection chants(String id) => GroupRecitationCollection(
      id: id,
      groupId: 'group-1',
      name: id,
      items: [
        GroupRecitationCollectionItem(
          id: 'chant-$id',
          textId: 'text-$id',
          title: 'Praises',
          language: 'en',
          type: 'chant',
          displayOrder: 1,
        ),
      ],
    );
    List<String> opened(WidgetTester tester) => [
      for (final source
          in tester
              .widget<GroupEventCollectionLiveScreen>(
                find.byType(GroupEventCollectionLiveScreen),
              )
              .navigationContext!
              .currentItem!
              .sources)
        source.textId,
    ];
    _Backend failing(Failure Function() failure, {bool joined = true}) =>
        _Backend(event(joined: joined))
          ..collection =
              (id) => id == 'c2' ? Left(failure()) : Right(chants(id));

    testWidgets('says when one did not load, and opens whole on Retry', (
      tester,
    ) async {
      final backend = failing(() => const NetworkFailure('offline'));
      await _pump(tester, backend);
      expect(find.byType(EventRoom), findsNothing);
      expect(find.byType(EventInfoView), findsOneWidget);
      expect(find.text(missing), findsOneWidget);

      backend.collection = (id) => Right(chants(id));
      await _tap(tester, 'Retry');
      expect(find.text(missing), findsNothing);
      expect(opened(tester), ['text-c1', 'text-c2']);
    });

    testWidgets('one that keeps failing does not keep anyone out', (
      tester,
    ) async {
      await _pump(tester, failing(() => const ServerFailure('broken')));
      await _tap(tester, 'Retry');
      expect(opened(tester), ['text-c1']);
    });

    testWidgets('one that is gone is left out without a word', (tester) async {
      await _pump(tester, failing(() => const NotFoundFailure('gone')));
      expect(find.text(missing), findsNothing);
      expect(opened(tester), ['text-c1']);
    });

    testWidgets('none loading never opens it empty', (tester) async {
      final backend = _Backend(event())
        ..collection = (_) => const Left(NetworkFailure('offline'));
      await _pump(tester, backend);
      await _tap(tester, 'Retry');
      expect(find.byType(EventRoom), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('someone new can retry, or join all the same', (tester) async {
      final backend = failing(
        () => const NetworkFailure('offline'),
        joined: false,
      );
      await _pump(tester, backend);
      expect(find.text('Retry'), findsOneWidget);
      await _tap(tester, 'Join');
      expect(backend.joins, hasLength(1));
      expect(_joinBar, findsNothing);
      await _tap(tester, 'Retry');
      expect(_room(tester).joined, isTrue);
    });
  });

  group('an event looked back on', () {
    testWidgets('opens the first day with a recording, joining nothing', (
      tester,
    ) async {
      final backend = _Backend(_event('series', time: 'after'));
      await _pump(tester, backend, recorded: {2, 3});
      final details = tester.widget<PlanDetails>(find.byType(PlanDetails));
      expect(details.selectedDay, 2);
      expect(details.showLiveStream, isTrue);
      expect(details.readOnly, isTrue);
      expect(backend.enrolled, isEmpty);
      expect(backend.joins, isEmpty);
    });

    testWidgets('opens on another language\'s when its own has none', (
      tester,
    ) async {
      await _pump(
        tester,
        _Backend(_event('series', time: 'after')),
        recordedInChinese: {6},
      );
      final details = tester.widget<PlanDetails>(find.byType(PlanDetails));
      expect(details.selectedDay, 6);
      expect(details.showLiveStream, isTrue);
    });

    testWidgets('can be left while it looks for the recordings', (
      tester,
    ) async {
      final gate = Completer<void>();
      final page = await _pump(
        tester,
        _Backend(_event('series', time: 'after')),
        recordedInChinese: {6},
        daysGate: gate.future,
      );
      expect(find.byType(EventRoom), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      expect(find.text('Home'), findsOneWidget);
      gate.complete();
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(page.router.state.uri.path, '/home');
    });

    testWidgets('opens day 1 on the text when nothing was recorded', (
      tester,
    ) async {
      await _pump(tester, _Backend(_event('series', time: 'after')));
      final details = tester.widget<PlanDetails>(find.byType(PlanDetails));
      expect(details.selectedDay, 1);
      expect(details.showLiveStream, isFalse);
    });

    testWidgets('does the same for a plan without a series', (tester) async {
      await _pump(
        tester,
        _Backend(_event('plan', time: 'after')),
        recorded: {5},
      );
      final preview = tester.widget<PlanPreviewDetails>(
        find.byType(PlanPreviewDetails),
      );
      expect(preview.initialDay, 5);
      expect(preview.showLiveStream, isTrue);
      expect(preview.readOnly, isTrue);
    });

    for (final auth in [_guest, _signedOut]) {
      testWidgets('is open to ${auth.isGuest ? 'a guest' : 'anyone'}', (
        tester,
      ) async {
        await _pump(
          tester,
          _Backend(_event('series', time: 'after')),
          auth: auth,
          recorded: {2},
        );
        expect(find.byType(PlanPreviewDetails), findsOneWidget);
        expect(_joinBar, findsNothing);
        expect(find.byType(LoginDrawer), findsNothing);
      });
    }

    testWidgets('Join goes when the event ends', (tester) async {
      final backend = _Backend(
        _with(
          _event('collection'),
          end: DateTime.now().add(const Duration(milliseconds: 10)),
        ),
      );
      await _pump(tester, backend);
      // The page looks at the clock every half a minute.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(seconds: 31));
      await _settle(tester);
      expect(_joinBar, findsNothing);
      expect(find.byType(EventRoom), findsOneWidget);
    });
  });

  group('without an account', () {
    for (final auth in [_guest, _signedOut]) {
      final who = auth.isGuest ? 'a guest' : 'someone signed out';
      for (final has in ['series', 'plan', 'collection']) {
        testWidgets('$who can look around a $has; Join asks to sign in', (
          tester,
        ) async {
          final backend = _Backend(_event(has));
          await _pump(tester, backend, auth: auth);
          expect(find.byType(EventRoom), findsOneWidget);
          expect(find.byType(PlanDetails), findsNothing);
          expect(find.byType(LoginDrawer), findsNothing);
          await _tap(tester, 'Join');
          expect(find.byType(LoginDrawer), findsOneWidget);
          expect(backend.joins, isEmpty);
          expect(backend.enrolled, isEmpty);
        });
      }

      testWidgets('$who sees what it is about when its text is private', (
        tester,
      ) async {
        final backend = _Backend(_event('series'))
          ..series = const Left(AuthorizationFailure('private'));
        await _pump(tester, backend, auth: auth);
        expect(find.byType(EventInfoView), findsOneWidget);
        expect(find.text('Retry'), findsNothing);
        expect(_joinBar, findsOneWidget);
      });
    }

    testWidgets('a text that did not load can be tried again', (tester) async {
      final backend = _Backend(_event('series'))
        ..series = const Left(NetworkFailure('offline'));
      await _pump(tester, backend);
      expect(find.byType(EventInfoView), findsOneWidget);
      backend.series = Right(_series);
      ProviderScope.containerOf(
        tester.element(find.byType(GroupEventScreen)),
        listen: false,
      ).invalidate(seriesByIdProvider(_seriesId));
      await _tap(tester, 'Retry');
      expect(find.byType(EventRoom), findsOneWidget);
    });
  });

  group('an event that does not load', () {
    testWidgets('one that is gone says so, with a way back', (tester) async {
      final backend = _Backend(_event('series'))
        ..event = const Left(NotFoundFailure('gone'));
      final page = await _pump(tester, backend);
      expect(find.byType(EventRoom), findsNothing);
      expect(_joinBar, findsNothing);
      expect(page.events('group_event_viewed'), 0);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('one the network kept back opens on another try', (
      tester,
    ) async {
      final event = _event('series');
      final backend = _Backend(event)
        ..event = const Left(NetworkFailure('offline'));
      await _pump(tester, backend);
      backend.event = Right(event);
      await tester.tap(find.byType(ElevatedButton).first);
      await _settle(tester);
      expect(find.byType(EventRoom), findsOneWidget);
    });

    testWidgets('a refresh that fails leaves the event on screen', (
      tester,
    ) async {
      final backend = _Backend(_event('series'));
      await _pump(tester, backend);
      backend.event = const Left(NetworkFailure('offline'));
      ProviderScope.containerOf(
        tester.element(find.byType(GroupEventScreen)),
        listen: false,
      ).invalidate(groupEventDetailProvider(_eventId));
      await _settle(tester);
      expect(find.byType(EventRoom), findsOneWidget);
    });
  });

  group('Back', () {
    testWidgets('returns to where the event was opened from', (tester) async {
      await _pump(tester, _Backend(_event('series', joined: true)));
      await tester.tap(find.byIcon(AppAssets.arrowLeft).first);
      await _settle(tester);
      expect(find.text('Home'), findsOneWidget);
      expect(find.byType(GroupEventScreen), findsNothing);
    });

    for (final has in ['series', 'nothing']) {
      testWidgets('goes Home from a link with nothing under it ($has)', (
        tester,
      ) async {
        await _pump(tester, _Backend(_event(has)), overHome: false);
        await tester.tap(find.byIcon(AppAssets.arrowLeft).first);
        await _settle(tester);
        expect(find.text('Home'), findsOneWidget);
      });
    }
  });

  group('the phone\'s Back', () {
    for (final auth in [_signedIn, _signedOut]) {
      final who = auth == _signedIn ? 'signed in' : 'signed out';
      testWidgets('closes a task open in the Plan tab, $who', (tester) async {
        final page = await _pump(
          tester,
          _Backend(_event('series')),
          auth: auth,
        );
        await _openSecondText(tester);
        expect(_room(tester).day!.controller.isOpen, isTrue);

        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(find.byType(GroupEventScreen), findsOneWidget);
        expect(page.router.state.uri.path, '/event');
        expect(_room(tester).day!.controller.isOpen, isFalse);

        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(find.byType(GroupEventScreen), findsNothing);
        expect(
          page.router.state.uri.path,
          auth == _signedIn ? '/home' : '/login',
        );
      });

      testWidgets('closes a page of what the event is about, $who', (
        tester,
      ) async {
        final page = await _pump(
          tester,
          _Backend(_event('nothing', accumulator: true)),
          auth: auth,
        );
        await tester.ensureVisible(find.text('Accumulations'));
        await _tap(tester, 'Accumulations');
        expect(find.text('About'), findsNothing);

        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(find.text('About'), findsOneWidget);
        expect(page.router.state.uri.path, '/event');

        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(
          page.router.state.uri.path,
          auth == _signedIn ? '/home' : '/login',
        );
      });
    }
  });

  group('from a prayer request notification', () {
    testWidgets('it opens on the prayer requests', (tester) async {
      await _pump(
        tester,
        _Backend(_event('series', joined: true, chat: true)),
        openPrayerRequests: true,
      );
      expect(find.byType(GroupEventPrayerRequestsTab), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('without a room they come in a sheet', (tester) async {
      await _pump(
        tester,
        _Backend(_event('nothing', joined: true, chat: true)),
        openPrayerRequests: true,
      );
      expect(find.byType(PrayerRequestsSheet), findsOneWidget);
    });

    testWidgets('someone who left the event just sees the event', (
      tester,
    ) async {
      await _pump(
        tester,
        _Backend(_event('series', chat: true)),
        openPrayerRequests: true,
      );
      expect(find.byType(PrayerRequestsSheet), findsNothing);
      expect(find.byType(GroupEventPrayerRequestsTab), findsNothing);
      expect(_joinBar, findsOneWidget);
    });

    testWidgets('signed out, it asks to sign in', (tester) async {
      await _pump(
        tester,
        _Backend(_event('series', chat: true)),
        auth: _guest,
        openPrayerRequests: true,
      );
      expect(find.byType(LoginDrawer), findsOneWidget);
    });
  });

  group('from a space\'s landing page', () {
    const link = SpaceEntryLink(eventId: _eventId, spaceId: 'group-1');

    testWidgets('signed out, signing in is asked over the event', (
      tester,
    ) async {
      await _pump(
        tester,
        _Backend(_event('series')),
        auth: _signedOut,
        overHome: false,
        spaceEntry: link,
      );
      expect(find.byType(LoginDrawer), findsOneWidget);
      expect(find.byType(EventRoom), findsOneWidget);
    });

    testWidgets('Back goes to login, and says no to the event', (tester) async {
      final page = await _pump(
        tester,
        _Backend(_event('series')),
        auth: _signedOut,
        spaceEntry: link,
      );
      Navigator.of(tester.element(find.byType(LoginDrawer))).pop();
      await _settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(GroupEventScreen)),
        listen: false,
      );
      await tester.tap(find.byIcon(AppAssets.arrowLeft).first);
      await _settle(tester);
      expect(page.router.state.uri.path, '/login');
      expect(container.read(pendingSpaceEntryProvider), isNull);
    });

    testWidgets('an event that is gone drops the link and goes to login', (
      tester,
    ) async {
      final page = await _pump(
        tester,
        _Backend(_event('series'))..event = const Left(NotFoundFailure('gone')),
        auth: _signedOut,
        overHome: false,
        spaceEntry: link,
      );
      expect(page.router.state.uri.path, '/login');
      expect(find.byType(LoginDrawer), findsNothing);
    });

    testWidgets('once the link joined them, the event is theirs at once', (
      tester,
    ) async {
      final backend = _Backend(_event('series', chat: true));
      await _pump(tester, backend);
      expect(_joinBar, findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(GroupEventScreen)),
        listen: false,
      );
      container.read(spaceEntryJoinedProvider.notifier).state = _eventId;
      await _settle(tester);
      expect(_joinBar, findsNothing);
      expect(_requestsTab, findsOneWidget);
      expect(find.byType(PlanDetails), findsOneWidget);
      expect(container.read(spaceEntryJoinedProvider), isNull);
    });
  });
}
