import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/utils/tibetan_numerals.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/plan_progress_bar.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/features/plans/data/models/response/user_plan_day_detail_response.dart';
import 'package:flutter_pecha/features/plans/data/utils/plan_date_format.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plan_days_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_pecha/features/community_home/domain/simple_practice.dart';
import 'package:flutter_pecha/features/community_home/presentation/simple_practice_providers.dart';
import 'package:flutter_pecha/features/community_home/presentation/simple_widgets.dart';
import 'package:flutter_pecha/features/community_home/presentation/start_practice.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The community's other practices, one row each.
class MorePracticesScreen extends StatelessWidget {
  const MorePracticesScreen({super.key, required this.practices});

  final List<SimplePractice> practices;

  @override
  Widget build(BuildContext context) => SimplePage(
    title: context.l10n.simple_practice_more,
    children: [
      SimpleRowsCard(
        rows: [
          for (final practice in practices)
            SimpleRow(
              label: practice.title,
              onTap: () => pushPage(context, _PracticeScreen(practice)),
            ),
        ],
      ),
    ],
  );
}

Future<void> pushPage(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

/// [value] in the digits of the app's language.
String _number(BuildContext context, int value) =>
    Localizations.localeOf(context).languageCode == 'bo'
        ? toTibetanDigits(value)
        : '$value';

/// Says the practice did not load, with a button to try again.
class PracticeRetry extends StatelessWidget {
  const PracticeRetry({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SimpleProblem(context.l10n.simple_practice_load_failed),
      const SizedBox(height: 24),
      SimpleButton(
        label: context.l10n.retry,
        icon: AppAssets.arrowsClockwise,
        onPressed: onRetry,
      ),
    ],
  );
}

/// A practice's title and what there is to do in it today.
class PracticeToday extends ConsumerWidget {
  const PracticeToday({super.key, required this.practice});

  final SimplePractice practice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final now = ref.watch(simpleClockProvider)();
    final running = practice.isRunning(now);
    final today = practice.dayOn(now);
    // Once the plan is over every day is an earlier one.
    final lastEarlier = running ? today - 1 : today;
    final cover = practice.cover;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SimpleCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (cover != null && !cover.isEmpty)
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ResponsiveCoverImage(image: cover),
                ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(practice.title, style: SimpleText.title(context)),
                    const SizedBox(height: 12),
                    if (running)
                      PracticeDay(practice: practice, day: today)
                    else
                      Text(
                        practice.isBeforeStart(now)
                            ? l10n.simple_practice_starts_on(
                              PlanDateFormat.formatDate(practice.startDate),
                            )
                            : l10n.simple_practice_over,
                        style: SimpleText.secondary(context),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (lastEarlier > 0) ...[
          const SizedBox(height: 12),
          SimpleRowsCard(
            rows: [
              SimpleRow(
                label: l10n.simple_practice_earlier,
                icon: AppAssets.clockCounterClockwise,
                onTap:
                    () => pushPage(
                      context,
                      EarlierDaysScreen(
                        practice: practice,
                        lastDay: lastEarlier,
                      ),
                    ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// One day of a practice, with the button that starts it.
class PracticeDay extends ConsumerStatefulWidget {
  const PracticeDay({super.key, required this.practice, required this.day});

  final SimplePractice practice;
  final int day;

  @override
  ConsumerState<PracticeDay> createState() => _PracticeDayState();
}

class _PracticeDayState extends ConsumerState<PracticeDay> {
  bool _starting = false;

  Future<void> _start(UserPlanDayDetailResponse content) async {
    if (_starting) return;
    setState(() => _starting = true);
    // The button frees itself soon after: the practice covers it by then,
    // and it is ready when the person comes back.
    unawaited(
      Future<void>.delayed(const Duration(seconds: 1), () {
        if (mounted) setState(() => _starting = false);
      }),
    );
    await startPracticeDay(
      context,
      ref,
      planId: widget.practice.planId,
      day: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = userPlanDayContentFutureProvider(
      PlanDaysParams(planId: widget.practice.planId, dayNumber: widget.day),
    );
    final content = ref.watch(provider);
    final day = content.valueOrNull?.toNullable();
    final failed =
        day == null &&
        !content.isLoading &&
        (content.hasError || (content.valueOrNull?.isLeft() ?? false));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.simple_practice_day(
            _number(context, widget.day),
            _number(context, widget.practice.totalDays),
          ),
          style: SimpleText.secondary(context),
        ),
        const SizedBox(height: 12),
        PlanProgressBar(
          value: widget.day / widget.practice.totalDays,
          height: 8,
        ),
        const SizedBox(height: 24),
        if (failed)
          PracticeRetry(onRetry: () => ref.invalidate(provider))
        else if (day == null)
          const SizedBox(
            height: 112,
            child: Center(child: CircularProgressIndicator()),
          )
        else
          ..._ready(context, day),
      ],
    );
  }

  List<Widget> _ready(BuildContext context, UserPlanDayDetailResponse day) {
    final l10n = context.l10n;
    Widget line(String text) => Text(text, style: SimpleText.heading(context));
    if (day.lock.isClosedByAuthor()) {
      return [line(l10n.simple_practice_locked)];
    }
    final tasks = openableTasks(day.tasks);
    if (tasks.isEmpty) return [line(l10n.simple_practice_nothing)];
    final done = day.isCompleted || tasks.every((t) => t.isCompleted);
    final begun = tasks.any(
      (t) => t.isCompleted || t.subTasks.any((s) => s.isCompleted),
    );
    return [
      if (done) ...[
        Row(
          children: [
            Icon(
              AppAssets.checkCircleFill,
              size: 36,
              color:
                  Theme.of(context).brightness == Brightness.dark
                      ? AppColors.successDark
                      : AppColors.success,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.simple_practice_done,
                style: SimpleText.heading(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
      ],
      SimpleButton(
        label:
            done
                ? l10n.simple_practice_again
                : begun
                ? l10n.simple_practice_continue
                : l10n.simple_practice_start,
        icon: done ? AppAssets.repeat : AppAssets.play,
        height: done ? SimplePage.buttonHeight : 88,
        primary: !done,
        busy: _starting,
        onPressed: () => _start(day),
      ),
    ];
  }
}

class _PracticeScreen extends StatelessWidget {
  const _PracticeScreen(this.practice);

  final SimplePractice practice;

  @override
  Widget build(BuildContext context) => SimplePage(
    title: context.l10n.simple_practice_title,
    children: [PracticeToday(practice: practice)],
  );
}

/// The days before today, the latest first, ticked when done.
class EarlierDaysScreen extends ConsumerWidget {
  const EarlierDaysScreen({
    super.key,
    required this.practice,
    required this.lastDay,
  });

  final SimplePractice practice;
  final int lastDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final done =
        ref
            .watch(userPlanDaysCompletionStatusProvider(practice.planId))
            .valueOrNull
            ?.toNullable() ??
        const <int, bool>{};
    return SimplePage(
      title: l10n.simple_practice_earlier,
      children: [
        SimpleRowsCard(
          rows: [
            for (var day = lastDay; day >= 1; day--)
              SimpleRow(
                label:
                    done[day] == true
                        ? l10n.simple_practice_day_done(_number(context, day))
                        : l10n.simple_practice_day_number(
                          _number(context, day),
                        ),
                icon:
                    done[day] == true
                        ? AppAssets.checkCircleFill
                        : AppAssets.headphones,
                onTap:
                    () => pushPage(
                      context,
                      SimplePage(
                        title: l10n.simple_practice_title,
                        children: [_DayCard(practice: practice, day: day)],
                      ),
                    ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard({required this.practice, required this.day});

  final SimplePractice practice;
  final int day;

  @override
  Widget build(BuildContext context) => SimpleCard(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(practice.title, style: SimpleText.title(context)),
        const SizedBox(height: 12),
        PracticeDay(practice: practice, day: day),
      ],
    ),
  );
}
