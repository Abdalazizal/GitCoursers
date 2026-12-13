import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../design_tokens.dart';
import '../component_style.dart';
import '../horizon_theme_extension.dart';
import '../performance_profile.dart';
import '../institution_surface_metrics.dart';

/// Shared surfaces used across sections so headers, cards, stats and empty
/// states look and space the same everywhere. Colors come from the theme
/// extension, so the user's chosen design applies to every section at once.

/// The small icon square used by rows, headers, notices and empty states.
/// Its look follows the badge style chosen in the component studio
/// (tinted, outlined or solid), so every badge in the app changes together.
class HorizonIconBadge extends StatelessWidget {
  const HorizonIconBadge(
      {super.key,
      required this.child,
      this.tone,
      this.size = 40,
      this.iconSize = 22,
      this.circle = false});
  final Widget child;
  final Color? tone;
  final double size, iconSize;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = tone ?? scheme.primary;
    final style = HorizonThemeExtension.of(context).badgeStyle;
    final metrics = InstitutionSurfaceMetrics.of(context,
        legacyRadius: DesignTokens.radiusSmall);
    final radius = BorderRadius.circular(
        metrics.snow ? metrics.iconRadius : DesignTokens.radiusSmall);
    final onSolid =
        color.computeLuminance() > .45 ? Colors.black87 : Colors.white;
    return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            shape: circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: circle ? null : radius,
            color: switch (style) {
              BadgeStyle.tinted => color.withValues(alpha: .12),
              BadgeStyle.outlined => Colors.transparent,
              BadgeStyle.solid => color,
            },
            border: style == BadgeStyle.outlined
                ? Border.all(color: color.withValues(alpha: .55), width: 1.4)
                : null),
        child: IconTheme(
            data: IconThemeData(
                color: style == BadgeStyle.solid ? onSolid : color,
                size: iconSize),
            child: child));
  }
}

/// Gradient hero for the top of a section. Text color is chosen from the
/// middle of the gradient, and every stop is then moved until that text
/// reaches 5:1 on it, so both ends stay readable under any palette.
class HorizonHero extends StatelessWidget {
  const HorizonHero(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.icon});
  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = HorizonThemeExtension.of(context);
    final mid = Color.lerp(ext.heroStart, ext.heroEnd, .5) ?? ext.heroStart;
    final ink = DesignTokens.inkOn(mid);
    final gold = ext.accent;
    final perf = PerformanceScope.of(context);
    final metrics = InstitutionSurfaceMetrics.of(context,
        legacyRadius: DesignTokens.radiusPanel, legacyPadding: 18);
    return LayoutBuilder(builder: (context, bounds) {
      final compact = bounds.maxWidth < 520;
      final wide = bounds.maxWidth >= 800;
      return Semantics(
          header: true,
          child: Container(
            constraints: BoxConstraints(minHeight: compact ? 156 : 172),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(metrics.radius),
              gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: DesignTokens.fitUnder(ink, [
                    ext.heroStart,
                    Color.lerp(ext.heroEnd, gold, .08)!,
                    ext.heroEnd
                  ])),
              border: Border.all(color: gold.withValues(alpha: .54), width: 1),
              boxShadow: perf == PerformanceProfile.smooth
                  ? const []
                  : [
                      BoxShadow(
                          color: gold.withValues(
                              alpha: perf.useLargeShadows ? .10 : .045),
                          blurRadius: perf.useLargeShadows ? 32 : 12,
                          offset: const Offset(0, 6)),
                    ],
            ),
            child: Stack(children: [
              if (perf.paintDecorativeWaves)
                Positioned.fill(
                    child: RepaintBoundary(
                        child: IgnorePointer(
                            child: CustomPaint(
                                painter: _HorizonLightWaves(
                                    light: gold,
                                    ink: ink.withValues(alpha: .25)))))),
              if (wide)
                PositionedDirectional(
                    end: 24,
                    top: 8,
                    bottom: 8,
                    child: IgnorePointer(
                        child: SizedBox(
                            width: 210,
                            child: Center(
                                child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                  Container(
                                      width: 140,
                                      height: 140,
                                      decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color:
                                                  gold.withValues(alpha: .32),
                                              width: 1.5),
                                          gradient: RadialGradient(colors: [
                                            gold.withValues(alpha: .15),
                                            gold.withValues(alpha: .025)
                                          ]))),
                                  Container(
                                      width: 102,
                                      height: 102,
                                      decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color:
                                                  gold.withValues(alpha: .25))),
                                      child: Icon(icon,
                                          size: 64,
                                          color: gold.withValues(alpha: .80))),
                                ]))))),
              Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: metrics.snow
                        ? metrics.padding + 4
                        : compact
                            ? 17
                            : 25,
                    vertical: metrics.snow
                        ? metrics.padding + 4
                        : compact
                            ? 18
                            : 22),
                child: ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth:
                            wide ? bounds.maxWidth - 220 : bounds.maxWidth),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(30),
                                  color: gold.withValues(alpha: .11),
                                  border: Border.all(
                                      color: gold.withValues(alpha: .35))),
                              child: Text('أكاديمية الآفاق الذكية',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color: ink,
                                      letterSpacing: .2,
                                      fontWeight: FontWeight.w700))),
                          const SizedBox(height: 13),
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                    width: compact ? 43 : 54,
                                    height: compact ? 43 : 54,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(
                                            metrics.snow
                                                ? metrics.iconRadius
                                                : 15),
                                        gradient: LinearGradient(colors: [
                                          gold.withValues(alpha: .26),
                                          gold.withValues(alpha: .09)
                                        ]),
                                        border: Border.all(
                                            color:
                                                gold.withValues(alpha: .65))),
                                    child: Icon(icon,
                                        color: gold, size: compact ? 25 : 30)),
                                const SizedBox(width: 13),
                                Expanded(
                                    child: Text(title,
                                        maxLines: compact ? 3 : 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: (compact
                                                ? theme.textTheme.titleLarge
                                                : theme.textTheme.headlineSmall)
                                            ?.copyWith(
                                                color: ink,
                                                height: 1.25,
                                                fontWeight: FontWeight.w900))),
                              ]),
                          const SizedBox(height: 8),
                          Text(subtitle,
                              maxLines: compact ? 5 : 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  color: ink.withValues(alpha: .91),
                                  height: 1.5)),
                        ])),
              ),
            ]),
          ));
    });
  }
}

/// Decorative waves echo the supplied emerald-and-gold reference images.
/// Pure Canvas vectors, never screenshots, never interpreted as real data.
class _HorizonLightWaves extends CustomPainter {
  const _HorizonLightWaves({required this.light, required this.ink});
  final Color light, ink;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    for (var track = 0; track < 3; track++) {
      final path = Path();
      final y0 = size.height * (.22 + track * .13);
      for (var x = 0.0; x <= size.width; x += 5) {
        final amplitude = size.height * (.065 + track * .022);
        final wave =
            math.sin(x / math.max(size.width, 1) * math.pi * 2.2 + track);
        final y = y0 +
            amplitude * wave +
            .13 * x / math.max(size.width, 1) * size.height;
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      final paint = Paint()
        ..color = Color.lerp(light, ink, track / 3)!
            .withValues(alpha: .19 - track * .035)
        ..strokeWidth = track == 0 ? 2.1 : 1.1
        ..style = PaintingStyle.stroke;
      canvas.drawPath(path, paint);
    }
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [light.withValues(alpha: .19), light.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(
          center: Offset(size.width * .77, size.height * .35),
          radius: math.max(size.width * .35, 60)));
    canvas.drawCircle(Offset(size.width * .77, size.height * .35),
        math.max(size.width * .35, 60), glow);
  }

  @override
  bool shouldRepaint(covariant _HorizonLightWaves old) =>
      light != old.light || ink != old.ink;
}

/// Which Material card style a [HorizonPanel] uses. Each matches the Card
/// constructor of the same name, so converted sites keep their exact look.
enum HorizonPanelVariant { elevated, filled, outlined }

/// Standard card container: consistent padding, optional tap target.
class HorizonPanel extends StatelessWidget {
  const HorizonPanel(
      {super.key,
      required this.child,
      this.onTap,
      this.padding = const EdgeInsets.all(DesignTokens.space4),
      this.variant = HorizonPanelVariant.elevated,
      this.color,
      this.margin,
      this.elevation,
      this.shape,
      this.clipBehavior,
      this.shadowColor,
      this.surfaceTintColor});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final HorizonPanelVariant variant;
  // Card styling passed through unchanged; null keeps the theme's value.
  final Color? color;
  final EdgeInsetsGeometry? margin;
  final double? elevation;
  final ShapeBorder? shape;
  final Clip? clipBehavior;
  final Color? shadowColor;
  final Color? surfaceTintColor;

  @override
  Widget build(BuildContext context) {
    // Read the actual runtime shape. Unlike a fixed local radius this updates
    // all specialist panels as soon as an Appearance preset is selected.
    final cardShape = Theme.of(context).cardTheme.shape;
    final panelRadius = cardShape is RoundedRectangleBorder
        ? cardShape.borderRadius.resolve(Directionality.of(context))
        : BorderRadius.circular(DesignTokens.radiusCard);
    final metrics = InstitutionSurfaceMetrics.of(context,
        legacyPadding: DesignTokens.space4);
    final effectivePadding =
        metrics.snow && padding == const EdgeInsets.all(DesignTokens.space4)
            ? EdgeInsets.all(metrics.padding)
            : padding;
    final body = onTap == null
        ? Padding(padding: effectivePadding, child: child)
        : InkWell(
            onTap: onTap,
            borderRadius: panelRadius,
            child: Padding(padding: effectivePadding, child: child));
    // Every ordinary panel follows the same subtle reference gradient. Keep
    // explicit semantic colors and filled/outlined variants untouched.
    final theme = Theme.of(context);
    final base = theme.cardTheme.color ?? theme.colorScheme.surface;
    final ext = HorizonThemeExtension.of(context);
    final renderProfile = PerformanceScope.of(context);
    final boundedElevation = (elevation ?? theme.cardTheme.elevation ?? 0)
        .clamp(0, renderProfile.panelElevationCap)
        .toDouble();
    final decoratedBody = color == null &&
            renderProfile.usePanelGradient &&
            (theme.cardTheme.elevation ?? 0) > 0 &&
            variant == HorizonPanelVariant.elevated
        ? Ink(
            decoration: BoxDecoration(
                borderRadius: panelRadius,
                gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      Color.lerp(base, theme.colorScheme.primary,
                          theme.brightness == Brightness.dark ? .09 : .035)!,
                      Color.lerp(base, ext.accent,
                          theme.brightness == Brightness.dark ? .04 : .02)!,
                      base
                    ])),
            child: body)
        : body;
    return switch (variant) {
      HorizonPanelVariant.elevated => Card(
          color: color,
          margin: margin,
          elevation: boundedElevation,
          shape: shape,
          clipBehavior: clipBehavior,
          shadowColor: shadowColor,
          surfaceTintColor: surfaceTintColor,
          child: decoratedBody),
      HorizonPanelVariant.filled => Card.filled(
          color: color,
          margin: margin,
          elevation: boundedElevation,
          shape: shape,
          clipBehavior: clipBehavior,
          shadowColor: shadowColor,
          surfaceTintColor: surfaceTintColor,
          child: body),
      HorizonPanelVariant.outlined => Card.outlined(
          color: color,
          margin: margin,
          elevation: boundedElevation,
          shape: shape,
          clipBehavior: clipBehavior,
          shadowColor: shadowColor,
          surfaceTintColor: surfaceTintColor,
          child: body),
    };
  }
}

/// Section heading: optional icon tile, title, subtitle, and one action.
class HorizonSectionHeader extends StatelessWidget {
  const HorizonSectionHeader(
      {super.key,
      required this.title,
      this.icon,
      this.subtitle,
      this.actionLabel,
      this.onAction});
  final String title;
  final IconData? icon;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = InstitutionSurfaceMetrics.of(context,
        legacyRadius: DesignTokens.radiusSmall);
    final heading = Row(children: [
      if (icon != null) ...[
        HorizonIconBadge(size: 36, iconSize: 20, child: Icon(icon)),
        const SizedBox(width: DesignTokens.space3),
      ],
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        // Short accent line in the design's identity colours under every
        // section title (V6.207 phase 6).
        Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 2),
            child: Container(
                width: 28,
                height: 3,
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(2),
                    gradient: LinearGradient(colors: [
                      HorizonThemeExtension.of(context).heroStart,
                      HorizonThemeExtension.of(context).accent
                    ])))),
        if (subtitle != null)
          Text(subtitle!,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall),
      ])),
    ]);
    return Padding(
      padding: metrics.snow
          ? EdgeInsets.only(top: metrics.gap, bottom: metrics.gap / 2)
          : const EdgeInsets.only(
              top: DesignTokens.space3, bottom: DesignTokens.space2),
      child: LayoutBuilder(builder: (context, bounds) {
        if (bounds.maxWidth < 440 && actionLabel != null && onAction != null) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                const SizedBox(height: 8),
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                        onPressed: onAction, child: Text(actionLabel!))),
              ]);
        }
        return Row(children: [
          Expanded(child: heading),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ]);
      }),
    );
  }
}

/// One metric: icon, large value, label, and an optional explanatory hint.
class HorizonStatTile extends StatelessWidget {
  const HorizonStatTile(
      {super.key,
      required this.label,
      required this.value,
      required this.icon,
      this.hint});
  final String label;
  final String value;
  final IconData icon;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HorizonPanel(
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
          HorizonIconBadge(size: 36, iconSize: 20, child: Icon(icon)),
          const SizedBox(height: DesignTokens.space2),
          Text(value,
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          Text(label, style: theme.textTheme.titleSmall),
          if (hint != null) Text(hint!, style: theme.textTheme.bodySmall),
        ]));
  }
}

/// A short "nothing here" line inside a panel or list (V6.207 unification):
/// a muted icon followed by the message, in one text run so it fits any
/// layout (rows, columns, dialogs) exactly like a plain [Text].
class HorizonInlineEmpty extends StatelessWidget {
  const HorizonInlineEmpty(this.message,
      {super.key, this.icon = Icons.inbox_outlined, this.textAlign});
  final String message;
  final IconData icon;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    // Icon and text sit side by side as separate widgets so the message stays
    // a plain Text: screen readers and tests read it verbatim.
    // A Stack (not a Row with Flexible) is safe under unbounded widths and
    // intrinsic measurement, wherever the 120+ call sites place it.
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Stack(children: [
          Padding(
              padding: const EdgeInsetsDirectional.only(start: 24),
              child: Text(message,
                  textAlign: textAlign,
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted))),
          PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              child: ExcludeSemantics(
                  child: Center(child: Icon(icon, size: 18, color: muted)))),
        ]));
  }
}

/// Empty state with an icon, a clear title, an explanation, and an optional
/// next step. Used instead of bare "no data" text.
class HorizonEmptyState extends StatelessWidget {
  const HorizonEmptyState(
      {super.key,
      required this.icon,
      required this.title,
      this.body,
      this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HorizonPanel(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
      HorizonIconBadge(size: 52, iconSize: 24, circle: true, child: Icon(icon)),
      const SizedBox(height: DesignTokens.space3),
      Text(title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w800)),
      if (body != null)
        Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(body!,
                textAlign: TextAlign.center, style: theme.textTheme.bodySmall)),
      if (action != null)
        Padding(
            padding: const EdgeInsets.only(top: DesignTokens.space3),
            child: action!),
    ]));
  }
}

/// Inline notice for a status message: an icon, a title, an optional
/// explanation. Use [isError] for failures so they read as warnings.
class HorizonNotice extends StatelessWidget {
  const HorizonNotice(
      {super.key,
      required this.icon,
      required this.title,
      this.body,
      this.isError = false});
  final IconData icon;
  final String title;
  final String? body;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = isError ? theme.colorScheme.error : theme.colorScheme.primary;
    return HorizonPanel(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      HorizonIconBadge(tone: tone, size: 36, iconSize: 20, child: Icon(icon)),
      const SizedBox(width: DesignTokens.space3),
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        if (body != null)
          Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(body!, style: theme.textTheme.bodySmall)),
      ])),
    ]));
  }
}

/// List row for a tappable item: an icon badge, title, optional subtitle and
/// trailing action. Built on ListTile so ripple, semantics and keyboard
/// behavior stay the same as before.
class HorizonListRow extends StatelessWidget {
  const HorizonListRow(
      {super.key,
      this.leading,
      required this.title,
      this.subtitle,
      this.trailing,
      this.onTap,
      this.onLongPress,
      this.isThreeLine = false,
      this.dense,
      this.selected = false,
      this.enabled = true,
      this.tileColor,
      this.contentPadding,
      this.minVerticalPadding});
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool isThreeLine;
  final bool? dense;
  final bool selected;
  final bool enabled;
  final Color? tileColor;
  final EdgeInsetsGeometry? contentPadding;
  final double? minVerticalPadding;

  @override
  Widget build(BuildContext context) {
    final metrics = InstitutionSurfaceMetrics.of(context,
        legacyRadius: DesignTokens.radiusSmall);
    // Compact screens cannot fit a full title and a wide trailing selector
    // in one ListTile row. Stack the action underneath instead of overflowing.
    return HorizonPanel(
        padding: EdgeInsets.zero,
        child: LayoutBuilder(
          builder: (context, box) {
            final scaled = MediaQuery.textScalerOf(context).scale(16);
            final stackAction = trailing != null &&
                box.maxWidth < (410 + (scaled - 16).clamp(0, 160) * 12);
            return Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                contentPadding: contentPadding ??
                    const EdgeInsetsDirectional.only(start: 14, end: 10),
                minVerticalPadding:
                    minVerticalPadding ?? (metrics.snow ? metrics.gap / 2 : 10),
                leading:
                    leading == null ? null : HorizonIconBadge(child: leading!),
                title: title,
                subtitle: subtitle,
                trailing: stackAction ? null : trailing,
                onTap: onTap,
                onLongPress: onLongPress,
                isThreeLine: isThreeLine,
                dense: dense,
                selected: selected,
                enabled: enabled,
                tileColor: tileColor,
              ),
              if (stackAction)
                Padding(
                    padding: const EdgeInsetsDirectional.only(
                        start: 14, end: 12, bottom: 12),
                    child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: trailing!)),
            ]);
          },
        ));
  }
}

/// Hairline under an AppBar carrying the active design's identity colours.
/// V6.207 phase 7: a 1.5-point line at reduced strength instead of a solid
/// 3-point bar, which read on a phone as a heavy grey rule under the title.
class HorizonAppBarAccent extends StatelessWidget
    implements PreferredSizeWidget {
  const HorizonAppBarAccent({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(1.5);

  @override
  Widget build(BuildContext context) {
    final ext = HorizonThemeExtension.of(context);
    return Container(
        height: 1.5,
        decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
          ext.heroStart.withValues(alpha: .35),
          ext.heroEnd.withValues(alpha: .15),
        ])));
  }
}
