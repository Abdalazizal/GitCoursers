import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';

/// Interactive, local-only time canvas: dragging creates a candidate position.
/// The parent validates it and submits a governed proposal; this widget never
/// writes Firestore records or changes an approved timetable directly.
class AcademyTimetableGrid extends StatelessWidget {
  const AcademyTimetableGrid(
      {super.key,
      required this.slots,
      required this.stepSeconds,
      required this.editable,
      required this.onMove,
      required this.onResize,
      required this.onEdit,
      this.fullDay = false});
  final List<Map<String, dynamic>> slots;
  final int stepSeconds;
  final bool editable, fullDay;
  final void Function(String id, String track, int startSecond) onMove;
  final void Function(String id, int deltaSeconds) onResize;
  final void Function(Map<String, dynamic> slot) onEdit;

  static const _laneWidth = 196.0;
  static const _hourWidth = 78.0;
  static const _rowHeight = 45.0;
  static const _headingHeight = 48.0;
  static const _tints = <String, Color>{
    'navy': Color(0xFF20375E),
    'gold': Color(0xFFC19A48),
    'violet': Color(0xFF7A58A8),
    'teal': Color(0xFF188B89),
    'blue': Color(0xFF4684DA),
    'green': Color(0xFF3F966F),
    'amber': Color(0xFFCA872E),
    'rose': Color(0xFFBC6886),
    'slate': Color(0xFF64748B),
  };
  String _clock(int s) => '${(s ~/ 3600).toString().padLeft(2, '0')}:'
      '${((s % 3600) ~/ 60).toString().padLeft(2, '0')}:'
      '${(s % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final lanes = <String>{
      'main',
      ...slots.map((s) => '${s['track'] ?? 'main'}')
    }.toList()
      ..sort();
    int first = fullDay ? 0 : 6 * 3600;
    int last = fullDay ? 86400 : 22 * 3600;
    for (final slot in slots) {
      final a = (slot['startSecond'] as num?)?.toInt() ?? 0;
      final b = (slot['endSecond'] as num?)?.toInt() ?? 0;
      if (a < first) first = (a ~/ stepSeconds) * stepSeconds;
      if (b > last) last = ((b + stepSeconds - 1) ~/ stepSeconds) * stepSeconds;
    }
    last = last.clamp(0, 86400).toInt();
    final rows = ((last - first) / stepSeconds).ceil();
    final chartWidth = _hourWidth + lanes.length * _laneWidth;
    final chartHeight = _headingHeight + rows * _rowHeight;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
              'اضغط مطولًا على النشاط ثم اسحبه إلى وقت أو مسار آخر. '
              'تعتمد دقة التحريك على الشبكة المختارة؛ التحرير النصي يظل دقيقًا حتى الثانية.',
              style: Theme.of(context).textTheme.bodySmall)),
      Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            height: 480,
            decoration: BoxDecoration(
                borderRadius: AcademyDesignMetrics.scaled(context, 14),
                border: Border.all(color: Theme.of(context).dividerColor)),
            child: ClipRRect(
                borderRadius: AcademyDesignMetrics.scaled(context, 14),
                child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                        width: chartWidth,
                        child: SingleChildScrollView(
                            child: SizedBox(
                                height: chartHeight,
                                child: Stack(children: [
                                  Positioned(
                                      top: 0,
                                      left: 0,
                                      width: chartWidth,
                                      child: Row(children: [
                                        const SizedBox(
                                            width: _hourWidth,
                                            height: _headingHeight,
                                            child:
                                                Center(child: Text('الوقت'))),
                                        for (final lane in lanes)
                                          SizedBox(
                                              width: _laneWidth,
                                              height: _headingHeight,
                                              child: Center(
                                                  child: Text(
                                                      lane == 'main'
                                                          ? 'المسار الرئيسي'
                                                          : lane,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          fontWeight: FontWeight
                                                              .w700)))),
                                      ])),
                                  for (var i = 0; i < rows; i++)
                                    Positioned(
                                        left: 0,
                                        top: _headingHeight + i * _rowHeight,
                                        width: chartWidth,
                                        height: _rowHeight,
                                        child: Row(children: [
                                          Container(
                                              width: _hourWidth,
                                              alignment: Alignment.topCenter,
                                              decoration: BoxDecoration(
                                                  border: Border(
                                                      top: BorderSide(
                                                          color: Theme.of(
                                                                  context)
                                                              .dividerColor))),
                                              child: Text(
                                                  _clock(
                                                      first + i * stepSeconds),
                                                  style: const TextStyle(
                                                      fontSize: 11))),
                                          for (final lane in lanes)
                                            DragTarget<String>(
                                              onWillAcceptWithDetails: (_) =>
                                                  editable,
                                              onAcceptWithDetails: (details) =>
                                                  onMove(details.data, lane,
                                                      first + i * stepSeconds),
                                              builder: (context, candidates,
                                                      rejected) =>
                                                  Container(
                                                width: _laneWidth,
                                                height: _rowHeight,
                                                decoration: BoxDecoration(
                                                    color: candidates.isNotEmpty
                                                        ? const Color(
                                                            0x226A2DBB)
                                                        : (i.isEven
                                                            ? const Color(
                                                                0x0B64748B)
                                                            : null),
                                                    border: Border(
                                                        left: BorderSide(
                                                            color: Theme.of(
                                                                    context)
                                                                .dividerColor),
                                                        top: BorderSide(
                                                            color: Theme.of(
                                                                    context)
                                                                .dividerColor))),
                                              ),
                                            ),
                                        ])),
                                  for (final slot in slots)
                                    if ((slot['startSecond'] as num).toInt() >=
                                            first &&
                                        (slot['startSecond'] as num).toInt() <
                                            last)
                                      Positioned(
                                        left: _hourWidth +
                                            lanes.indexOf('${slot['track']}') *
                                                _laneWidth +
                                            5,
                                        top: _headingHeight +
                                            ((slot['startSecond'] as num)
                                                        .toInt() -
                                                    first) /
                                                stepSeconds *
                                                _rowHeight +
                                            2,
                                        width: _laneWidth - 10,
                                        height: (((slot['endSecond'] as num)
                                                            .toInt() -
                                                        (slot['startSecond']
                                                                as num)
                                                            .toInt()) /
                                                    stepSeconds *
                                                    _rowHeight -
                                                4)
                                            .clamp(62.0, chartHeight)
                                            .toDouble(),
                                        child: LongPressDraggable<String>(
                                          data: '${slot['id']}',
                                          maxSimultaneousDrags:
                                              editable ? 1 : 0,
                                          feedback: Material(
                                              color: Colors.transparent,
                                              child: SizedBox(
                                                  width: _laneWidth - 10,
                                                  child: _activity(
                                                      context, slot,
                                                      dragging: true))),
                                          childWhenDragging: Opacity(
                                              opacity: .2,
                                              child: _activity(context, slot)),
                                          child: _activity(context, slot),
                                        ),
                                      ),
                                ])))))),
          )),
    ]);
  }

  Widget _activity(BuildContext context, Map<String, dynamic> slot,
      {bool dragging = false}) {
    final color = _tints['${slot['color']}'] ?? _tints['navy']!;
    return Material(
      elevation: dragging ? 6 : 1,
      borderRadius: AcademyDesignMetrics.scaled(context, 9),
      color: color.withValues(alpha: .95),
      child: Directionality(
          textDirection: TextDirection.rtl,
          child: InkWell(
              onTap: editable ? () => onEdit(slot) : null,
              borderRadius: AcademyDesignMetrics.scaled(context, 9),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${slot['title']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12)),
                      Text(
                          '${_clock((slot['startSecond'] as num).toInt())} – '
                          '${_clock((slot['endSecond'] as num).toInt())}',
                          maxLines: 1,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 10)),
                      if (editable && !dragging)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          InkWell(
                              onTap: () =>
                                  onResize('${slot['id']}', -stepSeconds),
                              child: const Icon(Icons.remove_circle_outline,
                                  color: Colors.white, size: 19)),
                          const SizedBox(width: 10),
                          InkWell(
                              onTap: () =>
                                  onResize('${slot['id']}', stepSeconds),
                              child: const Icon(Icons.add_circle_outline,
                                  color: Colors.white, size: 19)),
                          const Spacer(),
                          const Icon(Icons.open_with,
                              color: Colors.white70, size: 17),
                        ]),
                    ]),
              ))),
    );
  }
}
