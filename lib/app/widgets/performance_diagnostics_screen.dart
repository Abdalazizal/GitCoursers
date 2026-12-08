import 'horizon_flow.dart';
import 'academy_app_bar.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../horizon_theme_extension.dart';
import 'horizon_surfaces.dart';

/// In-memory, opt-in frame measurement. No contents, account identifiers, or
/// navigation events are recorded or sent to a server.
class FramePerformanceStats {
  const FramePerformanceStats(
      {required this.frameCount,
      required this.overBudgetCount,
      required this.p90BuildUs,
      required this.p90RasterUs,
      required this.p90FrameUs});

  final int frameCount;
  final int overBudgetCount;
  final int p90BuildUs;
  final int p90RasterUs;
  final int p90FrameUs;

  double get overBudgetPercent =>
      frameCount == 0 ? 0 : overBudgetCount * 100 / frameCount;

  static int _p90(List<int> samples) {
    if (samples.isEmpty) return 0;
    final ordered = List<int>.of(samples)..sort();
    return ordered[((ordered.length * .9).ceil() - 1)
        .clamp(0, ordered.length - 1)
        .toInt()];
  }

  /// 16.7 ms is a reference budget for 60 Hz, not a device-specific FPS claim.
  static FramePerformanceStats fromSamples(
      Iterable<({int buildUs, int rasterUs, int totalUs})> frames,
      {int budgetUs = 16667}) {
    final list = frames.toList();
    return FramePerformanceStats(
      frameCount: list.length,
      overBudgetCount: list
          .where((row) => row.buildUs > budgetUs || row.rasterUs > budgetUs)
          .length,
      p90BuildUs: _p90(list.map((row) => row.buildUs).toList()),
      p90RasterUs: _p90(list.map((row) => row.rasterUs).toList()),
      p90FrameUs: _p90(list.map((row) => row.totalUs).toList()),
    );
  }
}

class FramePerformanceMonitor {
  FramePerformanceMonitor._();
  static final FramePerformanceMonitor instance = FramePerformanceMonitor._();

  final List<({int buildUs, int rasterUs, int totalUs})> _samples = [];
  bool _running = false;
  bool get isRunning => _running;

  void _onTimings(List<FrameTiming> frames) {
    for (final frame in frames) {
      _samples.add((
        buildUs: frame.buildDuration.inMicroseconds,
        rasterUs: frame.rasterDuration.inMicroseconds,
        totalUs: frame.totalSpan.inMicroseconds
      ));
    }
    // Recent-history ring with amortized O(1) management, even on long runs.
    if (_samples.length > 4000) _samples.removeRange(0, _samples.length - 3000);
  }

  FramePerformanceStats get snapshot =>
      FramePerformanceStats.fromSamples(_samples);

  void start() {
    if (_running) return;
    _samples.clear();
    _running = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void stop() {
    if (!_running) return;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _running = false;
  }

  void clear() => _samples.clear();
}

class PerformanceDiagnosticsScreen extends StatefulWidget {
  const PerformanceDiagnosticsScreen({super.key});

  @override
  State<PerformanceDiagnosticsScreen> createState() =>
      _PerformanceDiagnosticsScreenState();
}

class _PerformanceDiagnosticsScreenState
    extends State<PerformanceDiagnosticsScreen> {
  Timer? _refreshTimer;
  final _monitor = FramePerformanceMonitor.instance;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _monitor.isRunning) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    // The user may navigate through other screens while measuring.
    super.dispose();
  }

  String _ms(int microseconds) => (microseconds / 1000).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final stats = _monitor.snapshot;
    final ext = HorizonThemeExtension.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AcademyAppBar(
          title: const Text('مركز فحص أداء الأكاديمية'),
          actions: [
            IconButton(
                tooltip: 'مسح القياس',
                icon: const Icon(Icons.restart_alt_rounded),
                onPressed: () => setState(_monitor.clear))
          ]),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        HorizonHero(
            title: 'انسيابية التعلّم',
            subtitle:
                'قياس محلي لزمن بناء الإطارات ورسمها أثناء التنقّل والتمرير، بلا جمع بيانات شخصية.',
            icon: Icons.speed_rounded),
        const SizedBox(height: 18),
        HorizonPanel(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_monitor.isRunning ? 'القياس جارٍ' : 'القياس متوقف',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
              'ابدأ القياس ثم ارجع إلى الأقسام الثقيلة ومرّر سريعًا وانتقل بين الصفحات. '
              'ارجع إلى هذه الشاشة لمراجعة النتائج واضغط إيقاف.',
              style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          HorizonFlow(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
                onPressed:
                    _monitor.isRunning ? null : () => setState(_monitor.start),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('بدء القياس')),
            OutlinedButton.icon(
                onPressed:
                    !_monitor.isRunning ? null : () => setState(_monitor.stop),
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('إيقاف القياس')),
            OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.layers_outlined),
                label: const Text('الانتقال للتجربة')),
          ]),
        ])),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [
          _Counter(
              label: 'الإطارات المقاسة',
              value: '${stats.frameCount}',
              accent: ext.accent),
          _Counter(
              label: 'P90 البناء',
              value: '${_ms(stats.p90BuildUs)} ms',
              accent: theme.colorScheme.primary),
          _Counter(
              label: 'P90 الرسم',
              value: '${_ms(stats.p90RasterUs)} ms',
              accent: theme.colorScheme.tertiary),
          _Counter(
              label: 'تجاوز الميزانية',
              value: '${stats.overBudgetPercent.toStringAsFixed(1)}٪',
              accent: stats.overBudgetCount > 0
                  ? theme.colorScheme.error
                  : ext.accent),
        ]),
        const SizedBox(height: 12),
        HorizonPanel(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('قراءة النتائج',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('المرجع: 16.7 مللي ثانية لميزانية المرحلة عند 60 Hz. '
              'P90 يعني أن 90٪ من العينات كانت أقل من هذه القيمة أو مساوية لها. '
              'هذا القياس لا يمثّل FPS رسميًا، ويجب المقارنة في وضع Profile أو Release '
              'وليس Debug. تختلف الميزانية على شاشات 90 و120 Hz.'),
          const SizedBox(height: 8),
          Text('P90 الزمن الكلي للإطار: ${_ms(stats.p90FrameUs)} ms.'),
          const SizedBox(height: 8),
          const Text(
              'كرّر نفس خطوات التمرير والتنقّل قبل وبعد تغيير وضع الأداء؛ '
              'نتائج أكثر من 100 إطار أنسب للمقارنة. النتائج لا تُخزّن تلقائيًا.'),
        ])),
      ]),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter(
      {required this.label, required this.value, required this.accent});
  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) => SizedBox(
      width: 155,
      child: HorizonPanel(
          variant: HorizonPanelVariant.outlined,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w900, color: accent)),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ])));
}
