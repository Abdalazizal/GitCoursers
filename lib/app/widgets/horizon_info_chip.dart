import 'package:flutter/material.dart';

import 'academy_design_metrics.dart';

/// A read-only fact such as «السجلات: 3» (V6.207 phase 7).
///
/// Display chips were drawn as small pills of different widths. Inside a
/// [HorizonFlow] they now fill their cell as a calm tile: an optional icon,
/// then the name in a soft colour and the value in bold, so a row of facts
/// reads like a small table. The text itself is unchanged («السجلات: 3»),
/// only its parts are styled. Takes the parameters the replaced [Chip]s used.
class HorizonInfoChip extends StatelessWidget {
  const HorizonInfoChip(
      {super.key,
      required this.label,
      this.avatar,
      this.visualDensity,
      this.onPressed});

  final Widget label;
  final Widget? avatar;

  /// Makes the tile a button (it then ends with a chevron), for facts that
  /// open the records behind them.
  final VoidCallback? onPressed;

  /// Accepted for drop-in compatibility with [Chip]; compact density only
  /// tightens the padding.
  final VisualDensity? visualDensity;

  /// Splits «name: value» at the first colon; null when there is none.
  static (String, String)? split(String text) {
    final i = text.indexOf(':');
    if (i <= 0 || i >= text.length - 1) return null;
    final name = text.substring(0, i + 1);
    final value = text.substring(i + 1);
    if (value.trim().isEmpty) return null;
    return (name, value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = theme.textTheme.bodyMedium ?? const TextStyle();
    Widget text = label;
    final l = label;
    if (l is Text && l.data != null) {
      final parts = split(l.data!);
      text = Text.rich(
          parts == null
              ? TextSpan(
                  text: l.data,
                  style: base.copyWith(
                      color: scheme.onSurface, fontWeight: FontWeight.w600))
              : TextSpan(children: [
                  TextSpan(
                      text: parts.$1,
                      style: base.copyWith(color: scheme.onSurfaceVariant)),
                  TextSpan(
                      text: parts.$2,
                      style: base.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w700)),
                ]),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          semanticsLabel: l.semanticsLabel);
    }
    final compact = (visualDensity?.vertical ?? 0) < 0;
    final radius = AcademyDesignMetrics.scaled(context, 12);
    final tile = Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: EdgeInsetsDirectional.symmetric(
          horizontal: 12, vertical: compact ? 6 : 9),
      decoration: BoxDecoration(
          color: Color.alphaBlend(
              scheme.primary.withValues(alpha: .05), scheme.surface),
          borderRadius: radius,
          border:
              Border.all(color: scheme.outlineVariant.withValues(alpha: .55))),
      child: Row(children: [
        if (avatar != null) ...[
          IconTheme.merge(
              data: IconThemeData(color: scheme.primary, size: 18),
              child: avatar!),
          const SizedBox(width: 8),
        ],
        Flexible(
            child: DefaultTextStyle.merge(
                style: base.copyWith(color: scheme.onSurface), child: text)),
        if (onPressed != null)
          Icon(Icons.chevron_left_rounded, size: 20, color: scheme.primary),
      ]),
    );
    if (onPressed == null) return tile;
    return Material(
        type: MaterialType.transparency,
        child: InkWell(borderRadius: radius, onTap: onPressed, child: tile));
  }
}
