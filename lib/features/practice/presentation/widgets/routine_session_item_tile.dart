import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/features/practice/data/models/routine_model.dart';
import 'package:flutter_pecha/features/practice/data/utils/routine_item_display.dart';
import 'package:flutter_pecha/features/practice/presentation/utils/routine_item_opener.dart';
import 'package:flutter_pecha/features/practice/presentation/widgets/practice_chant_list_tile.dart';
import 'package:flutter_pecha/features/practice/presentation/widgets/routine_item_card.dart';
import 'package:flutter_pecha/features/practice/presentation/widgets/routine_timer_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One item of a routine session, drawn and opened the same way on
/// My Practices and on the Practice tab's Next session card.
class RoutineSessionItemTile extends ConsumerWidget {
  const RoutineSessionItemTile({
    super.key,
    required this.item,
    required this.blockIndex,
    required this.blockTime,
  });

  final RoutineItem item;

  /// Where the session sits in the routine, for analytics.
  final int blockIndex;
  final TimeOfDay blockTime;

  RoutineItemOpener _opener(BuildContext context, WidgetRef ref) =>
      RoutineItemOpener(
        context,
        ref,
        item: item,
        blockIndex: blockIndex,
        blockTime: blockTime,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (item.type == RoutineItemType.recitation) {
      return PracticeChantListTile(
        recitation: recitationModelFromRoutineItem(item),
        includeOuterPadding: false,
        onTap: () => _opener(context, ref).open(),
      );
    }

    if (item.type == RoutineItemType.timer) {
      return RoutineTimerTile(
        item: item,
        onTap: () => _opener(context, ref).open(),
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCollection =
        item.type == RoutineItemType.groupRecitationCollection ||
        item.type == RoutineItemType.myRecitationCollection;
    final itemCount = item.itemCount;

    return Container(
      decoration: BoxDecoration(
        color:
            isDark
                ? AppColors.cardBackgroundDark
                : AppColors.cardBackgroundLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: RoutineItemCard(
          title: routineItemDisplayTitle(item, context.l10n),
          coverImage: item.coverImage,
          type: item.type,
          planTitle:
              isCollection && itemCount != null && itemCount > 0
                  ? context.l10n.my_recitation_collection_chant_count(itemCount)
                  : item.currentPlanTitle,
          imageSize: 56,
          onTap: () => _opener(context, ref).open(),
          onPlanTap:
              item.type == RoutineItemType.series && item.currentPlanId != null
                  ? () => _opener(context, ref).openCurrentPlan()
                  : null,
        ),
      ),
    );
  }
}
