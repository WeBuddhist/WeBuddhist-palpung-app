import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/features/mala/presentation/utils/mala_analytics.dart';
import 'package:flutter_pecha/features/plans/data/models/plans_model.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_plans_model.dart';
import 'package:flutter_pecha/features/plans/domain/entities/plan.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plans_providers.dart';
import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';
import 'package:flutter_pecha/features/practice/data/utils/routine_item_display.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/practice_analytics.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/timer/domain/entities/preset_timer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final _logger = AppLogger('RoutineItemOpener');

/// Opens one item of a routine session, the same way from My Practices, the
/// Practice tab and Today's practice on Home.
class RoutineItemOpener {
  const RoutineItemOpener(
    this.context,
    this.ref, {
    required this.item,
    required this.blockIndex,
    required this.blockTime,
  });

  final BuildContext context;
  final WidgetRef ref;
  final RoutineItem item;

  /// Where the session sits in the routine, for analytics.
  final int blockIndex;
  final TimeOfDay blockTime;

  /// Opens the item's own screen.
  Future<void> open() async {
    switch (item.type) {
      case RoutineItemType.recitation:
        context.push(
          '/reader/${item.id}',
          extra: NavigationContext(source: NavigationSource.routine),
        );
      case RoutineItemType.plan:
        if (!await _openPlanDetails(planId: item.id)) return;
      case RoutineItemType.series:
        if (!context.mounted) return;
        context.pushNamed(
          'home-series-detail',
          pathParameters: {'id': item.id},
        );
      case RoutineItemType.timer:
        if (!_navigateToTimer()) return;
      case RoutineItemType.accumulator:
        context.push(
          '/mala',
          extra: {'presetId': item.id, 'source': MalaOpenSource.routine},
        );
      case RoutineItemType.groupAccumulator:
        context.pushNamed(
          'home-group-accumulator',
          pathParameters: {'accumulatorId': item.id},
        );
      case RoutineItemType.groupRecitationCollection:
        context.pushNamed(
          'recitation-collection',
          pathParameters: {'collectionId': item.id},
          extra: {'title': item.title},
        );
      case RoutineItemType.myRecitationCollection:
        context.pushNamed(
          'my-recitation-collection',
          pathParameters: {'collectionId': item.id},
          extra: {'title': item.title},
        );
      case RoutineItemType.unknown:
        // Written by a newer app version — nothing here knows how to open it.
        return;
    }
    if (!context.mounted) return;
    _trackItemOpened();
  }

  /// Opens the plan a series item is at now.
  Future<void> openCurrentPlan() async {
    final planId = item.currentPlanId;
    if (planId == null || planId.isEmpty) return;
    if (await _openPlanDetails(planId: planId)) {
      if (!context.mounted) return;
      _trackItemOpened();
    }
  }

  /// Fired once the item's screen has been pushed.
  void _trackItemOpened() {
    ref
        .read(practiceAnalyticsProvider)
        .routineItemOpened(
          item: item,
          blockIndex: blockIndex,
          blockTime: blockTime,
        );
  }

  /// Returns false when the item has no duration and nothing was opened.
  bool _navigateToTimer() {
    final durationMs = item.durationMs;
    if (durationMs == null || durationMs <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.notFound)));
      return false;
    }

    final name = routineItemDisplayTitle(item, context.l10n);
    context.push(
      '/home/timers/active',
      extra: routineTimerFor(item, name: name, durationMs: durationMs),
    );
    return true;
  }

  /// Opens plan details for [planId]. For PLAN sessions that id is
  /// `source_id` from GET /users/me/routine. Does not search My Plans.
  Future<bool> _openPlanDetails({required String planId}) async {
    final catalogEither = await ref.read(planByIdFutureProvider(planId).future);
    final catalogPlan = catalogEither.fold((_) => null, (plan) => plan);
    if (catalogPlan == null) {
      _logger.warning('[ENROLL-NAV] plan $planId not found');
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.notFound)));
      }
      return false;
    }
    if (!context.mounted) return false;
    final userPlan = _userPlanFromCatalogPlan(catalogPlan, item);
    final startDate = item.startDate ?? item.enrolledAt ?? userPlan.startedAt;
    final daysSinceEnrollment =
        DateTime.now().difference(DateUtils.dateOnly(startDate)).inDays;
    final selectedDay = (daysSinceEnrollment + 1).clamp(1, userPlan.totalDays);
    _logger.info(
      '[ENROLL-NAV] open plan ${userPlan.id} selectedDay=$selectedDay/${userPlan.totalDays}',
    );
    context.push(
      '/practice/details',
      extra: {
        'plan': userPlan,
        'selectedDay': selectedDay,
        'startDate': startDate,
        if (item.type == RoutineItemType.series) 'seriesId': item.id,
      },
    );
    return true;
  }
}

/// The timer a routine timer item plays. A linked item plays its saved timer
/// (sound, bells, and the id stops are reported against). A bare duration has
/// no saved timer, so it gets an empty id and its stop is not reported.
PresetTimer routineTimerFor(
  RoutineItem? item, {
  required String name,
  required int durationMs,
}) {
  final linked = item?.timer;
  if (linked != null && linked.id.isNotEmpty) {
    final timer = linked.toEntity();
    return PresetTimer(
      id: timer.id,
      name: name,
      durationMs: durationMs,
      userId: timer.userId,
      groupId: timer.groupId,
      type: timer.type,
      description: timer.description,
      ambientSoundId: timer.ambientSoundId,
      bellAtStart: timer.bellAtStart,
      bellAtEnd: timer.bellAtEnd,
      parentPresetId: timer.parentPresetId,
      createdAt: timer.createdAt,
      updatedAt: timer.updatedAt,
    );
  }
  return PresetTimer(id: '', name: name, durationMs: durationMs);
}

UserPlansModel _userPlanFromCatalogPlan(Plan plan, RoutineItem item) {
  return UserPlansModel(
    id: plan.id,
    title: plan.title,
    description: plan.description,
    language: plan.language,
    difficultyLevel: plan.difficulty.name,
    image:
        plan.coverImage != null
            ? ImageModel.fromResponsiveImage(plan.coverImage!)
            : null,
    startedAt:
        item.enrolledAt ?? item.startDate ?? plan.startDate ?? DateTime.now(),
    totalDays: plan.totalDays,
    tags: null,
    startDate: item.startDate ?? plan.startDate,
  );
}
