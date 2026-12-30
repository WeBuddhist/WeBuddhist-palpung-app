import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/analytics/analytics_service.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_accumulator.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_post_permission.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_accumulator_repository.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_accumulator_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_post_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_view.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;
import 'package:go_router/go_router.dart';

import '../../../../reader/fakes/fake_local_storage.dart';

class RecordingAnalytics implements AnalyticsService {
  final events = <String>[];

  @override
  Future<void> track(String event, {Map<String, Object?>? properties}) async =>
      events.add(event);

  @override
  Future<void> setSuperProperties(Map<String, Object?> properties) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Participants in pages of [limit], or [failure] while it is set.
class FakeEventRepository extends Fake
    implements GroupProfileRepositoryInterface {
  FakeEventRepository({this.people = const []});

  List<GroupEventParticipant> people;
  Failure? failure;
  Failure? leaveFailure;
  final left = <String>[];
  final skips = <int>[];

  @override
  GroupEventParticipantsPage? readStoredGroupEventParticipants(
    String eventId,
  ) => null;

  @override
  Future<Either<Failure, GroupEventParticipantsPage>> getGroupEventParticipants(
    String eventId, {
    required int skip,
    required int limit,
  }) async {
    skips.add(skip);
    final failed = failure;
    if (failed != null) return Left(failed);
    return Right(
      GroupEventParticipantsPage(
        participants: people.skip(skip).take(limit).toList(),
        skip: skip,
        limit: limit,
        total: people.length,
      ),
    );
  }

  @override
  Future<Either<Failure, void>> leaveGroupEvent(String eventId) async {
    final failed = leaveFailure;
    if (failed != null) return Left(failed);
    left.add(eventId);
    return const Right(null);
  }
}

/// An accumulator nobody has added to.
class _Accumulators extends Fake implements GroupAccumulatorRepositoryInterface {
  @override
  GroupAccumulatorMembersPage? readStoredGroupAccumulatorMembers(
    String accumulatorId, {
    required GroupAccumulatorMemberSort sortBy,
  }) => null;

  @override
  Future<Either<Failure, GroupAccumulatorMembersPage>>
  getGroupAccumulatorMembers(
    String accumulatorId, {
    required int skip,
    required int limit,
    required GroupAccumulatorMemberSort sortBy,
  }) async => const Right(
    GroupAccumulatorMembersPage(
      members: [],
      memberCount: 0,
      total: 0,
      skip: 0,
      limit: 20,
    ),
  );
}

GroupEventParticipant person(int index, [GroupEventParticipationType? type]) =>
    GroupEventParticipant(
      userId: 'u$index',
      userDisplayName: 'Person $index',
      username: 'person$index',
      participationType: type,
    );

const accumulatorDetail = GroupAccumulatorDetail(
  id: 'acc-1',
  presetAccumulatorId: '',
  groupId: 'g1',
  title: 'Tara mantra',
  targetCount: 10000,
  totalCount: 1234,
);

/// Pumps the info over a page: in its sheet, or as the page's own body.
Future<void> pumpEventInfo(
  WidgetTester tester, {
  required GroupEvent event,
  FakeEventRepository? repository,
  RecordingAnalytics? analytics,
  EventLastView? lastView,
  bool sheet = true,
  bool known = true,
  bool admin = false,
  AuthState auth = const AuthState(isLoggedIn: true),
  Either<Failure, GroupEvent> Function()? detail,
  List<EventReplay> replays = const [],
  EventReplay? selectedReplay,
  ValueChanged<EventReplay>? onReplay,
  VoidCallback? onLeft,
  Widget? header,
  Locale locale = const Locale('en'),
  ThemeData? theme,
  double width = 390,
  double textScale = 1,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final storage = FakeLocalStorage();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder:
            (context, _) => Scaffold(
              body:
                  sheet
                      ? TextButton(
                        onPressed:
                            () => showEventInfoSheet(
                              context,
                              eventId: event.id,
                              event: known ? event : null,
                              replays: ValueNotifier((
                                all: replays,
                                selected: selectedReplay,
                              )),
                              onReplay: onReplay,
                              onLeft: onLeft,
                            ),
                        child: const Text('Open info'),
                      )
                      : EventInfoView(
                        eventId: event.id,
                        event: known ? event : null,
                        header: header,
                        onLeft: onLeft,
                      ),
            ),
      ),
      GoRoute(
        path: '/home/group/:id',
        builder: (_, state) => Text('Space ${state.pathParameters['id']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsServiceProvider.overrideWithValue(
          analytics ?? RecordingAnalytics(),
        ),
        authProvider.overrideWith((ref) => _Auth(auth)),
        localStorageServiceProvider.overrideWithValue(storage),
        eventLastViewProvider.overrideWithValue(
          lastView ?? EventLastView(storage),
        ),
        groupProfileRepositoryProvider.overrideWithValue(
          repository ?? FakeEventRepository(),
        ),
        groupEventDetailProvider.overrideWith(
          () => GroupEventDetailNotifier(
            (ref, id, bind) => Future.value(detail?.call() ?? Right(event)),
          ),
        ),
        groupProfileProvider.overrideWith(
          () => GroupProfileNotifier(
            (ref, id, bind) => Future<Either<Failure, GroupProfile>>.value(
              const Left(UnknownFailure('no space')),
            ),
          ),
        ),
        groupMyPermissionProvider.overrideWith(
          () => GroupMyPermissionNotifier(
            (ref, id, bind) => Future.value(
              GroupPostPermission(groupId: id, role: admin ? 'ADMIN' : null),
            ),
          ),
        ),
        groupAccumulatorRepositoryProvider.overrideWithValue(_Accumulators()),
        groupAccumulatorDetailProvider.overrideWith(
          () => GroupAccumulatorDetailNotifier(
            (ref, id, bind) => Future.value(const Right(accumulatorDetail)),
          ),
        ),
        ...overrides,
      ],
      child: MaterialApp.router(
        locale: locale,
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
        routerConfig: router,
      ),
    ),
  );
  if (sheet) await tester.tap(find.text('Open info'));
  await settleInfo(tester);
}

/// Loaders and skeletons never settle.
Future<void> settleInfo(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
