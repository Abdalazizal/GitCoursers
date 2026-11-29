import 'package:flutter/material.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../app/horizon_theme_extension.dart';
import '../network_topology_screen.dart';

/// Fixed teaching topology beside the editor. It is not real network telemetry.
/// The button opens the already-existing interactive local topology simulator.
class ReferenceNetworkPreview extends StatelessWidget {
  const ReferenceNetworkPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = HorizonThemeExtension.of(context);
    final teal = theme.colorScheme.primary;
    final gold = ext.accent;
    return HorizonPanel(
        padding: const EdgeInsets.all(13),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const HorizonSectionHeader(
              title: 'مخطط الشبكة',
              subtitle: 'طوبولوجيا تدريبية — ليست شبكة متصلة',
              icon: Icons.hub_outlined),
          const SizedBox(height: 4),
          SizedBox(
              height: 247,
              child: LayoutBuilder(builder: (context, bounds) {
                final w = bounds.maxWidth;
                return Stack(children: [
                  Positioned.fill(
                      child: CustomPaint(
                          painter: _NetworkLinks(
                              color: teal.withValues(alpha: .78), gold: gold))),
                  _node(w, .50, .12, Icons.cloud_outlined, 'الإنترنت', gold),
                  _node(w, .50, .39, Icons.router_outlined, 'الموجّه', teal),
                  _node(w, .25, .64, Icons.security_outlined, 'جدار الحماية',
                      gold),
                  _node(
                      w, .72, .64, Icons.device_hub_outlined, 'المبدّل', teal),
                  _node(w, .30, .90, Icons.computer_outlined, 'جهاز A', teal),
                  _node(w, .72, .90, Icons.computer_outlined, 'جهاز B', teal),
                ]);
              })),
          const SizedBox(height: 7),
          const Text(
              'العقد المعروضة نموذج تعليمي ثابت. افتح المحاكي لتعديل الطوبولوجيا واختبار الحزم محليًا.',
              style: TextStyle(fontSize: 11)),
          const SizedBox(height: 9),
          OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => const NetworkTopologyScreen())),
              icon: const Icon(Icons.open_in_new_outlined),
              label: const Text('فتح محاكي الشبكات')),
        ]));
  }

  Widget _node(double width, double x, double y, IconData icon, String label,
      Color accent) {
    const nodeWidth = 105.0;
    return Positioned(
        left: (width * x - nodeWidth / 2)
            .clamp(0.0, width > nodeWidth ? width - nodeWidth : 0.0),
        top: (247 * y - 21).clamp(0.0, 205.0),
        child: Semantics(
            label: label,
            child: Container(
                width: nodeWidth,
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                    color: accent.withValues(alpha: .13),
                    border: Border.all(color: accent.withValues(alpha: .65)),
                    borderRadius: BorderRadius.circular(12)),
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, size: 17, color: accent),
                  const SizedBox(width: 4),
                  Flexible(
                      child: Text(label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 10, fontWeight: FontWeight.w700))),
                ]))));
  }
}

class _NetworkLinks extends CustomPainter {
  const _NetworkLinks({required this.color, required this.gold});
  final Color color, gold;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = color;
    final a = Offset(size.width * .50, size.height * .12);
    final b = Offset(size.width * .50, size.height * .39);
    final c = Offset(size.width * .25, size.height * .64);
    final d = Offset(size.width * .72, size.height * .64);
    final e = Offset(size.width * .30, size.height * .90);
    final f = Offset(size.width * .72, size.height * .90);
    canvas.drawLine(a, b, p);
    canvas.drawLine(b, c, p..color = gold);
    canvas.drawLine(b, d, p..color = color);
    canvas.drawLine(c, e, p);
    canvas.drawLine(d, f, p);
    for (final point in [a, b, c, d, e, f]) {
      canvas.drawCircle(point, 3, Paint()..color = gold);
    }
  }

  @override
  bool shouldRepaint(covariant _NetworkLinks old) =>
      color != old.color || gold != old.gold;
}
