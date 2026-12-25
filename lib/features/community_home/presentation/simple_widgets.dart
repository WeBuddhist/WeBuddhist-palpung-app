import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/features/more/presentation/widgets/me_card.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_text_size_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The three text sizes of the simple screens. Each is a step of the
/// reader's own setting, so one choice sizes these screens and the practice.
enum SimpleTextSize {
  normal(step: 5, scale: 1),
  large(step: 6, scale: 1.15),
  largest(step: 7, scale: 1.3);

  const SimpleTextSize({required this.step, required this.scale});

  final int step;
  final double scale;

  static SimpleTextSize ofStep(int step) => switch (step) {
    >= 7 => largest,
    6 => large,
    _ => normal,
  };
}

final simpleTextSizeProvider = Provider<SimpleTextSize>(
  (ref) => SimpleTextSize.ofStep(
    ref.watch(readerTextSizeProvider.select((s) => s.originalStep)),
  ),
);

/// Sizes [child] by the reader's text size on top of the phone's own, up to
/// twice the normal size.
class SimpleTextScale extends ConsumerWidget {
  const SimpleTextScale({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = MediaQuery.of(context);
    final choice = ref.watch(simpleTextSizeProvider).scale;
    final scale = (media.textScaler.scale(20) / 20 * choice).clamp(1.0, 2.0);
    return MediaQuery(
      data: media.copyWith(textScaler: TextScaler.linear(scale)),
      child: child,
    );
  }
}

/// A page opened from the community's section on Home: the app's own bar and
/// cards, larger, in one column that always scrolls, so nothing is cut off at
/// the largest text size.
class SimplePage extends StatelessWidget {
  const SimplePage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  static const buttonHeight = 64.0;

  @override
  Widget build(BuildContext context) => SimpleTextScale(
    child: Builder(
      builder: (context) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        return Scaffold(
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 0,
            toolbarHeight: 64 + (scale - 1) * 24,
            centerTitle: true,
            leading: IconButton(
              icon: const Icon(AppAssets.arrowLeft, size: 28),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            title: Text(title, style: SimpleText.heading(context)),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: children,
            ),
          ),
        );
      },
    ),
  );
}

/// The app's text styles at the sizes of the simple screens.
abstract final class SimpleText {
  static TextStyle title(BuildContext context) => _style(
    context,
    Theme.of(context).textTheme.headlineSmall,
    28,
    FontWeight.bold,
  );
  static TextStyle heading(BuildContext context) => _style(
    context,
    Theme.of(context).textTheme.titleLarge,
    22,
    FontWeight.w600,
  );
  static TextStyle body(BuildContext context) =>
      _style(context, Theme.of(context).textTheme.bodyLarge, 20, null);

  static TextStyle secondary(BuildContext context) =>
      body(context).copyWith(color: meSecondaryTextColor(context));

  static TextStyle _style(
    BuildContext context,
    TextStyle? base,
    double size,
    FontWeight? weight,
  ) => meTextStyle(context, base, size: size, weight: weight)!;
}

/// The app's white card.
class SimpleCard extends StatelessWidget {
  const SimpleCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => MeCard(padding: padding, child: child);
}

class SimpleRowsCard extends StatelessWidget {
  const SimpleRowsCard({super.key, required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => SimpleCard(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(children: rows),
  );
}

/// The app's full-width action button, with a word beside its icon: ink on
/// the page for the one main action, soft grey for the others.
class SimpleButton extends StatelessWidget {
  const SimpleButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.primary = true,
    this.busy = false,
    this.height = SimplePage.buttonHeight,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final foreground = primary ? colors.surface : colors.onSurface;
    final background =
        primary
            ? colors.onSurface
            : isDark
            ? AppColors.surfaceVariantDark
            : AppColors.greyLight;
    final tall = height > SimplePage.buttonHeight;
    return FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: Size.fromHeight(height),
        // Compact on the web and desktop otherwise, which shrinks it.
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: background.withValues(alpha: 0.5),
        disabledForegroundColor: foreground.withValues(alpha: 0.85),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: foreground,
              ),
            )
          else if (icon != null)
            Icon(icon, size: tall ? 32 : 26, color: foreground),
          if (busy || icon != null) const SizedBox(width: 12),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: SimpleText.heading(context).copyWith(
                color: foreground,
                fontSize: tall ? 26 : 20,
                fontWeight: primary ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A row that opens something, larger than the app's own.
class SimpleRow extends StatelessWidget {
  const SimpleRow({
    super.key,
    required this.label,
    this.icon,
    this.leading,
    required this.onTap,
  });

  final String label;
  final IconData? icon;

  /// Instead of [icon].
  final Widget? leading;

  /// Null: a row that only says something.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final leading =
        this.leading ??
        (icon == null ? null : Icon(icon, size: 28, color: color));
    return Semantics(
      // Its own button, never read as part of what is around it.
      container: true,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: SimplePage.buttonHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                if (leading != null) ...[leading, const SizedBox(width: 14)],
                Expanded(
                  child: Text(
                    label,
                    style: SimpleText.body(
                      context,
                    ).copyWith(color: color, fontWeight: FontWeight.w500),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 8),
                  const Icon(
                    AppAssets.caretRight,
                    size: 24,
                    color: AppColors.grey600,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A line that says something went wrong, readable without colour.
class SimpleProblem extends StatelessWidget {
  const SimpleProblem(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: SimpleText.body(
        context,
      ).copyWith(color: Theme.of(context).colorScheme.error),
    ),
  );
}
