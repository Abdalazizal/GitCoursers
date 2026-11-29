import '../../../core/home/studio_component_canvas.dart';
import 'studio_component_canvas_view.dart';
import 'package:flutter/material.dart';
import '../../../core/home/studio_component_layout.dart';

/// Real dashboard renderer shared by all cards: grid fallback is responsive,
/// and no rich component content is duplicated when switching display sizes.
class StudioComponentLayoutView extends StatelessWidget {
  const StudioComponentLayoutView(
      {super.key,
      required this.components,
      required this.mode,
      required this.builder,
      this.canvasLayouts,
      this.device = 'phone'});
  final List<Map<String, dynamic>> components;
  final String mode;
  final Object? canvasLayouts;
  final String device;
  final Widget Function(Map<String, dynamic> component) builder;

  @override
  Widget build(BuildContext context) {
    if (StudioComponentCanvas.enabled(canvasLayouts, device)) {
      return StudioComponentCanvasView(
          components: components,
          layouts: canvasLayouts,
          device: device,
          builder: builder);
    }
    return LayoutBuilder(builder: (ctx, box) {
      final columns = StudioComponentLayout.columns(mode, box.maxWidth);
      final rows = StudioComponentLayout.rows(components, columns);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) ...[
          if (rowIndex > 0) const SizedBox(height: 10),
          if (columns == 1)
            builder(components[rows[rowIndex].single.index])
          else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < rows[rowIndex].length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                    flex: rows[rowIndex][i].span,
                    child: builder(components[rows[rowIndex][i].index])),
              ],
              if (rows[rowIndex].fold<int>(0, (n, c) => n + c.span) < columns)
                Expanded(
                    flex: columns -
                        rows[rowIndex].fold<int>(0, (n, c) => n + c.span),
                    child: const SizedBox.shrink()),
            ]),
        ],
      ]);
    });
  }
}
