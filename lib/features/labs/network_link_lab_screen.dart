import '../../app/design_tokens.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/labs/network_link_model.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/storage/local_store.dart';
import '../../core/storage/extended_backup_validation.dart';
import 'network_topology_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// An offline interactive single-link network timing experiment.
/// Results are mathematical estimates; no real traffic is emitted.
class NetworkLinkLabScreen extends StatefulWidget {
  const NetworkLinkLabScreen({super.key, required this.store});
  final LocalStore store;
  @override
  State<NetworkLinkLabScreen> createState() => _NetworkLinkLabScreenState();
}

class _NetworkLinkLabScreenState extends State<NetworkLinkLabScreen> {
  static const keyName = 'network_link_scenarios_v1';
  double bandwidthMbps = 10;
  double distanceKm = 200;
  double processingMs = 2;
  int packetBytes = 1500;
  bool saving = false;
  String? error;
  late List<Map<String, dynamic>> scenarios;
  String? _scenariosRaw;

  @override
  void initState() {
    super.initState();
    try {
      _scenariosRaw = widget.store.read(keyName);
      scenarios = widget.store.readRecords(keyName);
      ExtendedBackupValidation.validate(keyName, scenarios);
    } catch (_) {
      scenarios = [];
      error = 'تعذر قراءة السيناريوهات المحفوظة؛ لن تُستبدل البيانات.';
    }
  }

  NetworkLinkMetrics get metrics => NetworkLinkModel.calculate(
      bandwidthMbps: bandwidthMbps,
      distanceKm: distanceKm,
      packetBytes: packetBytes,
      processingMs: processingMs);

  Future<void> _save() async {
    if (saving || error != null) return;
    setState(() => saving = true);
    final time = DateTime.now();
    final item = <String, dynamic>{
      'id': 'link_${time.microsecondsSinceEpoch}',
      'title': 'وصلة ${bandwidthMbps.toStringAsFixed(1)} Mbps / $packetBytes B',
      'bandwidthMbps': bandwidthMbps,
      'distanceKm': distanceKm,
      'packetBytes': packetBytes,
      'processingMs': processingMs,
      'totalMs': metrics.totalMs,
      'updatedAt': time.toIso8601String(),
    };
    try {
      await widget.store.writeRecordsBatch({
        keyName: [item, ...scenarios]
      }, expectedRaw: {
        keyName: _scenariosRaw
      });
      if (mounted) {
        setState(() {
          scenarios = [item, ...scenarios];
          _scenariosRaw = widget.store.read(keyName);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر حفظ التجربة: ${describeError(e)}')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> item) async {
    final approved = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حذف نتيجة التجربة المحفوظة؟'),
                content: const Text(
                    'لن تتأثر إعدادات التجربة الحالية أو بقية التجارب.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (approved != true || !mounted) return;
    final next = scenarios.where((row) => row['id'] != item['id']).toList();
    try {
      await widget.store.writeRecordsBatch({keyName: next},
          expectedRaw: {keyName: _scenariosRaw});
      if (mounted) {
        setState(() {
          scenarios = next;
          _scenariosRaw = widget.store.read(keyName);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر الحذف: ${describeError(e)}')));
      }
    }
  }

  Widget _slider(String title, double value, double min, double max,
      int divisions, String unit, ValueChanged<double> onChanged) {
    return HorizonPanel(
        padding: EdgeInsets.zero,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$title: ${value.toStringAsFixed(value < 10 ? 1 : 0)} $unit',
                  style: Theme.of(context).textTheme.titleMedium),
              Slider(
                  min: min,
                  max: max,
                  divisions: divisions,
                  value: value,
                  label: value.toStringAsFixed(value < 10 ? 1 : 0),
                  onChanged: onChanged),
            ])));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sample = metrics;
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('مختبر الشبكات — نموذج وصلة')),
      body: HorizonListView.children(
          padding: const EdgeInsets.all(18),
          children: [
            Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    borderRadius: AcademyDesignMetrics.scaled(context, 22),
                    gradient: LinearGradient(
                        // White text below: each stop darkened to 5:1 at least.
                        colors: DesignTokens.fitUnder(Colors.white, [
                      theme.colorScheme.primary,
                      theme.colorScheme.tertiary,
                    ]))),
                child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('غيّر المتغيرات وشاهد أثرها',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 23)),
                      SizedBox(height: 8),
                      Text(
                          'تجربة حسابية تعليمية لوصلة واحدة؛ لا تُرسل حزم شبكة حقيقية.',
                          style: TextStyle(color: Colors.white)),
                    ])),
            const SizedBox(height: 14),
            if (error != null)
              HorizonNotice(
                  icon: Icons.warning_amber_outlined,
                  title: error!,
                  isError: true),
            Wrap(spacing: 8, runSpacing: 8, children: const [
              Chip(label: Text('الانتشار في وسط بسرعة 200,000 كم/ث')),
              Chip(label: Text('من دون ازدحام أو إعادة إرسال')),
              Chip(label: Text('نموذج أحادي الوصلة')),
            ]),
            _slider('سرعة الوصلة', bandwidthMbps, 1, 1000, 999, 'Mbps',
                (v) => setState(() => bandwidthMbps = v)),
            _slider('مسافة الوصلة', distanceKm, 0, 10000, 100, 'كم',
                (v) => setState(() => distanceKm = v)),
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('حجم الحزمة: $packetBytes بايت',
                              style: theme.textTheme.titleMedium),
                          Wrap(spacing: 8, children: [
                            for (final size in const [64, 512, 1500, 9000])
                              ChoiceChip(
                                  label: Text('$size'),
                                  selected: packetBytes == size,
                                  onSelected: (_) =>
                                      setState(() => packetBytes = size)),
                          ]),
                        ]))),
            _slider('زمن المعالجة', processingMs, 0, 25, 50, 'ms',
                (v) => setState(() => processingMs = v)),
            const SizedBox(height: 12),
            Text('نتائج المحاكاة الرياضية', style: theme.textTheme.titleLarge),
            HorizonPanel(
                padding: EdgeInsets.zero,
                variant: HorizonPanelVariant.filled,
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(children: [
                      Text('${sample.totalMs.toStringAsFixed(3)} ms',
                          style: theme.textTheme.headlineLarge),
                      const Text('زمن وصول حزمة واحدة وفق افتراضات النموذج'),
                      const SizedBox(height: 12),
                      _metric('إرسال الحزمة', sample.transmissionMs),
                      _metric('انتشار الإشارة', sample.propagationMs),
                      _metric('معالجة محلية', sample.processingMs),
                      const SizedBox(height: 8),
                      Text(
                          'زمن ذهاب وعودة تقديري: ${sample.theoreticalRoundTripMs.toStringAsFixed(3)} ms'),
                    ]))),
            const SizedBox(height: 10),
            FilledButton.icon(
                onPressed: saving || error != null ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('احفظ هذه التجربة وقارن نتائجها')),
            const SizedBox(height: 10),
            OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const NetworkTopologyScreen())),
                icon: const Icon(Icons.account_tree_outlined),
                label: const Text('تقييم حزمة بين مضيفين (طوبولوجيا تجريبية)')),
            const SizedBox(height: 20),
            Text('سجل التجارب المحفوظة', style: theme.textTheme.titleLarge),
            if (scenarios.isEmpty)
              const HorizonListRow(title: Text('لا توجد تجارب محفوظة بعد')),
            for (final item in scenarios.take(50))
              HorizonListRow(
                  leading: const Icon(Icons.hub_outlined),
                  title: Text(item['title']?.toString() ?? 'تجربة'),
                  subtitle: Text(
                      'التأخير: ${item['totalMs']} ms | المسافة ${item['distanceKm']} كم'),
                  onTap: () => setState(() {
                        bandwidthMbps =
                            (item['bandwidthMbps'] as num).toDouble();
                        distanceKm = (item['distanceKm'] as num).toDouble();
                        packetBytes = (item['packetBytes'] as num).toInt();
                        processingMs = (item['processingMs'] as num).toDouble();
                      }),
                  trailing: IconButton(
                      tooltip: 'حذف التجربة',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _remove(item))),
          ]),
    );
  }

  Widget _metric(String label, double ms) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(child: Text(label)),
        Text('${ms.toStringAsFixed(3)} ms',
            style: const TextStyle(fontWeight: FontWeight.bold)),
      ]));
}
