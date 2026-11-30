import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';

import '../../core/academy/academy_graph_layout.dart';

/// Draws the prerequisite graph as layers of boxes with arrows. Read-only.
class DependencyGraphView extends StatelessWidget {
  const DependencyGraphView(
      {super.key, required this.nodes, required this.links});

  final List<Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> links;

  static const boxWidth = 190.0;
  static const boxHeight = 56.0;
  static const columnGap = 60.0;
  static const rowGap = 18.0;
  static const margin = 24.0;

  @override
  Widget build(BuildContext context) {
    final placed = AcademyGraphLayout.place(nodes, links);
    if (placed.isEmpty) {
      return const Center(
          child: HorizonInlineEmpty('لا توجد تبعيات بين العناصر بعد.'));
    }
    final titles = {
      for (final n in nodes) n['id'].toString(): n['title']?.toString() ?? ''
    };
    final layers =
        placed.values.map((p) => p.layer).reduce((a, b) => a > b ? a : b) + 1;
    final rows =
        placed.values.map((p) => p.row).reduce((a, b) => a > b ? a : b) + 1;
    final size = Size(
      margin * 2 + layers * boxWidth + (layers - 1) * columnGap,
      margin * 2 + rows * boxHeight + (rows - 1) * rowGap,
    );
    return InteractiveViewer(
      constrained: false,
      minScale: 0.5,
      maxScale: 2.5,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: CustomPaint(
          size: size,
          painter: _GraphPainter(
            placed: placed,
            titles: titles,
            links: links,
            colors: Theme.of(context).colorScheme,
            textStyle: Theme.of(context).textTheme.bodySmall ??
                const TextStyle(fontSize: 12),
          ),
        ),
      ),
    );
  }

  static Offset topLeft(({int layer, int row}) p) => Offset(
        margin + p.layer * (boxWidth + columnGap),
        margin + p.row * (boxHeight + rowGap),
      );
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.placed,
    required this.titles,
    required this.links,
    required this.colors,
    required this.textStyle,
  });

  final Map<String, ({int layer, int row})> placed;
  final Map<String, String> titles;
  final List<Map<String, dynamic>> links;
  final ColorScheme colors;
  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = colors.outline
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final arrowFill = Paint()..color = colors.outline;
    final box = Paint()..color = colors.surfaceContainerHighest;
    final border = Paint()
      ..color = colors.primary
      ..style = PaintingStyle.stroke;

    for (final l in links) {
      final from = placed[l['beforeId'].toString()];
      final to = placed[l['afterId'].toString()];
      if (from == null || to == null) continue;
      final a = DependencyGraphView.topLeft(from) +
          Offset(
              DependencyGraphView.boxWidth, DependencyGraphView.boxHeight / 2);
      final b = DependencyGraphView.topLeft(to) +
          Offset(0, DependencyGraphView.boxHeight / 2);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx + 24, a.dy, b.dx - 24, b.dy, b.dx, b.dy);
      canvas.drawPath(path, line);
      canvas.drawCircle(b, 3, arrowFill);
    }

    for (final entry in placed.entries) {
      final origin = DependencyGraphView.topLeft(entry.value);
      final rect = RRect.fromRectAndRadius(
        origin &
            const Size(
                DependencyGraphView.boxWidth, DependencyGraphView.boxHeight),
        const Radius.circular(10),
      );
      canvas.drawRRect(rect, box);
      canvas.drawRRect(rect, border);
      final text = TextPainter(
        text: TextSpan(
            text: titles[entry.key] ?? entry.key,
            style: textStyle.copyWith(color: colors.onSurface)),
        textDirection: TextDirection.rtl,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: DependencyGraphView.boxWidth - 16);
      text.paint(
          canvas,
          origin +
              Offset(8, (DependencyGraphView.boxHeight - text.height) / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) =>
      old.placed != placed || old.titles != titles || old.links != links;
}
