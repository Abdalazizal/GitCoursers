import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../core/errors/academy_error_text.dart';

/// Free canvas (visualization only). Every proposed edge still enters the normal
/// server-reviewed policy editor; dragging never unlocks an academic resource.
class AcademyPrerequisiteGraph extends StatefulWidget {
  const AcademyPrerequisiteGraph(
      {super.key,
      required this.policies,
      required this.nameFor,
      this.onDraftLink,
      this.loadLayout,
      this.saveLayout});
  final List<Map<String, dynamic>> policies;
  final String Function(String type, String id) nameFor;
  final Future<void> Function(String source, String target)? onDraftLink;
  final Future<Map<String, dynamic>> Function()? loadLayout;
  final Future<Map<String, dynamic>> Function(
      Map<String, dynamic> points, int revision)? saveLayout;
  @override
  State<AcademyPrerequisiteGraph> createState() =>
      _AcademyPrerequisiteGraphState();
}

class _GraphEdge {
  const _GraphEdge(this.from, this.to);
  final String from, to;
}

class _AcademyPrerequisiteGraphState extends State<AcademyPrerequisiteGraph> {
  final Map<String, Offset> _points = {};
  final List<Map<String, Offset>> _undo = [], _redo = [];
  final TransformationController _transform = TransformationController();
  bool _connecting = false, _working = false;
  String? _source, _error;
  int _revision = 0;
  static const double _width = 206, _height = 72;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _snapshot() {
    _undo.add(Map<String, Offset>.from(_points));
    if (_undo.length > 35) _undo.removeAt(0);
    _redo.clear();
  }

  void _undoMove() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(Map<String, Offset>.from(_points));
      _points
        ..clear()
        ..addAll(_undo.removeLast());
    });
  }

  void _redoMove() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(Map<String, Offset>.from(_points));
      _points
        ..clear()
        ..addAll(_redo.removeLast());
    });
  }

  Future<void> _load() async {
    if (widget.loadLayout == null) return;
    setState(() => _working = true);
    try {
      final result = await widget.loadLayout!();
      final raw = result['points'];
      if (!mounted) return;
      setState(() {
        _revision = (result['revision'] as num?)?.toInt() ?? 0;
        if (raw is Map) {
          for (final entry in raw.entries) {
            if (entry.value is! Map) continue;
            final v = entry.value as Map;
            final x = v['x'], y = v['y'];
            if (x is num &&
                y is num &&
                x >= 0 &&
                y >= 0 &&
                x <= 6000 &&
                y <= 6000) {
              _points['${entry.key}'] = Offset(x.toDouble(), y.toDouble());
            }
          }
        }
        _undo.clear();
        _redo.clear();
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل توزيع الرسم: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _save() async {
    if (widget.saveLayout == null || _working) return;
    setState(() => _working = true);
    try {
      final payload = <String, dynamic>{};
      for (final entry in _points.entries) {
        payload[entry.key] = {
          'x': entry.value.dx.round().clamp(0, 6000),
          'y': entry.value.dy.round().clamp(0, 6000)
        };
      }
      final result = await widget.saveLayout!(payload, _revision);
      if (mounted) {
        setState(() {
          _revision = (result['revision'] as num).toInt();
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'لم يُحفظ الرسم: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _select(String key) async {
    if (!_connecting) return;
    if (_source == null) {
      setState(() => _source = key);
      return;
    }
    final prior = _source!;
    setState(() {
      _source = null;
      _connecting = false;
    });
    if (prior == key) return;
    if (!prior.startsWith('lesson:') || !key.startsWith('lesson:')) {
      setState(() => _error =
          'الربط بالسحب متاح للدروس فقط. للوحدات والدورات استخدم محرر الشروط.');
      return;
    }
    try {
      await widget.onDraftLink?.call(prior.substring(7), key.substring(7));
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  Map<String, Offset> _automatic(List<String> nodes, List<_GraphEdge> links) {
    final levels = {for (final n in nodes) n: 0};
    for (var n = 0; n < nodes.length; n++) {
      var changed = false;
      for (final edge in links) {
        final level = math.min(nodes.length, (levels[edge.from] ?? 0) + 1);
        if ((levels[edge.to] ?? 0) < level) {
          levels[edge.to] = level;
          changed = true;
        }
      }
      if (!changed) break;
    }
    final groups = <int, List<String>>{};
    for (final node in nodes) {
      groups.putIfAbsent(levels[node] ?? 0, () => []).add(node);
    }
    final result = <String, Offset>{};
    for (final e in groups.entries) {
      for (var i = 0; i < e.value.length; i++) {
        result[e.value[i]] = Offset(18 + e.key * 246.0, 18 + i * 100.0);
      }
    }
    return result;
  }

  String _name(String node) {
    final pos = node.indexOf(':');
    return pos < 0
        ? node
        : widget.nameFor(node.substring(0, pos), node.substring(pos + 1));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final links = <_GraphEdge>[], keys = <String>{};
    for (final policy
        in widget.policies.where((p) => p['status'] == 'published')) {
      final target = '${policy['targetType']}:${policy['targetId']}';
      keys.add(target);
      for (final c in (policy['conditions'] as List? ?? const [])) {
        if (c is! Map ||
            !const {'lesson', 'unit', 'course'}.contains(c['type'])) {
          continue;
        }
        final source = '${c['type']}:${c['id']}';
        keys.add(source);
        links.add(_GraphEdge(source, target));
      }
    }
    final nodes = keys.toList()..sort();
    if (nodes.isEmpty) {
      return const Card(
          child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                  'لا توجد علاقات منشورة في الصفحات المحملة. أنشئ السياسات أولًا.')));
    }
    final auto = _automatic(nodes, links);
    for (final entry in auto.entries) {
      _points.putIfAbsent(entry.key, () => entry.value);
    }
    final worldWidth = math.max(850.0,
        _points.values.map((e) => e.dx + _width + 24).fold(0.0, math.max));
    final worldHeight = math.max(500.0,
        _points.values.map((e) => e.dy + _height + 24).fold(0.0, math.max));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text(
          'مصمم العلاقات الحر: حرّك البطاقات باللمس، كبّر المخطط، وتراجع عن التغييرات. '
          'توزيع البطاقات بصري ولا يغير حق الوصول.'),
      const SizedBox(height: 8),
      HorizonFlow(spacing: 7, runSpacing: 7, children: [
        OutlinedButton.icon(
            onPressed: _working || _undo.isEmpty ? null : _undoMove,
            icon: const Icon(Icons.undo),
            label: const Text('تراجع')),
        OutlinedButton.icon(
            onPressed: _working || _redo.isEmpty ? null : _redoMove,
            icon: const Icon(Icons.redo),
            label: const Text('إعادة')),
        OutlinedButton.icon(
            onPressed: _working
                ? null
                : () {
                    _snapshot();
                    setState(() {
                      _points
                        ..clear()
                        ..addAll(auto);
                    });
                  },
            icon: const Icon(Icons.auto_fix_high),
            label: const Text('ترتيب تلقائي')),
        OutlinedButton.icon(
            onPressed: _working
                ? null
                : () {
                    setState(() {
                      _connecting = !_connecting;
                      _source = null;
                    });
                  },
            icon: const Icon(Icons.add_link),
            label: Text(_connecting ? 'إلغاء الربط' : 'إنشاء رابط')),
        FilledButton.icon(
            onPressed: _working ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: const Text('حفظ التوزيع السحابي')),
      ]),
      if (_connecting)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Text(_source == null
                ? 'اضغط على درس المتطلب ثم الدرس الهدف لإنشاء مسودة'
                : 'اختر الدرس الهدف')),
      if (_working) const LinearProgressIndicator(),
      if (_error != null)
        Text(_error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      const SizedBox(height: 8),
      SizedBox(
          height: 500,
          child: Container(
              decoration: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  border: Border.all(color: scheme.outlineVariant),
                  borderRadius: AcademyDesignMetrics.scaled(context, 16)),
              child: InteractiveViewer(
                  transformationController: _transform,
                  minScale: 0.22,
                  maxScale: 3.0,
                  boundaryMargin: const EdgeInsets.all(130),
                  constrained: false,
                  child: SizedBox(
                      width: worldWidth,
                      height: worldHeight,
                      child: Stack(children: [
                        Positioned.fill(
                            child: CustomPaint(
                                painter: _GraphPainter(
                                    _points, links, scheme.primary))),
                        for (final node in nodes)
                          Positioned(
                              key: ValueKey(node),
                              left: _points[node]!.dx,
                              top: _points[node]!.dy,
                              child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onPanStart: (_) {
                                    _snapshot();
                                  },
                                  onPanUpdate: (details) {
                                    final scale =
                                        _transform.value.getMaxScaleOnAxis();
                                    setState(() {
                                      final old = _points[node]!;
                                      _points[node] = Offset(
                                          (old.dx + details.delta.dx / scale)
                                              .clamp(0, 6000)
                                              .toDouble(),
                                          (old.dy + details.delta.dy / scale)
                                              .clamp(0, 6000)
                                              .toDouble());
                                    });
                                  },
                                  onTap: () => _select(node),
                                  child: Semantics(
                                      label: '${_name(node)} — اسحب للتحريك',
                                      button: true,
                                      child: Container(
                                          width: _width,
                                          height: _height,
                                          padding: const EdgeInsets.all(10),
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              color: node == _source
                                                  ? scheme.primaryContainer
                                                  : scheme.surface,
                                              borderRadius:
                                                  AcademyDesignMetrics.scaled(
                                                      context, 12),
                                              border: Border.all(
                                                  color: scheme.primary,
                                                  width: 1.6),
                                              boxShadow: [
                                                BoxShadow(
                                                    color: scheme.shadow
                                                        .withValues(alpha: .1),
                                                    blurRadius: 6)
                                              ]),
                                          child: Text(_name(node),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                  color: node == _source
                                                      ? scheme.onPrimaryContainer
                                                      : scheme.onSurface,
                                                  fontWeight: FontWeight.bold))))))
                      ]))))),
      const SizedBox(height: 8),
      Text(
          '${nodes.length} عنصرًا • ${links.length} علاقة • من السياسات المنشورة المحملة فقط',
          style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter(this.positions, this.edges, this.color);
  final Map<String, Offset> positions;
  final List<_GraphEdge> edges;

  /// Edge colour from the theme, so the graph follows light/dark modes.
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    final tip = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final edge in edges) {
      final a = positions[edge.from], b = positions[edge.to];
      if (a == null || b == null) continue;
      final from = Offset(a.dx + 206, a.dy + 36), to = Offset(b.dx, b.dy + 36);
      canvas.drawPath(
          Path()
            ..moveTo(from.dx, from.dy)
            ..cubicTo(from.dx + 35, from.dy, to.dx - 35, to.dy, to.dx, to.dy),
          ink);
      canvas.drawPath(
          Path()
            ..moveTo(to.dx, to.dy)
            ..lineTo(to.dx - 9, to.dy - 5)
            ..lineTo(to.dx - 9, to.dy + 5)
            ..close(),
          tip);
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter oldDelegate) => true;
}
