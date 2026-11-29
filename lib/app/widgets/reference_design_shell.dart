import 'package:flutter/material.dart';

import 'horizon_surfaces.dart';
import 'premium_stat_grid.dart';
import '../horizon_theme_extension.dart';
import '../responsive_design.dart';
import '../institution_surface_metrics.dart';

/// Small action shown under the hero so reference-inspired dashboards can keep
/// their quick commands visible on desktop and phone.
class ReferenceQuickAction {
  const ReferenceQuickAction(
      {required this.label,
      required this.icon,
      required this.onTap,
      this.selected = false});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool selected;
}

/// Shared top deck used by the refined visual screens in V3.89.
/// It combines the branded hero, metric cards and optional quick actions.
class ReferenceHeroDeck extends StatelessWidget {
  const ReferenceHeroDeck(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.icon,
      this.metrics = const [],
      this.actions = const [],
      this.footer,
      this.compact = false});
  final String title;
  final String subtitle;
  final IconData icon;
  final List<PremiumStat> metrics;
  final List<ReferenceQuickAction> actions;
  final Widget? footer;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final metricsStyle = InstitutionSurfaceMetrics.of(context, legacyGap: 12);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HorizonHero(title: title, subtitle: subtitle, icon: icon),
      if (metrics.isNotEmpty) ...[
        SizedBox(height: metricsStyle.gap),
        PremiumStatGrid(items: metrics, compact: compact),
      ],
      if (actions.isNotEmpty) ...[
        SizedBox(height: metricsStyle.gap),
        ReferenceActionTiles(actions: actions),
      ],
      if (footer != null) ...[
        SizedBox(height: metricsStyle.gap),
        footer!,
      ],
    ]);
  }
}

/// The source images use large bordered shortcut tiles with one gold
/// active state. A responsive Wrap keeps the same actionable semantics on
/// Android phones, tablets and desktop, even at increased text scale.
class ReferenceActionTiles extends StatelessWidget {
  const ReferenceActionTiles({super.key, required this.actions});
  final List<ReferenceQuickAction> actions;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final ext = HorizonThemeExtension.of(context);
    final metrics = InstitutionSurfaceMetrics.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = HorizonResponsiveDesign.actions(width,
          textScale: MediaQuery.textScalerOf(context).scale(1));
      final gap = metrics.gap;
      final tileWidth = (width - (columns - 1) * gap) / columns;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final action in actions)
          Semantics(
            button: true,
            enabled: action.onTap != null,
            label: action.label,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: action.onTap,
                borderRadius: BorderRadius.circular(metrics.radius),
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  width: tileWidth,
                  constraints: const BoxConstraints(minHeight: 76),
                  padding: EdgeInsets.all(metrics.padding),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(metrics.radius),
                    gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: action.selected
                            ? [
                                Color.lerp(scheme.surface, ext.accent, .34)!,
                                Color.lerp(scheme.surface, scheme.primary, .24)!
                              ]
                            : [
                                Color.lerp(
                                    scheme.surface, scheme.primary, .17)!,
                                scheme.surface
                              ]),
                    border: Border.all(
                        color: (action.selected ? ext.accent : scheme.primary)
                            .withValues(alpha: action.selected ? .85 : .33),
                        width: action.selected ? 1.4 : 1),
                    boxShadow: [
                      if (action.selected)
                        BoxShadow(
                            color: ext.accent.withValues(alpha: .14),
                            blurRadius: 21,
                            offset: const Offset(0, 5))
                    ],
                  ),
                  child: Row(children: [
                    Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                                metrics.snow ? metrics.iconRadius : 12),
                            color:
                                (action.selected ? ext.accent : scheme.primary)
                                    .withValues(alpha: .16)),
                        child: Icon(action.icon,
                            size: 24,
                            color:
                                action.selected ? ext.accent : scheme.primary)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(action.label,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontWeight: FontWeight.w800))),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

/// Two-column section layout that collapses to one column on smaller devices.
class ReferenceSplitLayout extends StatelessWidget {
  const ReferenceSplitLayout(
      {super.key,
      required this.primary,
      required this.secondary,
      this.breakpoint = 1080,
      this.primaryFlex = 8,
      this.secondaryFlex = 5,
      this.gap = 12});
  final Widget primary;
  final Widget secondary;
  final double breakpoint;
  final int primaryFlex;
  final int secondaryFlex;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      if (!HorizonResponsiveDesign.split(constraints.maxWidth,
          breakpoint: breakpoint,
          textScale: MediaQuery.textScalerOf(context).scale(1))) {
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              primary,
              SizedBox(height: gap),
              secondary,
            ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: primaryFlex, child: primary),
        SizedBox(width: gap),
        Expanded(flex: secondaryFlex, child: secondary),
      ]);
    });
  }
}

/// Readable source-backed conversation surface. It does not call a model:
/// the caller supplies the exact question or locally computed explanation.
class ReferenceConversationBubble extends StatelessWidget {
  const ReferenceConversationBubble(
      {super.key, required this.text, this.isAssistant = false});
  final String text;
  final bool isAssistant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = isAssistant
        ? scheme.primary.withValues(alpha: .11)
        : scheme.tertiary.withValues(alpha: .15);
    final border = isAssistant ? scheme.primary : scheme.tertiary;
    return Align(
      alignment: isAssistant
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: background,
            border: Border.all(color: border.withValues(alpha: .40)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      isAssistant
                          ? Icons.auto_awesome_outlined
                          : Icons.person_outline,
                      size: 17,
                      color: border),
                  const SizedBox(width: 7),
                  Text(isAssistant ? 'اقتراح محلي' : 'سؤالك',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 7),
                SelectableText(text, style: theme.textTheme.bodyMedium),
              ]),
        ),
      ),
    );
  }
}
