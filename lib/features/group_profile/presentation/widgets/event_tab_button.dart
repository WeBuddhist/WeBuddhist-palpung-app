import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';

/// A text tab with a line under it while [selected], as on the event page
/// and inside an event.
class EventTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Stands in for the word when it would not fit; [label] is then only
  /// read out, with [count] shown beside the icon.
  final IconData? icon;
  final int count;

  /// Shown after the label, such as the live dot.
  final Widget? trailing;

  const EventTabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.count = 0,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color =
        selected
            ? (isDark ? AppColors.textPrimaryDark : AppColors.textPrimary)
            : (isDark ? AppColors.textTertiaryDark : AppColors.textSecondary);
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
        child: IntrinsicWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) Icon(icon, size: 20, color: color),
                    if (icon != null && text != null) const SizedBox(width: 5),
                    if (text != null)
                      Text(
                        text,
                        strutStyle: context.tibetanStrutStyle(
                          14,
                          compact: true,
                        ),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: color,
                        ),
                      ),
                    if (trailing case final trailing?) trailing,
                  ],
                ),
              ),
              Container(
                height: 2,
                color: selected ? color : Colors.transparent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
