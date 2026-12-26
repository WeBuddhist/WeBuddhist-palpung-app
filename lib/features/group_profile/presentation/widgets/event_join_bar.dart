import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';

/// Under an event the person has not joined: what joining does, and Join.
class EventJoinBar extends StatelessWidget {
  const EventJoinBar({super.key, required this.onJoin, this.isJoining = false});

  final VoidCallback onJoin;

  /// Joining is under way: the button waits.
  final bool isJoining;

  @override
  Widget build(BuildContext context) => _EventBottomBar(
    hint: context.l10n.event_join_hint,
    label: context.l10n.join,
    onPressed: isJoining ? null : onJoin,
    isBusy: isJoining,
  );
}

/// Under what an event is about, when what it opens on did not load.
class EventRetryBar extends StatelessWidget {
  const EventRetryBar({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _EventBottomBar(
    hint: message,
    label: context.l10n.retry,
    onPressed: onRetry,
  );
}

class _EventBottomBar extends StatelessWidget {
  const _EventBottomBar({
    required this.hint,
    required this.label,
    required this.onPressed,
    this.isBusy = false,
  });

  final String hint;
  final String label;
  final VoidCallback? onPressed;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark ? AppColors.surfaceWhite : AppColors.textPrimary;
    final foreground = isDark ? AppColors.textPrimary : AppColors.surfaceWhite;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardBackgroundDark : AppColors.surfaceWhite,
        border: Border(
          top: BorderSide(
            color: isDark ? AppColors.cardBorderDark : AppColors.grey100,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                hint,
                strutStyle: context.tibetanStrutStyle(14),
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color:
                      isDark
                          ? AppColors.textTertiaryDark
                          : AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: onPressed,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: background,
                  foregroundColor: foreground,
                  disabledBackgroundColor: background,
                  disabledForegroundColor: foreground,
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child:
                    isBusy
                        ? SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: foreground,
                          ),
                        )
                        : Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          strutStyle: context.tibetanStrutStyle(
                            15,
                            compact: true,
                          ),
                        ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
