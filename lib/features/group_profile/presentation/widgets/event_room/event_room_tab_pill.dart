import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';

/// One of the tabs inside an event: a filled pill while [selected], an
/// outlined one otherwise, like the calendar's tabs.
class EventRoomTabPill extends StatelessWidget {
  const EventRoomTabPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.count = 0,
    this.trailing,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Stands in for the word when it would not fit; [label] is then only
  /// read out, with [count] shown beside the icon.
  final IconData? icon;
  final int count;

  /// Shown after the label, such as the live dot.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill =
        selected
            ? (isDark ? AppColors.surfaceWhite : AppColors.textPrimary)
            : (isDark ? AppColors.cardBackgroundDark : AppColors.surfaceWhite);
    final color =
        selected
            ? (isDark ? AppColors.textPrimary : AppColors.surfaceWhite)
            : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimary);
    final icon = this.icon;
    final text =
        icon != null
            ? (count > 0 ? '$count' : null)
            : (count > 0 ? '$label  $count' : label);

    return Semantics(
      button: true,
      selected: selected,
      label: icon != null ? label : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // Drawn 32 high; the rest of the 44 is still its tap target.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 32,
            constraints: const BoxConstraints(minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: ShapeDecoration(
              color: fill,
              shape: StadiumBorder(
                side: BorderSide(
                  color:
                      selected
                          ? fill
                          : (isDark
                              ? AppColors.cardBorderDark
                              : AppColors.grey300),
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) Icon(icon, size: 18, color: color),
                if (icon != null && text != null) const SizedBox(width: 5),
                if (text != null)
                  Text(
                    text,
                    strutStyle: context.tibetanStrutStyle(14, compact: true),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                if (trailing case final trailing?) trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
