import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/analytics/analytics_service.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/screens/group_event_collection_live_screen.dart';
import 'package:flutter_pecha/features/group_profile/presentation/screens/group_event_detail_screen.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_ended_card.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_participants_drawer.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_events_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/home/domain/entities/series.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_enrollment_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/series_provider.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_days_model.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/data/models/response/user_plan_day_detail_response.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_plans_model.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_subtasks_dto.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_tasks_dto.dart';
import 'package:flutter_pecha/features/plans/domain/entities/plan.dart';
import 'package:flutter_pecha/features/plans/domain/repositories/plan_days_repository.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/my_plans_paginated_provider.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plan_days_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plans_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_track/activity_list.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_track/plan_details.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../widgets/fake_in_app_webview_platform.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_members_page.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_join_requests_page.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_reports_page.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_notifier.dart';

class _FakeAnalyticsService implements AnalyticsService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> identify({
    required String userId,
    Map<String, Object?>? properties,
  }) async {}

  @override
  Future<void> reset() async {}

  @override
  Future<void> track(String event, {Map<String, Object?>? properties}) async {}

  @override
  Future<void> setSuperProperties(Map<String, Object?> properties) async {}

  @override
  List<NavigatorObserver> get routeObservers => [NavigatorObserver()];
}

class _FakeStorage implements LocalStorageService {
  @override
  Future<void> setUserData(Map<String, dynamic> userData) async {}

  @override
  Future<Map<String, dynamic>?> getUserData() async => null;

  @override
  Future<void> clearUserData() async {}

  @override
  Future<T?> get<T>(String key) async => null;

  @override
  Future<bool> set<T>(String key, T value) async => true;

  @override
  Future<bool> remove(String key) async => true;

  @override
  Future<bool> clear() async => true;

  @override
  Future<bool> containsKey(String key) async => false;
}

class _SignedInAuth extends StateNotifier<AuthState> implements AuthNotifier {
  _SignedInAuth() : super(const AuthState(isLoggedIn: true));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records every series enrollment instead of calling the API.
class _RecordingEnrollment extends StateNotifier<SeriesEnrollmentState>
    implements SeriesEnrollmentNotifier {
  _RecordingEnrollment(this._seriesId, this._calls, [this._gate])
    : super(const SeriesEnrollmentIdle());

  final String _seriesId;
  final List<String> _calls;
  final Future<void>? _gate;

  @override
  Future<bool> enroll({String? groupId}) async {
    _calls.add(_seriesId);
    await _gate;
    if (mounted) state = const SeriesEnrollmentSuccess();
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What the last plan or room was opened with.
Object? _opened;

/// How the last join said the person attends.
GroupEventParticipationType? _participation;

/// Records event joins (a participation saved) instead of calling the API.
class _RecordingGroupRepository implements GroupProfileRepositoryInterface {
  @override
  GroupPracticesPage? readStoredGroupPractices(
    String groupId, {
    required String language,
    List<GroupPracticeType>? types,
  }) => null;

  @override
  GroupMembersPage? readStoredGroupMembers(String groupId) =>
      null;

  @override
  GroupEventParticipantsPage? readStoredGroupEventParticipants(
    String eventId,
  ) => null;

  @override
  GroupJoinRequestsPage? readStoredGroupJoinRequests(
    String groupId,
  ) => null;

  @override
  GroupReportsPage? readStoredGroupReports(String groupId) =>
      null;

  _RecordingGroupRepository(this._joins);

  final List<String> _joins;

  @override
  Future<Either<Failure, void>> joinGroupEvent(
    String eventId, {
    GroupEventParticipationType? participationType,
  }) async {
    _joins.add(eventId);
    _participation = participationType;
    return const Right(null);
  }

  @override
  Future<Either<Failure, Set<String>>> getTodayRecitationCollectionCompletions({
    required String collectionId,
  }) async => const Right({});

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

GroupEvent _event({
  required String format,
  required bool isJoined,
  GroupEventParticipationType? participation,
}) => GroupEvent(
      id: _eventId,
      groupId: 'group-1',
      title: 'Green Tara Puja',
      startDate: DateTime.now().add(const Duration(days: 1)),
      endDate: DateTime.now().add(const Duration(days: 2)),
      isJoined: isJoined,
      seriesId: _seriesId,
      series: const GroupEventPracticeRef(id: _seriesId, name: 'Green Tara'),
      eventFormat: format,
      myParticipationType: participation,
    );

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
          contentType: 'TEXT',
          content: 'Green Tara is the swift protector.',
        ),
      ],
    ),
  ],
  isCompleted: false,
);

/// The event page under a router whose `/practice/details` builds
/// `PlanDetails` from `extra` the way `app_router.dart` does.
Future<void> _pumpEventPage(
  WidgetTester tester, {
  required GroupEvent event,
  required List<String> enrollments,
  required List<String> joins,
  // A pending stream counts as live, so the online page mounts its header.
  Future<Either<Failure, GroupEvent>> Function()? stream,
  // Tapped on Home or on a row: straight on into the event.
  bool enter = false,
  // Holds the series enrollment open until it completes.
  Future<void>? enrollGate,
  // What a chant collection loads as; the one collection without it.
  Either<Failure, GroupRecitationCollection> Function(String id)? collection,
  // Days of the plan with a recording.
  Set<int> recorded = const {},
  // The same for the series' Chinese plan.
  Set<int> recordedInChinese = const {},
  // Holds the days back until it completes.
  Future<void>? daysGate,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  FakeInAppWebViewPlatform.install();

  final router = GoRouter(
    initialLocation: enter ? '/home' : '/',
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, state) => TextButton(
          onPressed: () => context.push('/'),
          child: const Text('Home'),
        ),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) =>
            GroupEventDetailScreen(eventId: _eventId, enter: enter),
      ),
      GoRoute(
        path: '/practice/details',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return PlanDetails(
            plan: extra!['plan'] as UserPlansModel,
            selectedDay: extra['selectedDay'] as int? ?? 1,
            startDate: extra['startDate'] as DateTime? ?? DateTime.now(),
            seriesId: extra['seriesId'] as String?,
            eventId: extra['eventId'] as String?,
            showLiveStream: extra['showLiveStream'] as bool? ?? true,
            readOnly: extra['readOnly'] as bool? ?? false,
          );
        },
      ),
      // Where an event without a series goes: its plan, or its own room.
      GoRoute(
        path: AppRoutes.practicePlanPreview,
        builder: (context, state) {
          _opened = state.extra;
          return const Text('The plan');
        },
      ),
      GoRoute(
        path: AppRoutes.groupEventCollectionPath(':id'),
        builder: (context, state) {
          _opened = state.extra;
          return const Text('The room');
        },
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsServiceProvider.overrideWithValue(_FakeAnalyticsService()),
        localStorageServiceProvider.overrideWithValue(_FakeStorage()),
        authProvider.overrideWith((ref) => _SignedInAuth()),
        groupProfileRepositoryProvider.overrideWithValue(
          _RecordingGroupRepository(joins),
        ),
        groupEventDetailProvider.overrideWith(
          () => GroupEventDetailNotifier.fixed(Right(event)),
        ),
        groupEventParticipantsProvider.overrideWith(
          (ref, id) => _NoParticipants(),
        ),
        groupProfileProvider.overrideWith(
          () => GroupProfileNotifier.fixed(const Left(NetworkFailure('test'))),
        ),
        // The attendee already belongs to the event's group, so a join goes
        // straight to the event.
        pendingJoinedGroupsProvider.overrideWith(
          (ref) => const [GroupProfile(id: 'group-1')],
        ),
        seriesByIdProvider.overrideWith(
          () => AutoDisposeScreenCacheFamilyNotifier.fixed(Right(_series)),
        ),
        planByIdFutureProvider.overrideWith(
          () => ScreenCacheFamilyNotifier.fixed(Right(_series.plans.first)),
        ),
        groupRecitationCollectionDetailProvider.overrideWith(
          () => GroupRecitationCollectionDetailNotifier(
            (ref, key, bind) async =>
                collection?.call(key.collectionId) ?? const Right(_collection),
          ),
        ),
        seriesListFutureProvider.overrideWith(
          () => ScreenCacheNotifier.fixed(const Left(NetworkFailure('test'))),
        ),
        userSeriesEnrollmentsProvider.overrideWith(
          () => ScreenCacheNotifier.fixed(<String>{}),
        ),
        seriesEnrollmentProvider.overrideWith(
          (ref, seriesId) => _RecordingEnrollment(seriesId, enrollments, enrollGate),
        ),
        myPlansPaginatedProvider.overrideWith((ref) => _NoMyPlans()),
        myConnectEventsProvider.overrideWith(
          (ref, filter) => _RecordingEventList(),
        ),
        groupEventInLanguageProvider.overrideWith(
          () => GroupEventInLanguageNotifier(
            (ref, key, bind) =>
                stream != null
                    ? stream()
                    : Future.value(const Left(NetworkFailure('test'))),
          ),
        ),
        groupEventStreamLanguagesProvider.overrideWith(
          (ref, eventId) => const AsyncData(<String>[]),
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
          () => AutoDisposeScreenCacheFamilyNotifier.fixed(const Right(<PlanDaysModel>[])),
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
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Taps an action-row button and waits out the push into the plan page.
Future<void> _tapAndEnter(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  // Route transition, then the day's tasks.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

PlanDetails _planDetails(WidgetTester tester) =>
    tester.widget<PlanDetails>(find.byType(PlanDetails));

void main() {
  setUp(() {
    _participation = null;
    _opened = null;
  });

  // Every kind of event: what it has, how one can follow it, and when.
  group('every kind of event has one way in:', () {
    final now = DateTime.now();
    final times = {
      'before': (now.add(const Duration(days: 1)), now.add(const Duration(days: 2))),
      'during': (
        now.subtract(const Duration(hours: 1)),
        now.add(const Duration(hours: 1)),
      ),
      'after': (
        now.subtract(const Duration(days: 3)),
        now.subtract(const Duration(days: 2)),
      ),
    };
    for (final has in ['series', 'plan', 'collection', 'stream', 'nothing']) {
      for (final format in ['offline', 'online', 'hybrid']) {
        for (final MapEntry(key: time, value: (start, end)) in times.entries) {
          for (final joined in [false, true]) {
            testWidgets('$has, $format, $time, ${joined ? 'joined' : 'new'}', (
              tester,
            ) async {
              final joins = <String>[];
              await _pumpEventPage(
                tester,
                event: GroupEvent(
                  id: _eventId,
                  groupId: 'group-1',
                  title: 'Green Tara Puja',
                  startDate: start,
                  endDate: end,
                  isJoined: joined,
                  eventFormat: format,
                  seriesId: has == 'series' ? _seriesId : null,
                  series:
                      has == 'series'
                          ? const GroupEventPracticeRef(
                            id: _seriesId,
                            name: 'Green Tara',
                          )
                          : null,
                  planId: has == 'plan' ? 'plan-1' : null,
                  plan:
                      has == 'plan'
                          ? const GroupEventPracticeRef(
                            id: 'plan-1',
                            name: 'Green Tara',
                          )
                          : null,
                  groupRecitationCollectionId:
                      has == 'collection' ? 'collection-1' : null,
                  youtube: [
                    if (has == 'stream')
                      const GroupEventLink(
                        id: 'y1',
                        type: 'youtube',
                        url: 'https://youtu.be/BNDTusn8TO8',
                        label: 'live',
                      ),
                  ],
                ),
                enrollments: [],
                joins: joins,
                stream: () => Completer<Either<Failure, GroupEvent>>().future,
              );

              // The buttons of the old flow are nowhere.
              for (final old in [
                'Join in person',
                'Join online',
                'Practice in-person',
                'Practice online',
              ]) {
                expect(find.text(old), findsNothing);
              }

              final over = time == 'after';
              final opens = has != 'nothing';
              final views = over && opens && has != 'stream';
              expect(
                find.text('Join'),
                !over && !joined ? findsOneWidget : findsNothing,
              );
              expect(
                find.text('Continue'),
                !over && joined && opens ? findsOneWidget : findsNothing,
              );
              expect(
                find.text('View'),
                views ? findsOneWidget : findsNothing,
              );
              if (over || joined && !opens) return;

              await _tapAndEnter(tester, joined ? 'Continue' : 'Join');

              expect(joins, joined ? isEmpty : [_eventId]);
              if (!joined) {
                expect(
                  _participation,
                  format == 'hybrid'
                      ? GroupEventParticipationType.offline
                      : isNull,
                );
              }
              final online = format == 'online';
              switch (has) {
                case 'series':
                  expect(_planDetails(tester).showLiveStream, online);
                  expect(_planDetails(tester).eventId, _eventId);
                case 'plan':
                  expect(find.text('The plan'), findsOneWidget);
                  final extra = _opened! as Map<String, dynamic>;
                  expect(extra['showLiveStream'], online);
                  expect(extra['eventId'], _eventId);
                case 'collection' || 'stream':
                  expect(find.text('The room'), findsOneWidget);
                  final args = _opened! as GroupEventCollectionLiveArgs;
                  expect(args.online, online);
                  expect(
                    args.navigationContext,
                    has == 'collection' ? isNotNull : isNull,
                  );
                case 'nothing':
                  // Joined, with nothing to go into.
                  expect(find.byType(GroupEventDetailScreen), findsOneWidget);
                  expect(find.text('Join'), findsNothing);
              }
              expect(tester.takeException(), isNull);
            });
          }
        }
      }
    }
  });

  group('joining', () {
    testWidgets('a hybrid event has one Join, which goes in, in person', (
      tester,
    ) async {
      final enrollments = <String>[];
      final joins = <String>[];
      await _pumpEventPage(
        tester,
        event: _event(format: 'hybrid', isJoined: false),
        enrollments: enrollments,
        joins: joins,
        stream: () => Completer<Either<Failure, GroupEvent>>().future,
      );

      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);

      await _tapAndEnter(tester, 'Join');

      expect(joins, [_eventId]);
      expect(_participation, GroupEventParticipationType.offline);
      expect(enrollments, [_seriesId]);
      expect(_planDetails(tester).showLiveStream, isFalse);
      expect(_planDetails(tester).readOnly, isFalse);
      expect(_planDetails(tester).eventId, _eventId);
      expect(_planDetails(tester).seriesId, _seriesId);
      expect(find.text('Tara of the day'), findsOneWidget);
    });

    testWidgets('the lists under the page are read again, for their Continue', (
      tester,
    ) async {
      await _pumpEventPage(
        tester,
        event: _event(format: 'hybrid', isJoined: false),
        enrollments: [],
        joins: [],
      );
      // Home, still there under the page.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(GroupEventDetailScreen)),
        listen: false,
      );
      final list = myConnectEventsProvider(ConnectEventFormatFilter.all);
      addTearDown(container.listen(list, (_, _) {}).close);
      final events = container.read(list.notifier) as _RecordingEventList;
      expect(events.refreshes, 0);

      await _tapAndEnter(tester, 'Join');

      expect(events.refreshes, 1);
    });

    testWidgets('the button holds still until the event opens', (tester) async {
      final gate = Completer<void>();
      final joins = <String>[];
      await _pumpEventPage(
        tester,
        event: _event(format: 'hybrid', isJoined: false),
        enrollments: [],
        joins: joins,
        enrollGate: gate.future,
      );

      await _tapAndEnter(tester, 'Join');

      // Joined, still on its way in: Continue does not flash by.
      expect(joins, [_eventId]);
      expect(find.byType(PlanDetails), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Continue'), findsNothing);

      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(PlanDetails), findsOneWidget);

      // Back on the event page, the button is an attendee's.
      GoRouter.of(tester.element(find.byType(PlanDetails))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Join'), findsNothing);
    });

    testWidgets('a single-format event is joined without a format', (
      tester,
    ) async {
      final joins = <String>[];
      await _pumpEventPage(
        tester,
        event: _event(format: 'offline', isJoined: false),
        enrollments: [],
        joins: joins,
      );

      await _tapAndEnter(tester, 'Join');

      expect(joins, [_eventId]);
      expect(_participation, isNull);
      expect(_planDetails(tester).showLiveStream, isFalse);
    });
  });

  testWidgets('an attendee\'s Continue enrolls in the series', (
    tester,
  ) async {
    final enrollments = <String>[];
    final joins = <String>[];
    await _pumpEventPage(
      tester,
      event: _event(format: 'offline', isJoined: true),
      enrollments: enrollments,
      joins: joins,
    );

    await _tapAndEnter(tester, 'Continue');

    expect(enrollments, [_seriesId]);
    expect(_planDetails(tester).readOnly, isFalse);
    expect(find.text('Tara of the day'), findsOneWidget);
    expect(
      tester.widget<ActivityList>(find.byType(ActivityList)).readOnly,
      isFalse,
    );
  });

  testWidgets('Continue enters as one attends, without joining again', (
    tester,
  ) async {
    final joins = <String>[];
    await _pumpEventPage(
      tester,
      event: _event(
        format: 'hybrid',
        isJoined: true,
        participation: GroupEventParticipationType.online,
      ),
      enrollments: [],
      joins: joins,
      stream: () => Completer<Either<Failure, GroupEvent>>().future,
    );

    await _tapAndEnter(tester, 'Continue');

    expect(joins, isEmpty);
    expect(_planDetails(tester).showLiveStream, isTrue);
    expect(_planDetails(tester).readOnly, isFalse);
  });

  group('an event with several chant collections', () {
    final event = GroupEvent(
      id: _eventId,
      groupId: 'group-1',
      title: 'Green Tara Puja',
      startDate: DateTime.now().add(const Duration(days: 1)),
      endDate: DateTime.now().add(const Duration(days: 2)),
      isJoined: true,
      eventFormat: 'offline',
      groupRecitationCollections: const [
        GroupEventPracticeRef(
          id: 'c1',
          name: 'Morning',
        ),
        GroupEventPracticeRef(
          id: 'c2',
          name: 'Evening',
        ),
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
    List<String> opened() => [
      for (final source
          in (_opened! as GroupEventCollectionLiveArgs)
              .navigationContext!
              .currentItem!
              .sources)
        source.textId,
    ];
    Future<void> retry(WidgetTester tester) async {
      // The message slides in before it can be tapped.
      await tester.pump(const Duration(milliseconds: 400));
      await _tapAndEnter(tester, 'Retry');
    }

    testWidgets('says when one did not load, and opens whole on Retry', (
      tester,
    ) async {
      var online = false;
      await _pumpEventPage(
        tester,
        event: event,
        enrollments: [],
        joins: [],
        collection:
            (id) =>
                id == 'c2' && !online
                    ? const Left(NetworkFailure('offline'))
                    : Right(chants(id)),
      );
      await _tapAndEnter(tester, 'Continue');
      expect(find.text('The room'), findsNothing);
      expect(find.text(missing), findsOneWidget);

      online = true;
      await retry(tester);
      expect(find.text('The room'), findsOneWidget);
      expect(find.text(missing), findsNothing);
      expect(opened(), ['text-c1', 'text-c2']);
    });

    testWidgets('one that keeps failing does not keep anyone out', (
      tester,
    ) async {
      await _pumpEventPage(
        tester,
        event: event,
        enrollments: [],
        joins: [],
        collection:
            (id) =>
                id == 'c2'
                    ? const Left(ServerFailure('broken'))
                    : Right(chants(id)),
      );
      await _tapAndEnter(tester, 'Continue');
      await retry(tester);
      expect(find.text('The room'), findsOneWidget);
      expect(opened(), ['text-c1']);
    });

    testWidgets('one that is gone is left out without a word', (tester) async {
      await _pumpEventPage(
        tester,
        event: event,
        enrollments: [],
        joins: [],
        collection:
            (id) =>
                id == 'c2'
                    ? const Left(NotFoundFailure('gone'))
                    : Right(chants(id)),
      );
      await _tapAndEnter(tester, 'Continue');
      expect(find.text('The room'), findsOneWidget);
      expect(find.text(missing), findsNothing);
      expect(opened(), ['text-c1']);
    });

    testWidgets('none loading never opens it empty', (tester) async {
      await _pumpEventPage(
        tester,
        event: event,
        enrollments: [],
        joins: [],
        collection: (_) => const Left(NetworkFailure('offline')),
      );
      await _tapAndEnter(tester, 'Continue');
      await retry(tester);
      expect(find.text('The room'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('tapped on Home or on a row', () {
    testWidgets('a joined event opens at once, and Back returns there', (
      tester,
    ) async {
      final joins = <String>[];
      await _pumpEventPage(
        tester,
        event: _event(format: 'hybrid', isJoined: true),
        enrollments: [],
        joins: joins,
        enter: true,
      );
      await _tapAndEnter(tester, 'Home');
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(PlanDetails), findsOneWidget);
      expect(joins, isEmpty);

      GoRouter.of(tester.element(find.byType(PlanDetails))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Home'), findsOneWidget);
      expect(find.byType(GroupEventDetailScreen), findsNothing);
    });

    testWidgets('an event not joined shows its page', (tester) async {
      await _pumpEventPage(
        tester,
        event: _event(format: 'hybrid', isJoined: false),
        enrollments: [],
        joins: [],
        enter: true,
      );
      await _tapAndEnter(tester, 'Home');

      expect(find.byType(PlanDetails), findsNothing);
      expect(find.text('Join'), findsOneWidget);
    });
  });

  testWidgets('a past event has one View, no Join, and shows '
      'the last day', (tester) async {
    final end = DateTime.now().subtract(const Duration(days: 1));
    final event = GroupEvent(
      id: _eventId,
      groupId: 'group-1',
      title: 'Green Tara Puja',
      startDate: end.subtract(const Duration(days: 20)),
      endDate: end,
      participantCount: 12,
      isJoined: true,
      seriesId: _seriesId,
      series: const GroupEventPracticeRef(id: _seriesId, name: 'Green Tara'),
      eventFormat: 'hybrid',
    );

    await _pumpEventPage(
      tester,
      event: event,
      enrollments: [],
      joins: [],
    );

    expect(find.text('View'), findsOneWidget);
    // Under the card that says it is over.
    expect(
      tester.getTopLeft(find.text('View')).dy,
      greaterThan(tester.getBottomLeft(find.byType(EventEndedCard)).dy),
    );
    expect(find.text('Join'), findsNothing);
    expect(find.text('Continue'), findsNothing);
    expect(find.text('12 attended'), findsOneWidget);
    expect(find.text('This event has ended'), findsOneWidget);
    expect(
      find.text(DateFormat('d MMM y', 'en').format(end)),
      findsOneWidget,
    );

    await tester.tap(find.text('12 attended'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(GroupEventParticipantsDrawer), findsOneWidget);
    expect(find.text('12 attended'), findsNWidgets(2));
    expect(find.text('12 participants'), findsNothing);
  });

  group('View on a past event', () {
    final end = DateTime.now().subtract(const Duration(days: 1));
    GroupEvent past({bool series = false, bool collection = false}) =>
        GroupEvent(
          id: _eventId,
          groupId: 'group-1',
          title: 'Green Tara Puja',
          startDate: end.subtract(const Duration(days: 20)),
          endDate: end,
          eventFormat: 'hybrid',
          seriesId: series ? _seriesId : null,
          planId: series || collection ? null : 'plan-1',
          series:
              series
                  ? const GroupEventPracticeRef(
                    id: _seriesId,
                    name: 'Green Tara',
                  )
                  : null,
          plan:
              series || collection
                  ? null
                  : const GroupEventPracticeRef(
                    id: 'plan-1',
                    name: 'Green Tara',
                  ),
          groupRecitationCollectionId: collection ? 'collection-1' : null,
        );

    testWidgets('opens the first day with a recording, joining nothing', (
      tester,
    ) async {
      final enrollments = <String>[];
      final joins = <String>[];
      await _pumpEventPage(
        tester,
        event: past(series: true),
        enrollments: enrollments,
        joins: joins,
        recorded: {2, 3},
      );
      await _tapAndEnter(tester, 'View');
      expect(_planDetails(tester).selectedDay, 2);
      expect(_planDetails(tester).showLiveStream, isTrue);
      expect(_planDetails(tester).readOnly, isTrue);
      expect(enrollments, isEmpty);
      expect(joins, isEmpty);
    });

    testWidgets('opens on another language\'s when its own has none', (
      tester,
    ) async {
      await _pumpEventPage(
        tester,
        event: past(series: true),
        enrollments: [],
        joins: [],
        recordedInChinese: {6},
      );
      await _tapAndEnter(tester, 'View');
      expect(_planDetails(tester).selectedDay, 6);
      expect(_planDetails(tester).showLiveStream, isTrue);
    });

    testWidgets('can be left while it looks for the recordings', (
      tester,
    ) async {
      final gate = Completer<void>();
      await _pumpEventPage(
        tester,
        event: past(series: true),
        enrollments: [],
        joins: [],
        recordedInChinese: {6},
        daysGate: gate.future,
      );
      await _tapAndEnter(tester, 'View');
      expect(find.byType(PlanDetails), findsNothing);

      await tester.pumpWidget(const SizedBox());
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });

    testWidgets('opens day 1 on the text when nothing was recorded', (
      tester,
    ) async {
      await _pumpEventPage(
        tester,
        event: past(series: true),
        enrollments: [],
        joins: [],
      );
      await _tapAndEnter(tester, 'View');
      expect(_planDetails(tester).selectedDay, 1);
      expect(_planDetails(tester).showLiveStream, isFalse);
    });

    testWidgets('does the same for a plan without a series', (tester) async {
      await _pumpEventPage(
        tester,
        event: past(),
        enrollments: [],
        joins: [],
        recorded: {5},
      );
      await _tapAndEnter(tester, 'View');
      final extra = _opened! as Map<String, dynamic>;
      expect(extra['selectedDay'], 5);
      expect(extra['showLiveStream'], isTrue);
      expect(extra['readOnly'], isTrue);
    });

    testWidgets('opens the chants of an event without a plan', (tester) async {
      await _pumpEventPage(
        tester,
        event: past(collection: true),
        enrollments: [],
        joins: [],
      );
      await _tapAndEnter(tester, 'View');
      final args = _opened! as GroupEventCollectionLiveArgs;
      expect(args.readOnly, isTrue);
      expect(args.online, isFalse);
    });
  });
}
