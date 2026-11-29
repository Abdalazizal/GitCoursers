import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../../../app/horizon_theme_extension.dart';
import '../../../app/performance_profile.dart';
import '../../../app/brand/academy_brand.dart';
import '../../../app/widgets/horizon_mountain_art.dart';

/// Semantic cover for each main workspace; it does not show
/// fabricated KPIs. Its count is supplied by the persisted catalog.
class AcademyHero extends StatelessWidget {
  const AcademyHero(
      {super.key,
      required this.title,
      required this.description,
      required this.moduleCount,
      required this.accent,
      required this.onExplore,
      this.secondaryAccent,
      this.headerStyle = 'gradient',
      this.cornerRadius = 28,
      this.textScale = 1.0});
  final String title;
  final String description;
  final int moduleCount;
  final Color accent;
  final Color? secondaryAccent;
  final String headerStyle;
  final int cornerRadius;
  final double textScale;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = secondaryAccent ?? accent;
    final ext = HorizonThemeExtension.of(context);
    final brandGold = ext.accent;
    final renderProfile = PerformanceScope.of(context);
    final dark = theme.brightness == Brightness.dark;
    // Read the live Appearance theme. A light preset must never keep an
    // unrelated permanent navy header from the default identity.
    final deep = ext.heroStart;
    final muted = Color.lerp(ext.heroEnd, accent, dark ? .16 : .10)!;
    final calm = Color.lerp(ext.heroEnd, secondary, dark ? .14 : .08)!;
    final ink = dark ? Colors.white : theme.colorScheme.onSurface;
    final gradientColors = headerStyle == 'solid'
        ? [muted, muted, muted]
        : headerStyle == 'subtle'
            ? [deep, Color.lerp(deep, ext.heroEnd, .5)!, calm]
            : [deep, muted, calm];
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 630;
    return Container(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(cornerRadius.toDouble()),
            border: Border.all(color: brandGold.withValues(alpha: .62)),
            boxShadow: renderProfile == PerformanceProfile.smooth
                ? const []
                : [
                    BoxShadow(
                        color: accent.withValues(
                            alpha: renderProfile.useLargeShadows ? .16 : .08),
                        blurRadius: renderProfile.useLargeShadows ? 26 : 12,
                        offset: const Offset(0, 6))
                  ]),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(cornerRadius.toDouble()),
            child: Stack(children: [
              Positioned.fill(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                              colors: gradientColors)))),
              Positioned.fill(
                  child: RepaintBoundary(
                      child: IgnorePointer(
                          child: CustomPaint(
                              painter: const HorizonMountainPainter(
                                  opacity: .52))))),
              if (renderProfile.paintDecorativeWaves)
                Positioned.fill(
                    child: RepaintBoundary(
                        child: IgnorePointer(
                            child: CustomPaint(
                                painter: _AcademyWavePainter(
                                    accent: accent, gold: brandGold))))),
              PositionedDirectional(
                  end: compact ? -135 : -70,
                  top: -115,
                  child: Container(
                      width: 290,
                      height: 290,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: ink.withValues(alpha: .09), width: 36)))),
              PositionedDirectional(
                  end: compact ? -58 : 45,
                  top: 22,
                  child: Icon(Icons.auto_awesome,
                      size: compact ? 145 : 185,
                      color: theme.colorScheme.primary.withValues(alpha: .09))),
              Padding(
                  padding: EdgeInsets.all(compact ? 22 : 32),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          // Flexible: the chip used to overflow on narrow
                          // phones and with enlarged system text.
                          Flexible(
                              child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                      color: brandGold.withValues(alpha: .12),
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                          color: brandGold.withValues(
                                              alpha: .28))),
                                  child: Text(
                                      'SMART HORIZONS  /  مساحة معرفة حية',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: ink,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700)))),
                          const Spacer(),
                          if (!compact) const AcademyBrandMark(size: 54),
                        ]),
                        const SizedBox(height: 18),
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 570),
                            child: Text(title,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                    color: ink,
                                    fontSize: (theme.textTheme.headlineMedium
                                                ?.fontSize ??
                                            28) *
                                        textScale,
                                    fontWeight: FontWeight.w900,
                                    height: 1.3))),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 575),
                            child: Text(
                                description.isEmpty
                                    ? 'تعلم، أنجز، ووسع أفقك في مكان واحد.'
                                    : description,
                                style: TextStyle(
                                    color: ink.withValues(alpha: .84),
                                    height: 1.7,
                                    fontSize: 13))),
                        const SizedBox(height: 21),
                        Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              FilledButton.icon(
                                  onPressed: onExplore,
                                  style: FilledButton.styleFrom(
                                      backgroundColor: brandGold,
                                      foregroundColor:
                                          brandGold.computeLuminance() > .35
                                              ? Colors.black87
                                              : Colors.white),
                                  icon: const Icon(Icons.arrow_back_rounded),
                                  label: const Text('استكشف مساحة العمل')),
                              Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 13, vertical: 9),
                                  decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                          color: ink.withValues(alpha: .25))),
                                  child: Text('$moduleCount نظام فرعي',
                                      style: TextStyle(
                                          color: ink,
                                          fontWeight: FontWeight.w700))),
                            ]),
                      ])),
            ])));
  }
}

/// Decorative vector-only wave. No screenshot is used as a fake interface.
class _AcademyWavePainter extends CustomPainter {
  const _AcademyWavePainter({required this.accent, required this.gold});
  final Color accent, gold;
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width, height = size.height;
    for (var i = 0; i < 5; i++) {
      final base = height * (.22 + i * .12);
      final path = Path()..moveTo(width * .3, base + 12);
      for (var step = 0; step <= 50; step++) {
        final x = width * (.3 + step / 50 * .7);
        final y =
            base + math.sin(step / 50 * math.pi * 2 + i * .42) * (14 + i * 2);
        path.lineTo(x, y);
      }
      canvas.drawPath(
          path,
          Paint()
            ..color =
                (i.isEven ? accent : gold).withValues(alpha: .08 + i * .015)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
    canvas.drawCircle(
        Offset(width * .89, height * .37),
        math.min(width, height) * .18,
        Paint()..color = gold.withValues(alpha: .06));
  }

  @override
  bool shouldRepaint(covariant _AcademyWavePainter old) =>
      old.accent != accent || old.gold != gold;
}
