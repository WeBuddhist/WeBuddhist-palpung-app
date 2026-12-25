import 'package:flutter_pecha/features/plans/data/models/user/user_plans_model.dart';
import 'package:flutter_pecha/features/plans/data/utils/plan_utils.dart';
import 'package:flutter_pecha/shared/domain/value_objects/responsive_image.dart';

/// A plan of the community as the simple screen shows it.
class SimplePractice {
  const SimplePractice({
    required this.planId,
    required this.title,
    required this.startDate,
    required this.totalDays,
    this.cover,
  });

  SimplePractice.fromPlan(UserPlansModel plan)
    : this(
        planId: plan.id,
        title: plan.title,
        startDate: plan.effectiveStartDate,
        totalDays: plan.totalDays,
        cover: plan.coverImage,
      );

  final String planId;
  final String title;
  final DateTime startDate;
  final int totalDays;
  final ResponsiveImage? cover;

  bool isBeforeStart(DateTime now) => PlanUtils.daysBetween(startDate, now) < 0;

  bool isOver(DateTime now) =>
      PlanUtils.daysBetween(startDate, now) >= totalDays;

  bool isRunning(DateTime now) => !isBeforeStart(now) && !isOver(now);

  /// Today's day, from 1. The last day once the plan is over, and 0 before
  /// it starts.
  int dayOn(DateTime now) =>
      isBeforeStart(now)
          ? 0
          : (PlanUtils.daysBetween(startDate, now) + 1).clamp(1, totalDays);
}

/// What to show first: running plans, the newest first, then those still to
/// start, the soonest first, then those that are over, the latest first.
List<SimplePractice> inOrderOfUse(
  Iterable<SimplePractice> practices,
  DateTime now,
) {
  int rank(SimplePractice p) =>
      p.isRunning(now)
          ? 0
          : p.isBeforeStart(now)
          ? 1
          : 2;
  return practices.where((p) => p.totalDays > 0).toList()..sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final byDate = a.startDate.compareTo(b.startDate);
    return rank(a) == 1 ? byDate : -byDate;
  });
}
