import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/utils/home_analytics.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_pill_label.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_section_heading.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/verse_of_day_carousel.dart';
import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';
import 'package:flutter_pecha/features/practice/data/utils/routine_item_display.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/routine_item_opener.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/todays_practices.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// "Today's practice" on Home: the practices of the user's routine in the
/// order of their time, two at a time in a carousel. A swipe moves on by two.
/// It opens at the session on now (see [currentPracticeIndex]), and goes to
/// the next one as that starts. "See all" opens My practices.
class TodaysPracticeSection extends ConsumerStatefulWidget {
  const TodaysPracticeSection({super.key, required this.routine});

  final RoutineData routine;

  @override
  ConsumerState<TodaysPracticeSection> createState() =>
      _TodaysPracticeSectionState();
}

class _TodaysPracticeSectionState extends ConsumerState<TodaysPracticeSection> {
  static const _perPage = 2;

  PageController? _controller;

  /// The page of the session on now, at the last build.
  int _currentPage = 0;

  /// The page in view.
  int _page = 0;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _onScroll() {
    final page = _controller?.page?.round();
    if (page != null && page != _page) setState(() => _page = page);
  }

  /// The controller, at the session on now when that is on another page than
  /// before; else it stays where the user swiped to.
  PageController _controllerAt(int currentPage) {
    final controller = _controller;
    if (controller == null) {
      _currentPage = _page = currentPage;
      return _controller = PageController(
        initialPage: currentPage,
        keepPage: false,
      )..addListener(_onScroll);
    }
    if (currentPage != _currentPage) {
      _currentPage = currentPage;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && controller.hasClients) {
          controller.jumpToPage(_currentPage);
        }
      });
    }
    return controller;
  }

  void _seeAll() {
    ref
        .read(homeAnalyticsProvider)
        .cardTapped(section: HomeSection.todaysPractice, targetId: 'see_all');
    context.pushNamed('my-practices');
  }

  void _start(TodaysPractice practice, int position) {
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
  Widget build(BuildContext context) {
    // Looked at again every minute: the next session takes over.
    final now = ref.watch(homeClockProvider);
    final practices = todaysPractices(widget.routine);
    if (practices.isEmpty) return const SizedBox.shrink();
    final placed = practices.indexed.toList();
    final pages = [
      for (var first = 0; first < placed.length; first += _perPage)
        placed.skip(first).take(_perPage).toList(),
    ];
    final controller = _controllerAt(
      currentPracticeIndex(practices, now) ~/ _perPage,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHeading(
          title: context.l10n.home_todays_practice,
          onSeeAll: _seeAll,
        ),
        const SizedBox(height: 4),
        // Rather than a page view, which needs its height given: this one is
        // as tall as its tallest page, whatever the text size.
        LayoutBuilder(
          builder:
              (context, constraints) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                controller: controller,
                physics: const PageScrollPhysics(),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final page in pages)
                        SizedBox(
                          width: constraints.maxWidth,
                          child: _PracticesBox(practices: page, onTap: _start),
                        ),
                    ],
                  ),
                ),
              ),
        ),
        if (pages.length > 1) ...[
          const SizedBox(height: 10),
          // Smaller in a very long routine, rather than cut.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: VerseOfDayPageDots(
              count: pages.length,
              current: _page.clamp(0, pages.length - 1),
            ),
          ),
        ],
      ],
    );
  }
}

/// One page of the carousel: its practices in a white box. [practices] come
/// with their place among today's.
class _PracticesBox extends StatelessWidget {
  const _PracticesBox({required this.practices, required this.onTap});

  final List<(int, TodaysPractice)> practices;
  final void Function(TodaysPractice practice, int position) onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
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
            for (final (place, (position, practice)) in practices.indexed) ...[
              if (place > 0)
                Divider(
                  height: 1,
                  indent: 12,
                  endIndent: 12,
                  color: isDark ? AppColors.cardBorderDark : AppColors.grey100,
                ),
              _PracticeRow(
                practice: practice,
                onTap: () => onTap(practice, position),
              ),
            ],
          ],
        ),
      ),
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
