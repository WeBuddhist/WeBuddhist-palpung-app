import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';

/// The look of a small button at the end of a row on Home, such as Start,
/// Join or Continue. What it does, and how it is read out, is up to the row.
class HomePillLabel extends StatelessWidget {
  const HomePillLabel(this.label, {super.key});

  final String label;

  static const _fontSize = 13.0;
  static const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 8);

  /// Longer words are cut, so the row keeps room for its title.
  static const _maxLabelWidth = 120.0;

  /// How large the pill for [label] is with the user's text size.
  static Size sizeOf(BuildContext context, String label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: _style(context)),
      strutStyle: context.tibetanStrutStyle(_fontSize, compact: true),
      maxLines: 1,
      ellipsis: '…',
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: _maxLabelWidth);
    final size = _padding.inflateSize(painter.size);
    painter.dispose();
    return size;
  }

  static TextStyle _style(BuildContext context) =>
      DefaultTextStyle.of(context).style.merge(
        const TextStyle(
          color: Colors.white,
          fontSize: _fontSize,
          fontWeight: FontWeight.w600,
          height: 18 / _fontSize,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: AppColors.myPracticesBackground,
        shape: StadiumBorder(),
      ),
      child: Padding(
        padding: _padding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxLabelWidth),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            strutStyle: context.tibetanStrutStyle(_fontSize, compact: true),
            style: _style(context),
          ),
        ),
      ),
    );
  }
}
