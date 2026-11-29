import 'academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../design_tokens.dart';

/// Common RTL-friendly design pieces for feature-specific tools. User-owned
/// application state remains with the consuming screen (not in this kit).
class AcademySectionHeader extends StatelessWidget {
  const AcademySectionHeader(
      {super.key,
      required this.title,
      this.subtitle,
      this.icon = Icons.widgets_outlined,
      this.actions = const []});
  final String title;
  final String? subtitle;
  final IconData icon;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleBlock = Row(children: [
      Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: .10),
              borderRadius: AcademyDesignMetrics.borderRadius(context)),
          child: Icon(icon, color: scheme.primary)),
      const SizedBox(width: 12),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        if (subtitle != null)
          Text(subtitle!,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall),
      ])),
    ]);
    return LayoutBuilder(builder: (context, limits) {
      // Reserve more room for localized labels at larger accessibility text sizes.
      final scaled = MediaQuery.textScalerOf(context).scale(16);
      final compact =
          limits.maxWidth < (520 + (scaled - 16).clamp(0, 160) * 12);
      final buttons = Wrap(
          alignment: compact ? WrapAlignment.start : WrapAlignment.end,
          spacing: 6,
          runSpacing: 6,
          children: actions);
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: DesignTokens.space3),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                      titleBlock,
                      if (actions.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: buttons),
                      ],
                    ])
              : Row(children: [
                  Expanded(child: titleBlock),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Flexible(child: buttons),
                  ],
                ]));
    });
  }
}

/// Scrolls dense academy tables horizontally instead of triggering overflows
/// on phones or increased accessibility text scale.
class AcademyTableViewport extends StatefulWidget {
  const AcademyTableViewport(
      {super.key, required this.child, this.minWidth = 680});
  final Widget child;
  final double minWidth;
  @override
  State<AcademyTableViewport> createState() => _AcademyTableViewportState();
}

class _AcademyTableViewportState extends State<AcademyTableViewport> {
  final ScrollController _horizontal = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, limits) => Scrollbar(
          controller: _horizontal,
          thumbVisibility: true,
          interactive: true,
          thickness: 5,
          radius: const Radius.circular(12),
          child: SingleChildScrollView(
              controller: _horizontal,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 8),
              child: ConstrainedBox(
                  constraints: BoxConstraints(
                      minWidth: limits.maxWidth.isFinite
                          ? (limits.maxWidth > widget.minWidth
                              ? limits.maxWidth
                              : widget.minWidth)
                          : widget.minWidth),
                  child: widget.child))));
}

/// Standardized status and active-filter labels; no storage side effects.
class AcademyStatusBadge extends StatelessWidget {
  const AcademyStatusBadge(
      {super.key, required this.label, this.icon, this.color});
  final String label;
  final IconData? icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = color ?? scheme.primary;
    return Semantics(
        label: label,
        child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
                color: accent.withValues(alpha: .11),
                border: Border.all(color: accent.withValues(alpha: .35)),
                borderRadius: BorderRadius.circular(30)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: accent),
                const SizedBox(width: 6)
              ],
              Flexible(
                  child: Text(label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: accent, fontWeight: FontWeight.w700))),
            ])));
  }
}
