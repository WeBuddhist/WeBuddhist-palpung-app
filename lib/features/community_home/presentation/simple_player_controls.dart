import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_segment_audio_controller.dart';
import 'package:flutter_pecha/features/community_home/presentation/simple_widgets.dart';

/// Play and pause, with the word beside the icon.
class SimplePlayButton extends StatelessWidget {
  const SimplePlayButton({
    super.key,
    required this.state,
    required this.onPressed,
  });

  final PlanAudioButtonState state;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final playing = state == PlanAudioButtonState.pause;
    return Container(
      constraints: const BoxConstraints(maxWidth: 560),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SimpleButton(
        label:
            playing
                ? context.l10n.simple_practice_pause
                : context.l10n.simple_practice_play,
        icon: playing ? AppAssets.pause : AppAssets.play,
        busy: state == PlanAudioButtonState.loading,
        onPressed: onPressed,
      ),
    );
  }
}

/// Back and Next under a practice, in words. The last page says Finish.
class SimplePracticeSteps extends StatelessWidget {
  const SimplePracticeSteps({
    super.key,
    required this.position,
    required this.onBack,
    required this.onNext,
    required this.isLast,
  });

  /// `2 / 5`, or null when there is only one page.
  final String? position;

  /// Null on the first page.
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final position = this.position;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (position != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(position, style: SimpleText.body(context)),
              ),
            Row(
              children: [
                if (onBack != null) ...[
                  Expanded(
                    child: SimpleButton(
                      label: l10n.simple_practice_back,
                      icon: AppAssets.arrowLeft,
                      primary: false,
                      onPressed: onBack,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: SimpleButton(
                    label:
                        isLast
                            ? l10n.simple_practice_finish
                            : l10n.simple_practice_next,
                    icon: isLast ? AppAssets.check : AppAssets.arrowRight,
                    primary: false,
                    onPressed: onNext,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
