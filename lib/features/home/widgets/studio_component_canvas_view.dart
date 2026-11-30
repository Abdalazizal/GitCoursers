import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../core/home/studio_component_canvas.dart';

/// Reads the same per-device positions in the editor and student dashboard.
/// Free positioning is card-relative; content is clipped inside each tile.
class StudioComponentCanvasView extends StatelessWidget {
  const StudioComponentCanvasView(
      {super.key,
      required this.components,
      required this.layouts,
      required this.device,
      required this.builder,
      this.onMove,
      this.onResize});

  final List<Map<String, dynamic>> components;
  final Object? layouts;
  final String device;
  final Widget Function(Map<String, dynamic>) builder;
  final void Function(int index, int dx, int dy)? onMove;
  final void Function(int index, int dw, int dh)? onResize;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (ctx, bounds) {
        final available = bounds.maxWidth.isFinite && bounds.maxWidth > 0
            ? bounds.maxWidth
            : MediaQuery.sizeOf(context).width;
        final positions =
            StudioComponentCanvas.resolved(components.length, layouts, device);
        final height = available *
            StudioComponentCanvas.bottom(components.length, layouts, device) /
            1000;
        return SizedBox(
            width: available,
            height: height,
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              for (var index = 0; index < components.length; index++)
                if (components[index]['visible'] != false &&
                    positions.containsKey(index))
                  Positioned(
                    left: available * positions[index]!['x']! / 1000,
                    top: available * positions[index]!['y']! / 1000,
                    width: available * positions[index]!['w']! / 1000,
                    height: available * positions[index]!['h']! / 1000,
                    child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: ClipRRect(
                            borderRadius:
                                AcademyDesignMetrics.scaled(context, 8),
                            child: Material(
                              color: onMove == null
                                  ? Colors.transparent
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                              child: Stack(children: [
                                Positioned.fill(
                                    child: ClipRect(
                                        child: SingleChildScrollView(
                                            primary: false,
                                            child:
                                                builder(components[index])))),
                                if (onMove != null)
                                  Positioned(
                                      top: 0,
                                      right: 0,
                                      child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onPanUpdate: (detail) => onMove!(
                                              index,
                                              (detail.delta.dx *
                                                      1000 /
                                                      available)
                                                  .round(),
                                              (detail.delta.dy *
                                                      1000 /
                                                      available)
                                                  .round()),
                                          child: const Tooltip(
                                              message: 'اسحب المكون لنقله',
                                              child: Icon(
                                                  Icons.open_with_rounded,
                                                  size: 27)))),
                                if (onResize != null)
                                  Positioned(
                                      bottom: 0,
                                      right: 0,
                                      child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onPanUpdate: (detail) => onResize!(
                                              index,
                                              (detail.delta.dx *
                                                      1000 /
                                                      available)
                                                  .round(),
                                              (detail.delta.dy *
                                                      1000 /
                                                      available)
                                                  .round()),
                                          child: const Tooltip(
                                              message:
                                                  'اسحب لتغيير أبعاد المكون',
                                              child: Icon(
                                                  Icons.aspect_ratio_outlined,
                                                  size: 25)))),
                              ]),
                            ))),
                  ),
            ]));
      });
}
