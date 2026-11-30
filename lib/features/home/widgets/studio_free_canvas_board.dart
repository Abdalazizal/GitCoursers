import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../../core/home/studio_free_canvas.dart';

/// The same deterministic canvas is used by the student and studio preview.
/// The studio has bounded drag handles; student tiles are non-editable.
class StudioFreeCanvasBoard extends StatefulWidget {
  const StudioFreeCanvasBoard(
      {super.key,
      required this.cards,
      required this.config,
      required this.device,
      required this.tileBuilder,
      this.layoutCards,
      this.onMove,
      this.onResize});
  final List<Map<String, dynamic>> cards;
  final List<Map<String, dynamic>>? layoutCards;
  final Object? config;
  final String device;
  final Widget Function(Map<String, dynamic> card) tileBuilder;
  final void Function(String id, int dx, int dy)? onMove;
  final void Function(String id, int dw, int dh)? onResize;

  @override
  State<StudioFreeCanvasBoard> createState() => _StudioFreeCanvasBoardState();
}

class _StudioFreeCanvasBoardState extends State<StudioFreeCanvasBoard> {
  final Map<String, Offset> _movement = {};
  final Map<String, Offset> _resizing = {};
  @override
  Widget build(BuildContext context) {
    final positions = StudioFreeCanvas.resolved(
        widget.layoutCards ?? widget.cards, widget.config, widget.device);
    final count = StudioFreeCanvas.columns(widget.device);
    final lastRow = positions.values.fold<int>(
        0,
        (previous, rect) => rect['y']! + rect['h']! > previous
            ? rect['y']! + rect['h']!
            : previous);
    return LayoutBuilder(builder: (context, constraints) {
      final unit = constraints.maxWidth / count;
      const inset = 5.0;
      return SizedBox(
          height: lastRow * StudioFreeCanvas.rowPixels,
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            for (final card in widget.cards)
              if (positions.containsKey(card['id'])) ...[
                Builder(builder: (context) {
                  final id = card['id'] as String;
                  final rect = positions[id]!;
                  final canEdit =
                      widget.onMove != null && card['locked'] != true;
                  return Positioned(
                    left: rect['x']! * unit + inset,
                    top: rect['y']! * StudioFreeCanvas.rowPixels + inset,
                    width: rect['w']! * unit - 2 * inset,
                    height: rect['h']! * StudioFreeCanvas.rowPixels - 2 * inset,
                    child: Column(children: [
                      if (widget.onMove != null)
                        SizedBox(
                            height: 40,
                            child: Row(children: [
                              Expanded(
                                  child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onPanStart: canEdit
                                          ? (_) => _movement[id] = Offset.zero
                                          : null,
                                      onPanUpdate: canEdit
                                          ? (details) => _movement[id] =
                                              (_movement[id] ?? Offset.zero) +
                                                  details.delta
                                          : null,
                                      onPanEnd: canEdit
                                          ? (_) {
                                              final delta =
                                                  _movement.remove(id) ??
                                                      Offset.zero;
                                              widget.onMove!(
                                                  id,
                                                  (delta.dx / unit).round(),
                                                  (delta.dy /
                                                          StudioFreeCanvas
                                                              .rowPixels)
                                                      .round());
                                            }
                                          : null,
                                      onPanCancel: () => _movement.remove(id),
                                      child: Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: Row(children: [
                                            Icon(
                                                canEdit
                                                    ? Icons.drag_indicator
                                                    : Icons.lock_outline,
                                                size: 18),
                                            Expanded(
                                                child: Text(
                                                    card['title'].toString(),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis))
                                          ])))),
                              if (canEdit)
                                PopupMenuButton<String>(
                                    tooltip: 'تعديل موقع وحجم البطاقة',
                                    icon: const Icon(Icons.aspect_ratio,
                                        size: 19),
                                    onSelected: (operation) {
                                      switch (operation) {
                                        case 'left':
                                          widget.onMove!(id, -1, 0);
                                          break;
                                        case 'right':
                                          widget.onMove!(id, 1, 0);
                                          break;
                                        case 'up':
                                          widget.onMove!(id, 0, -1);
                                          break;
                                        case 'down':
                                          widget.onMove!(id, 0, 1);
                                          break;
                                        case 'wide':
                                          widget.onResize?.call(id, 1, 0);
                                          break;
                                        case 'narrow':
                                          widget.onResize?.call(id, -1, 0);
                                          break;
                                        case 'tall':
                                          widget.onResize?.call(id, 0, 1);
                                          break;
                                        case 'short':
                                          widget.onResize?.call(id, 0, -1);
                                          break;
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                          PopupMenuItem(
                                              value: 'left',
                                              child: Text('يسار ←')),
                                          PopupMenuItem(
                                              value: 'right',
                                              child: Text('يمين →')),
                                          PopupMenuItem(
                                              value: 'up',
                                              child: Text('أعلى ↑')),
                                          PopupMenuItem(
                                              value: 'down',
                                              child: Text('أسفل ↓')),
                                          PopupMenuItem(
                                              value: 'wide',
                                              child: Text('توسيع')),
                                          PopupMenuItem(
                                              value: 'narrow',
                                              child: Text('تضييق')),
                                          PopupMenuItem(
                                              value: 'tall',
                                              child: Text('زيادة الارتفاع')),
                                          PopupMenuItem(
                                              value: 'short',
                                              child: Text('تقليل الارتفاع')),
                                        ]),
                            ])),
                      Expanded(
                          child: Stack(children: [
                        Positioned.fill(
                            child: ClipRRect(
                                borderRadius:
                                    AcademyDesignMetrics.scaled(context, 12),
                                child: SingleChildScrollView(
                                    child: widget.tileBuilder(card)))),
                        if (canEdit && widget.onResize != null)
                          PositionedDirectional(
                              bottom: 0,
                              end: 0,
                              child: Semantics(
                                  label: 'اسحب لتغيير عرض وارتفاع البطاقة',
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onPanStart: (_) =>
                                        _resizing[id] = Offset.zero,
                                    onPanUpdate: (details) => _resizing[id] =
                                        (_resizing[id] ?? Offset.zero) +
                                            details.delta,
                                    onPanEnd: (_) {
                                      final delta =
                                          _resizing.remove(id) ?? Offset.zero;
                                      final dw = (delta.dx / unit).round();
                                      final dh = (delta.dy /
                                              StudioFreeCanvas.rowPixels)
                                          .round();
                                      if (dw != 0 || dh != 0) {
                                        widget.onResize!(id, dw, dh);
                                      }
                                    },
                                    onPanCancel: () => _resizing.remove(id),
                                    child: Container(
                                        width: 44,
                                        height: 44,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHigh,
                                            borderRadius:
                                                AcademyDesignMetrics.scaled(
                                                    context, 8)),
                                        child: const Icon(Icons.open_in_full,
                                            size: 20)),
                                  ))),
                      ])),
                    ]),
                  );
                }),
              ],
          ]));
    });
  }
}
