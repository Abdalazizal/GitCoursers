import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Lightweight vector artwork inspired by the approved blue mountain identity.
/// It is decorative and never covers a real widget or invents study statistics.
class HorizonMountainPainter extends CustomPainter {
  const HorizonMountainPainter({this.opacity = .62});
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 210 || size.height < 105) return;
    final w = size.width;
    final h = size.height;
    final cx = w * .47;
    final summit = Offset(cx, h * .12);
    final sun = Offset(cx + 8, h * .33);
    final glow = Paint()
      ..shader = RadialGradient(colors: [
        const Color(0xFFFFE6AA).withValues(alpha: opacity * .7),
        const Color(0xFF74D8FF).withValues(alpha: opacity * .28),
        Colors.transparent,
      ]).createShader(Rect.fromCircle(center: sun, radius: h * .65));
    canvas.drawCircle(sun, h * .65, glow);

    void mountain(List<Offset> points, List<Color> colors) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final pt in points.skip(1)) {
        path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(
          path,
          Paint()
            ..shader = LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: colors)
                .createShader(Rect.fromLTWH(0, 0, w, h)));
    }

    mountain([
      Offset(w * .03, h),
      Offset(w * .28, h * .44),
      Offset(w * .38, h * .78),
      Offset(w * .49, h * .35),
      Offset(w * .64, h),
    ], [
      const Color(0xFF4297E1).withValues(alpha: opacity * .55),
      const Color(0xFF034AA0).withValues(alpha: opacity * .79)
    ]);
    mountain([
      Offset(w * .25, h),
      summit,
      Offset(w * .74, h),
    ], [
      const Color(0xFFCBF6FF).withValues(alpha: opacity),
      const Color(0xFF0978D8).withValues(alpha: opacity * .91)
    ]);
    mountain([
      Offset(cx, h * .12),
      Offset(cx + w * .12, h * .53),
      Offset(cx + w * .05, h * .46),
      Offset(cx + w * .085, h * .67),
      Offset(cx, h * .78),
    ], [
      const Color(0xFF013B96).withValues(alpha: opacity * .64),
      const Color(0xFF021A66).withValues(alpha: opacity * .9)
    ]);
    mountain([
      summit,
      Offset(cx - w * .083, h * .46),
      Offset(cx - w * .038, h * .37),
      Offset(cx, h * .43),
      Offset(cx + w * .037, h * .36),
      Offset(cx + w * .08, h * .48),
    ], [
      Colors.white.withValues(alpha: opacity),
      const Color(0xFF7ADBFF).withValues(alpha: opacity * .85)
    ]);

    // Flag: a symbolic summit achievement, not a data-driven score.
    final flagPen = Paint()
      ..color = const Color(0xFFFFE17D).withValues(alpha: opacity);
    canvas.drawLine(
        Offset(cx, h * .125),
        Offset(cx, h * .01),
        Paint()
          ..color = Colors.white.withValues(alpha: opacity)
          ..strokeWidth = 1.6);
    final flag = Path()
      ..moveTo(cx, h * .02)
      ..lineTo(cx + math.min(w * .038, 38), h * .055)
      ..lineTo(cx, h * .085)
      ..close();
    canvas.drawPath(flag, flagPen);
  }

  @override
  bool shouldRepaint(covariant HorizonMountainPainter oldDelegate) =>
      oldDelegate.opacity != opacity;
}
