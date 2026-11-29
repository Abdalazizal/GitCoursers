import 'package:flutter/material.dart';

/// A fully scalable, native Flutter logo. No network, raster image, or
/// third-party font is needed. Its brand shapes are decorative; Semantics
/// exposes one stable Arabic name to assistive technology.
class AcademyBrandMark extends StatelessWidget {
  const AcademyBrandMark(
      {super.key, this.size = 44, this.showBackground = true});
  final double size;
  final bool showBackground;

  @override
  Widget build(BuildContext context) => Semantics(
      label: 'شعار أكاديمية الآفاق الذكية',
      image: true,
      child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
              painter: _HorizonMarkPainter(background: showBackground))));
}

class AcademyWordmark extends StatelessWidget {
  const AcademyWordmark({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      AcademyBrandMark(size: compact ? 35 : 43),
      const SizedBox(width: 10),
      Flexible(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(compact ? 'الآفاق الذكية' : 'أكاديمية الآفاق الذكية',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900, letterSpacing: -.4)),
            if (!compact)
              Text('SMART HORIZONS  •  ACADEMY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9,
                      letterSpacing: 1.1,
                      color: theme.colorScheme.primary)),
          ])),
    ]);
  }
}

class _HorizonMarkPainter extends CustomPainter {
  const _HorizonMarkPainter({required this.background});
  final bool background;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final rect = const Rect.fromLTWH(0, 0, 100, 100);
    if (background) {
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(24)),
          Paint()..color = const Color(0xFF173A56));
    }
    final ink = background ? const Color(0xFFF0F7FC) : const Color(0xFF345B75);
    const ice = Color(0xFF6BC4E5);
    final summit = Path()
      ..moveTo(16, 56)
      ..lineTo(42, 23)
      ..lineTo(54, 39)
      ..lineTo(65, 27)
      ..lineTo(85, 56);
    canvas.drawPath(
        summit,
        Paint()
          ..color = ice
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
    final left = Path()
      ..moveTo(16, 62)
      ..quadraticBezierTo(34, 57, 48, 69)
      ..lineTo(48, 85)
      ..quadraticBezierTo(34, 73, 16, 77)
      ..close();
    final right = Path()
      ..moveTo(84, 62)
      ..quadraticBezierTo(66, 57, 52, 69)
      ..lineTo(52, 85)
      ..quadraticBezierTo(66, 73, 84, 77)
      ..close();
    canvas.drawPath(left, Paint()..color = ink);
    canvas.drawPath(right, Paint()..color = ink);
    final star = Path()
      ..moveTo(74, 12)
      ..lineTo(77, 19)
      ..lineTo(84, 22)
      ..lineTo(77, 25)
      ..lineTo(74, 32)
      ..lineTo(71, 25)
      ..lineTo(64, 22)
      ..lineTo(71, 19)
      ..close();
    canvas.drawPath(star, Paint()..color = ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HorizonMarkPainter old) =>
      old.background != background;
}
