import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_accumulator_practice_launcher.dart';
import 'package:flutter_pecha/features/plans/data/models/response/user_plan_day_detail_response.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_tasks_dto.dart';
import 'package:flutter_pecha/features/plans/domain/subtask_navigation.dart';
import 'package:flutter_pecha/features/plans/domain/usecases/user_plans_usecases.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/use_case_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/plan_group_collections.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_navigator.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_subtask_completion.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_timer_row.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The tasks of a day that open something, in order.
List<UserTasksDto> openableTasks(List<UserTasksDto> tasks) =>
    tasks.where(PlanSubtaskNavigation.isUserTaskNavigable).toList()
      ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

/// Opens the first thing not done yet on [day], playing at once, as "Start
/// reading" does on a plan's own page. A finished day starts over. Completes
/// when the person is back.
Future<void> startPracticeDay(
  BuildContext context,
  WidgetRef ref, {
  required String planId,
  required UserPlanDayDetailResponse day,
}) async {
  final tasks = openableTasks(day.tasks);
  if (tasks.isEmpty) return;
  final next = tasks.where((t) => !t.isCompleted).firstOrNull ?? tasks.first;
  final completion = ref.read(planSubtaskCompletionProvider);

  final accumulatorId = PlanSubtaskNavigation.groupAccumulationIdForUserTask(
    next,
  );
  if (accumulatorId != null) {
    final completeTask = ref.read(completeTaskUseCaseProvider);
    final practiced = await openGroupAccumulatorPractice(
      context,
      ref,
      accumulatorId: accumulatorId,
      taskIsLive: next.settings?.isLive ?? false,
    );
    if (practiced && !next.isCompleted) {
      await completeTask(CompleteTaskParams(taskId: next.id));
    }
    completion.refreshPlanDay(planId, day.dayNumber);
    return;
  }

  final timer = PlanSubtaskNavigation.timerToStartForUserTask(next);
  if (timer != null) {
    await runPlanTimer(
      context,
      task: next,
      timer: timer,
      completion: completion,
      planId: planId,
      dayNumber: day.dayNumber,
    );
    completion.refreshPlanDay(planId, day.dayNumber);
    return;
  }

  final collections = await loadPlanGroupCollectionsToOpen(
    ref,
    PlanSubtaskNavigation.groupCollectionIdsForUserTasks(tasks),
  );
  if (collections == null || !context.mounted) return;
  final items = PlanSubtaskNavigation.fromUserTasks(
    tasks,
    collections: collections,
  );
  if (items.isEmpty) return;
  final open = items.indexWhere((item) => !item.isCompleted);
  final index = open < 0 ? 0 : open;
  await PlanNavigator.push<void>(
    context,
    items[index],
    NavigationContext(
      source: NavigationSource.plan,
      planId: planId,
      dayNumber: day.dayNumber,
      targetSegmentId: items[index].firstSegmentId,
      planTextItems: items,
      currentTextIndex: index,
      dayAudioUrl: day.audioUrl,
      autoPlay: true,
    ),
  );
  completion.refreshPlanDay(planId, day.dayNumber);
}
