import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_select_field.dart';
import 'dart:async';
import '../../app/widgets/horizon_motion_list.dart';
import 'dart:math' as math;
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../../core/labs/science_models.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Physics and mathematics experiments with a real equation-driven plot.
/// Results are educational calculations, not physical sensor measurements.
class ScienceLabScreen extends StatefulWidget {
  const ScienceLabScreen({super.key, required this.store, this.entryTitle});
  final LocalStore store;
  final String? entryTitle;
  @override
  State<ScienceLabScreen> createState() => _ScienceLabScreenState();
}

class _ScienceLabScreenState extends State<ScienceLabScreen> {
  String mode = 'motion';
  double initialVelocity = 5, acceleration = 2, seconds = 10;
  double slope = 2, intercept = 1, minX = -10, maxX = 10;
  List<Map<String, dynamic>> history = [];
  String? rawHistory;
  String? readError;
  bool saving = false;
  Timer? _playbackTimer;
  int frame = 50;
  String? comparisonId;

  @override
  void dispose() {
    _playbackTimer?.cancel();
    super.dispose();
  }

  void _stopPlayback() {
    _playbackTimer?.cancel();
    _playbackTimer = null;
  }

  void _resetPlayback() {
    _stopPlayback();
    setState(() => frame = 0);
  }

  void _stepPlayback() {
    _stopPlayback();
    setState(() => frame = math.min(50, frame + 1));
  }

  void _togglePlayback() {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _stopPlayback();
      setState(() => frame = 50);
      return;
    }
    if (_playbackTimer != null) {
      _stopPlayback();
      setState(() {});
      return;
    }
    if (frame >= 50) frame = 0;
    _playbackTimer = Timer.periodic(const Duration(milliseconds: 80), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => frame = math.min(50, frame + 1));
      if (frame == 50) {
        timer.cancel();
        _playbackTimer = null;
      }
    });
    setState(() {});
  }

  void _changeParameter(VoidCallback change) {
    _stopPlayback();
    setState(() {
      change();
      frame = 50;
    });
  }

  Future<void> _exportCsv() async {
    try {
      final csv = ScienceModels.measurementsCsv(mode, parameters);
      await Clipboard.setData(ClipboardData(text: '\uFEFF$csv'));
      _notice('نُسخت جميع نقاط القياس المحسوبة (51) بصيغة CSV');
    } catch (e) {
      _notice('تعذر تصدير القياسات: ${describeError(e)}');
    }
  }

  @override
  void initState() {
    super.initState();
    try {
      history = widget.store.readRecords(ScienceModels.key);
      rawHistory = widget.store.read(ScienceModels.key);
      final errors = ScienceModels.validateExperiments(history);
      if (errors.isNotEmpty) throw FormatException(errors.first);
    } catch (e) {
      history = [];
      readError =
          'تعذر قراءة التجارب: ${describeError(e)}. لن نستبدل البيانات المتضررة.';
    }
  }

  Map<String, double> get parameters => mode == 'motion'
      ? {
          'initialVelocity': initialVelocity,
          'acceleration': acceleration,
          'seconds': seconds,
        }
      : {
          'slope': slope,
          'intercept': intercept,
          'minX': minX,
          'maxX': maxX,
        };

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _save() async {
    if (saving || readError != null) return;
    final time = DateTime.now();
    final experiment = ScienceModels.buildExperiment(
        id: 'science_${time.microsecondsSinceEpoch}',
        mode: mode,
        parameters: parameters,
        now: time);
    final next = [experiment, ...history];
    setState(() => saving = true);
    try {
      await widget.store.writeRecordsBatch({ScienceModels.key: next},
          expectedRaw: {ScienceModels.key: rawHistory});
      if (mounted) {
        setState(() {
          history = next;
          rawHistory = widget.store.read(ScienceModels.key);
        });
      }
      _notice('حُفظت التجربة الرياضية في سجلك المحلي');
    } catch (e) {
      _notice('تعذر الحفظ: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _archive(Map<String, dynamic> row) async {
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إزالة نتيجة التجربة؟'),
                content: const Text(
                    'لن تتغير الحسابات أو بقية التجارب. استخدم نسخة احتياطية إذا احتجت استرجاع النتيجة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (accepted != true || !mounted) return;
    final next = history.where((e) => e['id'] != row['id']).toList();
    setState(() => saving = true);
    try {
      await widget.store.writeRecordsBatch({ScienceModels.key: next},
          expectedRaw: {ScienceModels.key: rawHistory});
      if (mounted) {
        setState(() {
          history = next;
          rawHistory = widget.store.read(ScienceModels.key);
        });
      }
    } catch (e) {
      _notice('تعذر الحذف: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _restore(Map<String, dynamic> item) {
    final raw = Map<String, dynamic>.from(item['parameters'] as Map);
    setState(() {
      _stopPlayback();
      frame = 50;
      mode = item['mode'] as String;
      if (mode == 'motion') {
        initialVelocity = (raw['initialVelocity'] as num).toDouble();
        acceleration = (raw['acceleration'] as num).toDouble();
        seconds = (raw['seconds'] as num).toDouble();
      } else {
        slope = (raw['slope'] as num).toDouble();
        intercept = (raw['intercept'] as num).toDouble();
        minX = (raw['minX'] as num).toDouble();
        maxX = (raw['maxX'] as num).toDouble();
      }
    });
  }

  Widget _control(String label, double current, double min, double max,
          String unit, ValueChanged<double> change) =>
      HorizonPanel(
          padding: EdgeInsets.zero,
          child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$label: ${current.toStringAsFixed(1)} $unit'),
                    Slider(
                        value: current.clamp(min, max).toDouble(),
                        min: min,
                        max: max,
                        divisions: 100,
                        label: '${current.toStringAsFixed(1)} $unit',
                        onChanged: change),
                  ])));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final motion = mode == 'motion'
        ? ScienceModels.motion(
            initialVelocity: initialVelocity,
            acceleration: acceleration,
            seconds: seconds)
        : null;
    final linear = mode == 'linear'
        ? ScienceModels.linear(
            slope: slope, intercept: intercept, minX: minX, maxX: maxX)
        : null;
    final points = motion?.points ?? linear!.points;
    return Scaffold(
        appBar: AcademyAppBar(
            title:
                Text(widget.entryTitle ?? 'مختبر التحديات العلمية التفاعلية')),
        body: HorizonListView
            .children(padding: const EdgeInsets.all(16), children: [
          HorizonPanel(
              padding: EdgeInsets.zero,
              variant: HorizonPanelVariant.filled,
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('جرّب الفرضية وراقب الرسم',
                            style: theme.textTheme.headlineSmall),
                        const SizedBox(height: 5),
                        const Text(
                            'تجارب مبنية على معادلات حقيقية مع حدود مدخلات معلومة. '
                            'لا تعد نموذجاً لكل ظواهر العالم الواقعي.'),
                      ]))),
          if (readError != null)
            HorizonListRow(
                leading: const Icon(Icons.warning_amber_outlined),
                title: Text(readError!)),
          SegmentedButton<String>(
              segments: const <ButtonSegment<String>>[
                ButtonSegment(
                    value: 'motion',
                    label: Text('الحركة في خط مستقيم'),
                    icon: Icon(Icons.directions_run_outlined)),
                ButtonSegment(
                    value: 'linear',
                    label: Text('الدالة الخطية'),
                    icon: Icon(Icons.functions_outlined)),
              ],
              selected: {
                mode
              },
              onSelectionChanged: (set) => _changeParameter(() {
                    mode = set.first;
                    comparisonId = null;
                  })),
          const SizedBox(height: 10),
          if (mode == 'motion') ...[
            const HorizonPanel(
                child: Text(
                    'نموذج حركة بتسارع ثابت: x(t) = v₀t + ½at²  |  v(t) = v₀ + at\n'
                    'الزمن بالثواني، الإزاحة بالمتر، والسرعة م/ث. إهمال الاحتكاك.')),
            _control('السرعة الابتدائية', initialVelocity, -100, 100, 'م/ث',
                (v) => _changeParameter(() => initialVelocity = v)),
            _control('التسارع الثابت', acceleration, -20, 20, 'م/ث²',
                (v) => _changeParameter(() => acceleration = v)),
            _control('زمن التجربة', seconds, 0.1, 60, 'ث',
                (v) => _changeParameter(() => seconds = v)),
            _result('الإزاحة',
                '${motion!.displacementMeters.toStringAsFixed(2)} متر'),
            _result('السرعة النهائية',
                '${motion.finalVelocityMetersPerSecond.toStringAsFixed(2)} م/ث'),
          ] else ...[
            const HorizonPanel(
                child: Text('الدالة الخطية: y = mx + b\n'
                    'يمكن تغيير الميل والمقطع والمدى الأفقي، مع معرفة نقطة التقاطع مع محور x عند وجودها.')),
            _control('الميل m', slope, -10, 10, '',
                (v) => _changeParameter(() => slope = v)),
            _control('المقطع b', intercept, -50, 50, '',
                (v) => _changeParameter(() => intercept = v)),
            _control('بداية المجال x', minX, -50, 0, '',
                (v) => _changeParameter(() => minX = v)),
            _control('نهاية المجال x', maxX, 0.5, 50, '',
                (v) => _changeParameter(() => maxX = v)),
            _result('قيمة الدالة عند منتصف المدى',
                linear!.points[25].y.toStringAsFixed(2)),
            _result(
                'جذر الدالة',
                linear.rootX == null
                    ? 'غير منفرد (دالة ثابتة)'
                    : linear.rootX!.toStringAsFixed(2)),
          ],
          const SizedBox(height: 12),
          HorizonPanel(
              padding: EdgeInsets.zero,
              variant: HorizonPanelVariant.filled,
              child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('محاكاة زمنية قابلة للتحكم',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        HorizonFlow(spacing: 8, runSpacing: 8, children: [
                          FilledButton.tonalIcon(
                              onPressed: _togglePlayback,
                              icon: Icon(_playbackTimer == null
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded),
                              label: Text(_playbackTimer == null
                                  ? 'تشغيل'
                                  : 'إيقاف مؤقت')),
                          OutlinedButton.icon(
                              onPressed: frame >= 50 ? null : _stepPlayback,
                              icon: const Icon(Icons.skip_next_rounded),
                              label: const Text('خطوة')),
                          OutlinedButton.icon(
                              onPressed: _resetPlayback,
                              icon: const Icon(Icons.restart_alt_rounded),
                              label: const Text('إعادة ضبط')),
                        ]),
                        const SizedBox(height: 8),
                        Semantics(
                            label: 'تقدم عرض المحاكاة ${frame * 2} بالمئة',
                            child: Slider(
                                value: frame.toDouble(),
                                min: 0,
                                max: 50,
                                divisions: 50,
                                onChanged: (v) {
                                  _stopPlayback();
                                  setState(() => frame = v.round());
                                })),
                        Text('النقطة ${frame + 1} من 51 · '
                            '${points[frame].x.toStringAsFixed(2)} ${mode == 'motion' ? 'ث' : 'x'} · '
                            '${points[frame].y.toStringAsFixed(3)} ${mode == 'motion' ? 'م' : 'y'}'),
                      ]))),
          const SizedBox(height: 10),
          Text('المخطط الناتج من حسابات المعادلة',
              style: theme.textTheme.titleLarge),
          HorizonPanel(
              padding: EdgeInsets.zero,
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SizedBox(
                      height: 255,
                      child: CustomPaint(
                        painter: _ScienceChartPainter(
                          points: points,
                          visibleUntil: frame,
                          color: theme.colorScheme.primary,
                          gridColor: theme.colorScheme.outlineVariant,
                        ),
                        child: Semantics(
                            label: 'مخطط تغير الناتج مع المتغير الأفقي'),
                      )))),
          const SizedBox(height: 6),
          const Text('المحور الأفقي: الزمن أو x — المحور الرأسي: الإزاحة أو y. '
              'المخطط تقريبي بصري، والقيم تحسب عددياً من المعادلة.'),
          const SizedBox(height: 10),
          OutlinedButton.icon(
              onPressed: _exportCsv,
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('نسخ 51 نقطة قياس CSV')),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: saving || readError != null ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('حفظ التجربة ونتائجها')),
          const SizedBox(height: 14),
          Text('مقارنة سيناريو محفوظ', style: theme.textTheme.titleMedium),
          Builder(builder: (_) {
            final sameMode = history.where((e) => e['mode'] == mode).toList();
            final validIds = sameMode.map((e) => e['id'].toString()).toSet();
            final selected =
                validIds.contains(comparisonId) ? comparisonId : null;
            final baseline = selected == null
                ? null
                : sameMode.firstWhere((e) => e['id'] == selected);
            final delta = baseline == null
                ? null
                : ScienceModels.compareResults(baseline, mode, parameters);
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (sameMode.isEmpty)
                    const Text('احفظ تجربة أولاً لتظهر خيارات المقارنة.'),
                  if (sameMode.isNotEmpty)
                    AcademySelectField<String>(
                        label: 'اختر تجربة مرجعية',
                        icon: Icons.science_outlined,
                        value: selected,
                        options: {
                          for (final run in sameMode)
                            run['id'].toString():
                                '${run['createdAt']} · ${run['result']}'
                        },
                        onChanged: (v) => setState(() => comparisonId = v)),
                  if (delta != null)
                    HorizonListRow(
                        leading: const Icon(Icons.compare_arrows_rounded),
                        title: Text(
                            'فرق النتيجة عن المرجع: ${delta.toStringAsFixed(3)} '
                            '${mode == 'motion' ? 'متر' : 'وحدة دالة'}'),
                        subtitle: const Text(
                            'الفرق = نتيجة المعلمات الحالية − نتيجة التجربة المرجعية.')),
                ]);
          }),
          const SizedBox(height: 14),
          Text('سجل التجارب: ${history.length}',
              style: theme.textTheme.titleLarge),
          if (history.isEmpty)
            const HorizonListRow(title: Text('لا توجد تجارب محفوظة بعد')),
          for (final item in history.take(50))
            HorizonListRow(
                leading: Icon(item['mode'] == 'motion'
                    ? Icons.directions_run_outlined
                    : Icons.functions_outlined),
                title: Text(item['mode'] == 'motion'
                    ? 'حركة بتسارع ثابت'
                    : 'دالة خطية'),
                subtitle: Text(
                    'النتيجة: ${(item['result'] as num).toStringAsFixed(3)}'
                    '  •  ${item['createdAt']}'),
                onTap: () => _restore(item),
                trailing: IconButton(
                    tooltip: 'حذف التجربة',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: saving ? null : () => _archive(item))),
        ]));
  }

  Widget _result(String title, String value) => HorizonPanel(
          child: Row(children: [
        Expanded(child: Text(title)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
      ]));
}

class _ScienceChartPainter extends CustomPainter {
  _ScienceChartPainter(
      {required this.points,
      required this.visibleUntil,
      required this.color,
      required this.gridColor});
  final List<SciencePoint> points;
  final int visibleUntil;
  final Color color, gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.isEmpty) return;
    final xmin = points.map((p) => p.x).reduce(math.min);
    final xmax = points.map((p) => p.x).reduce(math.max);
    final ymin = points.map((p) => p.y).reduce(math.min);
    final ymax = points.map((p) => p.y).reduce(math.max);
    final ypad = math.max(1, (ymax - ymin).abs() * 0.1);
    final lo = ymin - ypad, hi = ymax + ypad;
    const inset = 14.0;
    final width = math.max(1, size.width - inset * 2);
    final height = math.max(1, size.height - inset * 2);
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 5; i++) {
      final dx = inset + width * i / 5;
      final dy = inset + height * i / 5;
      canvas.drawLine(Offset(dx, inset), Offset(dx, size.height - inset), grid);
      canvas.drawLine(Offset(inset, dy), Offset(size.width - inset, dy), grid);
    }
    final curve = Path();
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final x = inset + width * (p.x - xmin) / (xmax - xmin);
      final y = inset + height * (1 - (p.y - lo) / (hi - lo));
      if (i == 0) {
        curve.moveTo(x, y);
      } else {
        curve.lineTo(x, y);
      }
    }
    canvas.drawPath(
        curve,
        Paint()
          ..color = color.withValues(alpha: .18)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
    final segment = Path();
    for (var i = 0; i <= visibleUntil && i < points.length; i++) {
      final p = points[i];
      final x = inset + width * (p.x - xmin) / (xmax - xmin);
      final y = inset + height * (1 - (p.y - lo) / (hi - lo));
      if (i == 0) {
        segment.moveTo(x, y);
      } else {
        segment.lineTo(x, y);
      }
    }
    canvas.drawPath(
        segment,
        Paint()
          ..color = color
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round);
    final current =
        points[math.min(points.length - 1, math.max(0, visibleUntil))];
    canvas.drawCircle(
        Offset(inset + width * (current.x - xmin) / (xmax - xmin),
            inset + height * (1 - (current.y - lo) / (hi - lo))),
        5,
        Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ScienceChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.visibleUntil != visibleUntil ||
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor;
}
