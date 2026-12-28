import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/utils/home_analytics.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_pill_label.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_section_heading.dart';
import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';
import 'package:flutter_pecha/features/practice/data/utils/routine_item_display.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/routine_item_opener.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/todays_practices.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// "Today's practice" on Home: up to three practices of the user's routine,
/// from the session on now (see [todaysPractices]), each opened with a tap.
/// "See all" opens My practices.
class TodaysPracticeSection extends ConsumerWidget {
  const TodaysPracticeSection({super.key, required this.routine});

  final RoutineData routine;

  static const _shown = 3;

  void _seeAll(BuildContext context, WidgetRef ref) {
    ref
        .read(homeAnalyticsProvider)
        .cardTapped(section: HomeSection.todaysPractice, targetId: 'see_all');
    context.pushNamed('my-practices');
  }

  void _start(
    BuildContext context,
    WidgetRef ref,
    TodaysPractice practice,
    int position,
  ) {
    ref
        .read(homeAnalyticsProvider)
        .cardTapped(
          section: HomeSection.todaysPractice,
          targetId: practice.item.id,
          position: position,
        );
    RoutineItemOpener(
      context,
      ref,
      item: practice.item,
      blockIndex: practice.blockIndex,
      blockTime: practice.block.time,
    ).open();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Looked at again every minute: the next session takes over.
    final now = ref.watch(homeClockProvider);
    final practices = todaysPractices(routine, now, limit: _shown);
    if (practices.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHeading(
          title: context.l10n.home_todays_practice,
          onSeeAll: () => _seeAll(context, ref),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color:
                isDark
                    ? AppColors.cardBackgroundDark
                    : AppColors.cardBackgroundLight,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, practice) in practices.indexed) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      indent: 12,
                      endIndent: 12,
                      color:
                          isDark ? AppColors.cardBorderDark : AppColors.grey100,
                    ),
                  _PracticeRow(
                    practice: practice,
                    onTap: () => _start(context, ref, practice, index),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One practice: its picture, name and time, and Start. The whole row is the
/// button.
class _PracticeRow extends StatelessWidget {
  const _PracticeRow({required this.practice, required this.onTap});

  final TodaysPractice practice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final title = _title(context);
    final time = practice.block.formattedTime;
    final start = context.l10n.home_practice_start;
    return Semantics(
      container: true,
      button: true,
      label: '$start, $title, $time',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _PracticePicture(item: practice.item),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      strutStyle: context.tibetanStrutStyle(15, compact: true),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 20 / 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      time,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 13,
                        height: 18 / 13,
                        color:
                            isDark
                                ? AppColors.textTertiaryDark
                                : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              HomePillLabel(start),
            ],
          ),
        ),
      ),
    );
  }

  /// A timer the user named goes by that name.
  String _title(BuildContext context) {
    final item = practice.item;
    final timer = item.timer?.toEntity();
    final name =
        timer != null && timer.isUserCreated ? timer.description?.trim() : null;
    if (name != null && name.isNotEmpty) return name;
    return routineItemDisplayTitle(item, context.l10n);
  }
}

/// The practice's own picture, or an icon of its kind without one.
class _PracticePicture extends StatelessWidget {
  const _PracticePicture({required this.item});

  final RoutineItem item;

  static const _size = 44.0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final image = item.coverImage;
    if (image != null && !image.isEmpty) {
      return ResponsiveCoverImage(
        image: image,
        width: _size,
        height: _size,
        fit: BoxFit.cover,
        borderRadius: BorderRadius.circular(10),
      );
    }
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceVariantDark : AppColors.goldAccent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        _icon,
        size: 22,
        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
      ),
    );
  }

  IconData get _icon => switch (item.type) {
    RoutineItemType.timer => AppAssets.homeTimer,
    RoutineItemType.accumulator ||
    RoutineItemType.groupAccumulator => PhosphorIconsRegular.circlesThree,
    RoutineItemType.plan || RoutineItemType.series => AppAssets.homeList,
    _ => AppAssets.homeChants,
  };
}
