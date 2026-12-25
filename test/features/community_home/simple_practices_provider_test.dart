import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/home/domain/usecases/enroll_in_series_usecase.dart';
import 'package:flutter_pecha/features/home/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/plans/data/models/response/user_plan_list_response_model.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_plans_model.dart';
import 'package:flutter_pecha/features/plans/domain/repositories/user_plans_repository.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/community_home/presentation/simple_practice_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import '../reader/fakes/fake_local_storage.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(const AuthState(isLoggedIn: true, isLoading: false));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Groups implements GroupProfileRepositoryInterface {
  Map<String, List<GroupPractice>> byLanguage = {};
  Failure? failure;

  @override
  Future<Either<Failure, GroupPracticesPage>> getGroupPractices(
    String groupId, {
    required String language,
    required int skip,
    required int limit,
    List<GroupPracticeType>? types,
  }) async {
    if (failure case final failure?) return Left(failure);
    final list = byLanguage[language] ?? const [];
    return Right(
      GroupPracticesPage(
        practices: list,
        total: list.length,
        skip: 0,
        limit: limit,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Plans implements UserPlansRepositoryInterface {
  final Set<String> joined = {};
  final List<String> joins = [];
  Set<String> refused = {};
  Map<String, String> seriesOf = {};

  @override
  Future<Either<Failure, UserPlanListResponseModel>> refreshUserPlans({
    required String language,
    int? skip,
    int? limit,
    String? seriesId,
  }) async {
    // The backend refuses more than 50.
    expect(limit, lessThanOrEqualTo(50));
    final plans = [
      for (final id in joined)
        if (seriesId == null || seriesOf[id] == seriesId)
          UserPlansModel(
            id: id,
            title: id,
            description: '',
            language: language,
            difficultyLevel: null,
            startedAt: DateTime(2026, 5, 1),
            startDate: DateTime(2026, 5, int.parse(id.split('-').last)),
            totalDays: 5,
            tags: null,
          ),
    ];
    return Right(
      UserPlanListResponseModel(
        userPlans: plans,
        total: plans.length,
        skip: 0,
        limit: 50,
      ),
    );
  }

  @override
  Future<Either<Failure, bool>> subscribeToPlan(String planId) async {
    if (refused.contains(planId)) return const Left(ServerFailure('refused'));
    joins.add(planId);
    joined.add(planId);
    return const Right(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GroupPractice _plan(String id) => GroupPractice(
  type: GroupPracticeType.plan,
  plan: GroupPracticePlan(
    id: id,
    title: id,
    description: '',
    language: 'bo',
    totalDays: 5,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Groups groups;
  late _Plans plans;
  late List<EnrollInSeriesParams> seriesJoins;
  late ProviderContainer container;

  setUp(() {
    groups = _Groups();
    plans = _Plans();
    seriesJoins = [];
    container = ProviderContainer(
      overrides: [
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        authProvider.overrideWith((ref) => _Auth()),
        contentLanguageProvider.overrideWith(
          (ref) => ContentLanguageNotifier(
            localStorageService: ref.read(localStorageServiceProvider),
          ),
        ),
        simpleSpaceIdProvider.overrideWithValue('space'),
        simpleClockProvider.overrideWithValue(() => DateTime(2026, 5, 12)),
        groupProfileRepositoryProvider.overrideWithValue(groups),
        userPlansDomainRepositoryProvider.overrideWithValue(plans),
        enrollInSeriesUseCaseProvider.overrideWithValue(
          EnrollInSeriesUseCase((seriesId, {groupId}) async {
            seriesJoins.add(
              EnrollInSeriesParams(seriesId: seriesId, groupId: groupId),
            );
            plans.joined.addAll(
              plans.seriesOf.keys.where((k) => plans.seriesOf[k] == seriesId),
            );
            return const Right(unit);
          }),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<List<String>> load() async {
    container.listen(simplePracticesProvider, (_, _) {}, onError: (_, _) {});
    return [
      for (final p in await container.read(simplePracticesProvider.future))
        p.planId,
    ];
  }

  test('joins a plan the first time, and only then', () async {
    groups.byLanguage = {
      'en': [_plan('plan-10')],
    };
    expect(await load(), ['plan-10']);
    container.invalidate(simplePracticesProvider);
    expect(await load(), ['plan-10']);
    expect(plans.joins, ['plan-10']);
  });

  test('a series is one card: the plan of it that is on', () async {
    groups.byLanguage = {
      'en': [
        const GroupPractice(
          type: GroupPracticeType.series,
          series: GroupProfileSeries(id: 'series', title: 'Series'),
        ),
      ],
    };
    plans.seriesOf = {'a-1': 'series', 'b-11': 'series', 'c-20': 'series'};

    expect(await load(), ['b-11']);
    expect(seriesJoins.single.seriesId, 'series');
    expect(seriesJoins.single.groupId, 'space');
  });

  test('one that cannot be opened does not hide the others', () async {
    groups.byLanguage = {
      'en': [_plan('bad-9'), _plan('good-10')],
    };
    plans.refused = {'bad-9'};
    expect(await load(), ['good-10']);
  });

  test(
    'says so when none can be opened, or the space cannot be read',
    () async {
      groups.byLanguage = {
        'en': [_plan('bad-9')],
      };
      plans.refused = {'bad-9'};
      await expectLater(load(), throwsA(isA<ServerFailure>()));

      groups.failure = const NetworkFailure('offline');
      container.invalidate(simplePracticesProvider);
      await expectLater(load(), throwsA(isA<NetworkFailure>()));
    },
  );

  test('falls back to another language of the app', () async {
    groups.byLanguage = {
      'bo': [_plan('tibetan-10')],
    };
    expect(await load(), ['tibetan-10']);
  });

  test('a space with nothing in it is empty, not an error', () async {
    expect(await load(), isEmpty);
  });
}
