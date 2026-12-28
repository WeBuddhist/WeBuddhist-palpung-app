import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/l10n/intl_format_locale.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_list_tile.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_event_groups_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/utils/home_analytics.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_pill_label.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_section_heading.dart';
import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';
import 'package:flutter_pecha/features/practice/data/utils/routine_item_display.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/routine_item_opener.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/todays_practices.dart';
import 'package:flutter_pecha/shared/utils/helper_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// "Today's practice" on Home: up to two practices of the user's routine,
/// from the session on now (see [todaysPractices]), each opened with a tap.
/// "See all" opens My practices.
class TodaysPracticeSection extends ConsumerWidget {
  const TodaysPracticeSection({super.key, required this.routine});

  final RoutineData routine;

  /// As many as each group of events on Home.
  static const _shown = homeEventsShownCount;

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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHeading(
          title: context.l10n.home_todays_practice,
          onSeeAll: () => _seeAll(context, ref),
        ),
        for (final (index, practice) in practices.indexed)
          _PracticeCard(
            practice: practice,
            onTap: () => _start(context, ref, practice, index),
          ),
      ],
    );
  }
}

/// One practice, drawn as the event cards on Home are ([GroupEventListTile]):
/// the cover beside the name and the time, with Start under them. The whole
/// card is the button.
class _PracticeCard extends StatelessWidget {
  const _PracticeCard({required this.practice, required this.onTap});

  final TodaysPractice practice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final title = _title(context);
    final time = _time(context);
    final start = context.l10n.home_practice_start;
    return Semantics(
      container: true,
      button: true,
      label: '$start, $title, $time',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PracticeCover(item: practice.item),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        withTibetanLineBreakOpportunities(title),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: coverCardLineHeight(context, title),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 14,
                          color:
                              isDark
                                  ? AppColors.textTertiaryDark
                                  : AppColors.textSecondary,
                          height: coverCardLineHeight(context, time),
                        ),
                      ),
                      const SizedBox(height: 8),
                      HomePillLabel(start),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// As on the event cards: "7:00 am".
  String _time(BuildContext context) {
    final time = practice.block.time;
    return clockTimeFormat(
      intlFormatLocaleOf(context),
    ).format(DateTime(2000, 1, 1, time.hour, time.minute)).toLowerCase();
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

/// The practice's own picture. Without one, a chant has the app's chant cover
/// and the others an icon of their kind.
class _PracticeCover extends StatelessWidget {
  const _PracticeCover({required this.item});

  final RoutineItem item;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(GroupEventListTile.imageRadius),
    child: SizedBox.square(
      dimension: GroupEventListTile.imageSize,
      child: _picture(context),
    ),
  );

  Widget _picture(BuildContext context) {
    final image = item.coverImage;
    if (image != null && !image.isEmpty) {
      return ResponsiveCoverImage(image: image, fit: BoxFit.cover);
    }
    if (item.type == RoutineItemType.recitation) {
      return Image.asset(AppAssets.recitationCoverDefault, fit: BoxFit.cover);
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: isDark ? AppColors.surfaceVariantDark : AppColors.grey100,
      child: Icon(
        _icon,
        size: 32,
        color: isDark ? AppColors.grey500 : AppColors.grey600,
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
