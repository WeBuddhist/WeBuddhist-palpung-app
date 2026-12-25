import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/home/domain/usecases/enroll_in_series_usecase.dart';
import 'package:flutter_pecha/features/home/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_plans_model.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/community_home/domain/simple_practice.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

final _logger = AppLogger('SimplePractice');

/// The space whose practice leads Home.
final simpleSpaceIdProvider = Provider<String>((ref) => Brand.spaceId);

/// Now, so tests can pick the day.
final simpleClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// The day the practices were last sorted for. The app is often left open
/// overnight, so the section on Home moves this on.
final simpleTodayProvider = StateProvider<DateTime>(
  (ref) => DateUtils.dateOnly(ref.read(simpleClockProvider)()),
);

/// The most the backend returns in one page of plans.
const _page = 50;

/// The community's plans, today's first. Joins the member to any they are
/// not in yet: there is nothing for them to choose. Only for members: a
/// private space answers 404 to anyone else. Kept while the app is open, so
/// coming back to Home does not load it again.
final simplePracticesProvider = FutureProvider<List<SimplePractice>>((
  ref,
) async {
  // Again for whoever signs in next.
  ref.watch(authProvider.select((s) => s.isLoggedIn));
  ref.watch(simpleTodayProvider);
  final language = ref.watch(contentLanguageProvider);
  final clock = ref.watch(simpleClockProvider);
  final spaceId = ref.watch(simpleSpaceIdProvider);
  final practices = await _spacePractices(ref, spaceId, language);

  final found = <SimplePractice>[];
  Object? problem;
  // One after another: each may join the member to a plan first.
  for (final practice in practices) {
    try {
      final plans = switch (practice.type) {
        GroupPracticeType.series => await _seriesPlans(
          ref,
          practice.series!.id,
          spaceId,
          language,
        ),
        GroupPracticeType.plan => [
          await _plan(ref, practice.plan!.id, language),
        ],
        _ => const <UserPlansModel>[],
      };
      final ordered = inOrderOfUse(plans.map(SimplePractice.fromPlan), clock());
      // A series is one card: the plan of it that is on now.
      if (ordered.isNotEmpty) found.add(ordered.first);
    } catch (e) {
      _logger.warning('Could not open a practice: $e');
      problem = e;
    }
  }
  // One that fails must not hide the others.
  if (found.isEmpty && problem != null) throw problem;
  final seen = <String>{};
  return inOrderOfUse(found.where((p) => seen.add(p.planId)), clock());
});

T _orThrow<T>(Either<Failure, T> result) =>
    result.fold((failure) => throw failure, (value) => value);

/// The space's plans in [language], or in another of the brand's languages
/// when it has none in that one.
Future<List<GroupPractice>> _spacePractices(
  Ref ref,
  String spaceId,
  String language,
) async {
  final repository = ref.read(groupProfileRepositoryProvider);
  final languages = {
    language,
    for (final code in Brand.languagesSetting.split(','))
      if (code.trim().isNotEmpty) code.trim(),
  };
  for (final code in languages) {
    final page = _orThrow(
      await repository.getGroupPractices(
        spaceId,
        language: code,
        skip: 0,
        limit: _page,
        types: const [GroupPracticeType.series, GroupPracticeType.plan],
      ),
    );
    final usable = [
      for (final p in page.practices)
        if (p.series != null || p.plan != null) p,
    ];
    if (usable.isNotEmpty) return usable;
  }
  return const [];
}

/// The member's plans, new from the backend, else the copy on this phone.
Future<List<UserPlansModel>> _userPlans(
  Ref ref,
  String language, {
  String? seriesId,
}) async {
  final repository = ref.read(userPlansDomainRepositoryProvider);
  final fresh = await repository.refreshUserPlans(
    language: language,
    skip: 0,
    limit: _page,
    seriesId: seriesId,
  );
  if (fresh.isRight()) return _orThrow(fresh).userPlans;
  return _orThrow(
    await repository.getUserPlans(
      language: language,
      skip: 0,
      limit: _page,
      seriesId: seriesId,
    ),
  ).userPlans;
}

Future<List<UserPlansModel>> _seriesPlans(
  Ref ref,
  String seriesId,
  String spaceId,
  String language,
) async {
  final joined = await _userPlans(ref, language, seriesId: seriesId);
  if (joined.isNotEmpty) return joined;
  _orThrow(
    await ref.read(enrollInSeriesUseCaseProvider)(
      EnrollInSeriesParams(seriesId: seriesId, groupId: spaceId),
    ),
  );
  return _userPlans(ref, language, seriesId: seriesId);
}

Future<UserPlansModel> _plan(Ref ref, String planId, String language) async {
  UserPlansModel? of(List<UserPlansModel> plans) =>
      plans.where((p) => p.id == planId).firstOrNull;
  final joined = of(await _userPlans(ref, language));
  if (joined != null) return joined;
  _orThrow(
    await ref.read(userPlansDomainRepositoryProvider).subscribeToPlan(planId),
  );
  final now = of(await _userPlans(ref, language));
  if (now == null) throw const NotFoundFailure('Plan not found after joining');
  return now;
}
