import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import '../../app/widgets/premium_stat_grid.dart';
import 'package:flutter/material.dart';
import '../../core/text/arabic_count.dart';

import '../../app/widgets/horizon_motion_list.dart';
import '../../core/catalog/catalog_visuals.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/catalog/section_repository.dart';
import '../../core/catalog/section_records.dart';
import '../../core/enterprise/portfolio_acceptance.dart';
import '../../core/enterprise/requirement_tracker.dart';
import '../../core/delivery/module_batches.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Evidence-aware overview of the 32 sections / 270 described systems.
/// The metrics measure manual tracking states, not product readiness.
class EnterprisePortfolioScreen extends StatefulWidget {
  const EnterprisePortfolioScreen(
      {super.key,
      required this.store,
      required this.canManage,
      required this.onOpenModule});
  final LocalStore store;
  final bool canManage;
  final Future<void> Function(Map<String, dynamic>, Map<String, dynamic>)
      onOpenModule;
  @override
  State<EnterprisePortfolioScreen> createState() => _EnterprisePortfolioState();
}

class _EnterprisePortfolioState extends State<EnterprisePortfolioScreen> {
  List<Map<String, dynamic>> catalog = [];
  List<Map<String, dynamic>> evidence = [];
  String? _raw;
  String? error;
  bool busy = true;
  String search = '';
  String filter = 'all';
  bool automatedOnly = false;
  String? selectedSection;

  /// Automated acceptance evidence shipped with the app. It is shown apart
  /// from the manual review records and never changes them.
  PortfolioAcceptance acceptance = PortfolioAcceptance.empty;
  String? acceptanceError;
  // A delivery batch is 30 stable module IDs, independent of renames or sorting.
  int selectedBatch = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final loaded = await SectionRepository(widget.store).load();
      final raw = widget.store.read(RequirementTracker.key);
      final records = raw == null
          ? <Map<String, dynamic>>[]
          : widget.store.readRecords(RequirementTracker.key);
      var registry = PortfolioAcceptance.empty;
      String? registryError;
      try {
        registry = await PortfolioAcceptance.load();
      } catch (e) {
        registryError =
            'تعذرت قراءة سجل أدلة القبول الآلية؛ تُعرض المتابعة اليدوية فقط: ${describeError(e)}';
      }
      if (!mounted) return;
      setState(() {
        acceptance = registry;
        acceptanceError = registryError;
        catalog = loaded;
        evidence = records;
        _raw = raw;
        busy = false;
        error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error =
              'تعذرت قراءة مصفوفة المشروع دون تغيير بياناتها: ${describeError(e)}';
        });
      }
    }
  }

  Set<String> get allIds => {
        for (final group in catalog)
          for (final child in (group['children'] as List))
            (child as Map)['id'].toString(),
      };

  Map<String, dynamic>? _entry(String id) {
    for (final row in evidence) {
      if (row['id'] == id) return row;
    }
    return null;
  }

  Future<void> _review(Map<String, dynamic> child) async {
    if (!widget.canManage) {
      _notice('صلاحية تحرير المراجعات محلية فقط؛ فعّل الإدارة المحلية أولاً.');
      return;
    }
    final old = _entry(child['id'].toString());
    var state = old?['status']?.toString() ?? 'not_started';
    if (!RequirementTracker.states.containsKey(state)) state = 'not_started';
    final note = TextEditingController(text: old?['note']?.toString() ?? '');
    final check = TextEditingController(text: old?['check']?.toString() ?? '');
    final result =
        TextEditingController(text: old?['result']?.toString() ?? '');
    final environment =
        TextEditingController(text: old?['environment']?.toString() ?? '');
    final reviewer =
        TextEditingController(text: old?['reviewer']?.toString() ?? '');
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [note, check, result, environment, reviewer],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: Text('تتبع المتطلب · ${child['title']}'),
                        content: SizedBox(
                            width: 620,
                            child: SingleChildScrollView(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  AcademySelectField<String>(
                                      label: 'حالة تنفيذ المتطلب',
                                      icon: Icons.assignment_turned_in_outlined,
                                      value: state,
                                      options: RequirementTracker.states,
                                      onChanged: (value) => update(() =>
                                          state = value ?? 'not_started')),
                                  const SizedBox(height: 10),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.long)
                                      ],
                                      controller: note,
                                      minLines: 2,
                                      maxLines: 5,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'التفاصيل، الأعطال، النواقص')),
                                  const SizedBox(height: 10),
                                  if (state == 'user_verified') ...[
                                    const Text(
                                        'هذا تأشير يدوي لا يثبت نجاح اختبارات Flutter ولا يغيّر قرار الاعتماد.'),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: check,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'أمر التحقق أو خطوة الاختبار *')),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: result,
                                        decoration: const InputDecoration(
                                            labelText: 'النتيجة والدليل *')),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: environment,
                                        decoration: const InputDecoration(
                                            labelText:
                                                'بيئة التنفيذ والإصدار *')),
                                    TextField(
                                        inputFormatters: [
                                          LengthLimitingTextInputFormatter(
                                              TextLimits.short)
                                        ],
                                        controller: reviewer,
                                        decoration: const InputDecoration(
                                            labelText: 'اسم المراجع *')),
                                  ],
                                ]))),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                final row = <String, dynamic>{
                                  'id': child['id'],
                                  'status': state,
                                  'note': note.text,
                                  'check': check.text,
                                  'result': result.text,
                                  'environment': environment.text,
                                  'reviewer': reviewer.text
                                };
                                final issues =
                                    RequirementTracker.validate(row, allIds);
                                if (issues.isNotEmpty) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(content: Text(issues.first)));
                                  return;
                                }
                                Navigator.pop(ctx, true);
                              },
                              child: const Text('حفظ المتابعة')),
                        ],
                      ))));
      if (accepted != true || !mounted) return;
      final row = <String, dynamic>{
        'id': child['id'],
        'status': state,
        'note': note.text.trim(),
        'check': check.text.trim(),
        'result': result.text.trim(),
        'environment': environment.text.trim(),
        'reviewer': reviewer.text.trim(),
        'updatedAt': DateTime.now().toUtc().toIso8601String()
      };
      final next = evidence.map((e) => Map<String, dynamic>.from(e)).toList();
      next.removeWhere((e) => e['id'] == child['id']);
      next.add(row);
      try {
        await widget.store.writeRecordsBatch({RequirementTracker.key: next},
            expectedRaw: {RequirementTracker.key: _raw});
        if (mounted) {
          setState(() {
            evidence = next;
            _raw = widget.store.read(RequirementTracker.key);
          });
        }
        _notice('تم حفظ حالة المتطلب محلياً');
      } catch (e) {
        _notice('تعارض حفظ المراجعة؛ حدّث البيانات: ${describeError(e)}');
      }
    } finally {
      note.dispose();
      check.dispose();
      result.dispose();
      environment.dispose();
      reviewer.dispose();
    }
  }

  Future<void> _showEvidence(AcceptanceEvidence evidence) async {
    final commands = [
      for (final t in evidence.tests)
        t.runner == 'node'
            ? '(cd backend && node --test --test-name-pattern="${t.name}" ${t.file.substring('backend/'.length)})'
            : 'flutter test ${t.file} --plain-name "${t.name}"'
    ].join('\n');
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) {
          final theme = Theme.of(ctx);
          return AlertDialog(
              title: Text('أدلة القبول الآلية · ${evidence.title}'),
              content: SizedBox(
                  width: 640,
                  child: SingleChildScrollView(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                        Text('سطر القبول', style: theme.textTheme.labelLarge),
                        Text(evidence.acceptance,
                            style: theme.textTheme.titleSmall),
                        const SizedBox(height: 12),
                        Text('الاختبارات (${evidence.tests.length})',
                            style: theme.textTheme.labelLarge),
                        for (final t in evidence.tests)
                          Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text.rich(
                                  TextSpan(children: [
                                    TextSpan(
                                        text: '${t.runnerLabel}: ',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    TextSpan(text: t.name),
                                    TextSpan(
                                        text: '\n${t.file}',
                                        style: theme.textTheme.bodySmall),
                                  ]),
                                  textDirection: TextDirection.ltr)),
                        const SizedBox(height: 12),
                        Text('ملفات التنفيذ',
                            style: theme.textTheme.labelLarge),
                        for (final f in evidence.implementation)
                          Text(f,
                              textDirection: TextDirection.ltr,
                              style: theme.textTheme.bodySmall),
                        if (evidence.limits.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text('حدود هذا الدليل',
                              style: theme.textTheme.labelLarge),
                          Text(evidence.limits),
                        ],
                        const SizedBox(height: 12),
                        Text(
                            'هذه قائمة اختبارات موجودة في المستودع، وليست سجل تشغيل. '
                            'نتيجة آخر تشغيل في تقرير TEST_RESULTS، والقبول البشري يُوثق منفصلًا.',
                            style: theme.textTheme.bodySmall),
                      ]))),
              actions: [
                TextButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: commands));
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('نُسخت أوامر تشغيل الاختبارات')));
                      }
                    },
                    child: const Text('نسخ أوامر التشغيل')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق')),
              ]);
        });
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (error != null) {
      return Scaffold(
          appBar: AcademyAppBar(title: const Text('مراقبة التنفيذ')),
          body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(error!, textAlign: TextAlign.center),
            TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
          ])));
    }
    final counts = RequirementTracker.counts(evidence, allIds);
    final batchCounts = ModuleBatches.counts(selectedBatch, evidence);
    final catalogDiff = ModuleBatches.compareCatalog(allIds);
    final visible = <(Map<String, dynamic>, Map<String, dynamic>)>[];
    for (final group in catalog) {
      if (selectedSection != null && selectedSection != group['id']) continue;
      for (final child in (group['children'] as List)) {
        final item = Map<String, dynamic>.from(child as Map);
        final id = item['id'].toString();
        if (!ModuleBatches.has(id, selectedBatch)) continue;
        final status = _entry(id)?['status'] ?? 'not_started';
        if (filter != 'all' && status != filter) continue;
        if (automatedOnly && acceptance[id] == null) continue;
        if (search.isNotEmpty &&
            !SectionRecords.normalized(
                    '${group['title']} ${item['title']} ${item['description'] ?? ''} $id')
                .contains(SectionRecords.normalized(search))) {
          continue;
        }
        visible.add((group, item));
      }
    }
    final manuallyReviewed = counts['user_verified'] ?? 0;
    final automated = acceptance.coveredIn(allIds);
    final batchAutomated = acceptance
        .coveredIn(allIds.where((id) => ModuleBatches.has(id, selectedBatch)));
    return Scaffold(
      appBar: AcademyAppBar(
          title: const Text('محفظة الأنظمة والمتطلبات'),
          actions: [
            IconButton(
                onPressed: _load,
                tooltip: 'تحديث المصفوفة',
                icon: const Icon(Icons.refresh_outlined))
          ]),
      body: CustomScrollView(slivers: [
        SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
                delegate: SliverChildListDelegate([
              HorizonPanel(
                  padding: EdgeInsets.zero,
                  child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('خارطة التنفيذ الشاملة',
                                style:
                                    Theme.of(context).textTheme.headlineSmall),
                            const SizedBox(height: 6),
                            Text(
                                '${mainSectionsCount(catalog.length)} · ${subsystemsCount(counts['total'] ?? 0)}',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 12),
                            const Text(
                                'هذه لوحة متابعة تنفيذ، وليست تقرير اكتمال. «تحقق يدوي» مدخل بشري يحتاج تدقيقاً مستقلاً؛ '
                                '«أدلة قبول آلية» اختبارات مسجلة في المستودع لسطر قبول كل نظام، ولا تغني عن القبول البشري.'),
                            if (acceptanceError != null)
                              Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(acceptanceError!,
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error))),
                            const SizedBox(height: 14),
                            LinearProgressIndicator(
                                minHeight: 10,
                                value: (counts['total'] ?? 0) == 0
                                    ? 0
                                    : manuallyReviewed / counts['total']!,
                                borderRadius:
                                    AcademyDesignMetrics.scaled(context, 12)),
                            const SizedBox(height: 10),
                            HorizonFlow(spacing: 8, runSpacing: 7, children: [
                              HorizonInfoChip(
                                  label: Text(
                                      'بلا توثيق يدوي ${counts['not_started']}')),
                              HorizonInfoChip(
                                  label: Text(
                                      'قيد التطوير ${counts['in_progress']}')),
                              HorizonInfoChip(
                                  label: Text(
                                      'بانتظار QA ${counts['ready_for_review']}')),
                              HorizonInfoChip(
                                  label: Text('تحقق يدوي $manuallyReviewed')),
                              HorizonInfoChip(
                                  avatar: const Icon(Icons.verified_outlined,
                                      size: 16),
                                  label: Text('أدلة قبول آلية $automated')),
                            ]),
                          ]))),
              const SizedBox(height: 16),
              DashboardVisualScope(
                  store: widget.store,
                  scope: 'enterprise',
                  title: 'تخصيص مؤشرات محفظة الأنظمة',
                  builder: (context, options) => options.showCharts
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                              PremiumStatGrid(
                                  compact: options.compact,
                                  onSelected: (index) =>
                                      setState(() => filter = switch (index) {
                                            0 => 'not_started',
                                            1 => 'in_progress',
                                            2 => 'ready_for_review',
                                            _ => 'user_verified',
                                          }),
                                  items: [
                                    PremiumStat(
                                        label: 'دون توثيق يدوي',
                                        count: counts['not_started'] ?? 0,
                                        icon: Icons.info_outline_rounded),
                                    PremiumStat(
                                        label: 'قيد التطوير',
                                        count: counts['in_progress'] ?? 0,
                                        icon: Icons.construction_outlined),
                                    PremiumStat(
                                        label: 'بانتظار QA',
                                        count: counts['ready_for_review'] ?? 0,
                                        icon: Icons.rule_outlined),
                                    PremiumStat(
                                        label: 'توثيق يدوي',
                                        count: manuallyReviewed,
                                        icon: Icons.fact_check_outlined),
                                  ]),
                              const SizedBox(height: 12),
                              PremiumDistributionChart(
                                  title:
                                      'توزيع حالات المتطلبات المسجلة — اضغط لتصفية القائمة',
                                  emptyMessage: 'لا توجد متطلبات مسجلة',
                                  categories: [
                                    PremiumCategoryCount(
                                        title: 'بلا توثيق يدوي',
                                        count: counts['not_started'] ?? 0),
                                    PremiumCategoryCount(
                                        title: 'قيد التطوير',
                                        count: counts['in_progress'] ?? 0),
                                    PremiumCategoryCount(
                                        title: 'بانتظار التحقق',
                                        count: counts['ready_for_review'] ?? 0),
                                    PremiumCategoryCount(
                                        title: 'توثيق يدوي',
                                        count: manuallyReviewed),
                                  ],
                                  onCategorySelected: (index) =>
                                      setState(() => filter = switch (index) {
                                            0 => 'not_started',
                                            1 => 'in_progress',
                                            2 => 'ready_for_review',
                                            _ => 'user_verified',
                                          })),
                              const SizedBox(height: 6),
                              const Text(
                                  'مؤشرات متابعة محلية من سجل المتطلبات؛ '
                                  'لا تمثل نسبة إنجاز برمجي أو قبولًا مؤسسيًا.'),
                            ])
                      : const Padding(
                          padding: EdgeInsets.all(10),
                          child: Text(
                              'المخططات مخفية حسب اختيارك؛ سجل المتطلبات محفوظ.'))),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(17),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    Theme.of(context).colorScheme.primaryContainer,
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                  ]),
                  borderRadius: AcademyDesignMetrics.scaled(context, 22),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.account_tree_outlined),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(
                                'نظام التسليم المرحلي: 9 دفعات × 30 نظاماً',
                                style:
                                    Theme.of(context).textTheme.titleMedium)),
                      ]),
                      const SizedBox(height: 12),
                      const Text(
                          'التقسيم يعتمد المعرّفات الأصلية لا أسماء الأقسام. '
                          'نسبة التوثيق اليدوي ليست نسبة نجاح الاختبارات أو اكتمال المنتج.'),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: [
                            for (var i = 1; i <= ModuleBatches.batchCount; i++)
                              Padding(
                                  padding:
                                      const EdgeInsetsDirectional.only(end: 7),
                                  child: ChoiceChip(
                                      label: Text('الدفعة $i'),
                                      selected: selectedBatch == i,
                                      onSelected: (_) =>
                                          setState(() => selectedBatch = i))),
                            ChoiceChip(
                                label: const Text('الكل'),
                                selected: selectedBatch == 0,
                                onSelected: (_) =>
                                    setState(() => selectedBatch = 0)),
                          ])),
                      const SizedBox(height: 10),
                      HorizonFlow(spacing: 9, runSpacing: 7, children: [
                        HorizonInfoChip(
                            label:
                                Text('المحدد: ${batchCounts['total']} نظاماً')),
                        HorizonInfoChip(
                            label: Text(
                                'قيد التطوير: ${batchCounts['in_progress']}')),
                        HorizonInfoChip(
                            label: Text(
                                'بانتظار QA: ${batchCounts['ready_for_review']}')),
                        HorizonInfoChip(
                            label: Text(
                                'مراجعات يدوية: ${batchCounts['user_verified']}')),
                      ]),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        minHeight: 9,
                        value: batchCounts['total'] == 0
                            ? 0
                            : (batchCounts['user_verified'] ?? 0) /
                                batchCounts['total']!,
                        borderRadius: AcademyDesignMetrics.scaled(context, 12),
                      ),
                      const SizedBox(height: 6),
                      Text(
                          'القبول البشري (توثيق يدوي): ${batchCounts['user_verified']} / ${batchCounts['total']}.'),
                      const SizedBox(height: 4),
                      Text(batchAutomated == 0
                          ? 'لا توجد أدلة قبول آلية مسجلة لأنظمة هذه الدفعة.'
                          : 'أدلة قبول آلية مسجلة لـ $batchAutomated من ${batchCounts['total']} نظاماً في هذه الدفعة '
                              '(اختبارات Flutter وخادم). لا تغني عن القبول البشري.'),
                      if (catalogDiff['missing']!.isNotEmpty ||
                          catalogDiff['extra']!.isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                                'تنبيه: تغير فهرس النظام (${catalogDiff['missing']!.length} مفقود، '
                                '${catalogDiff['extra']!.length} إضافي). لم نغيّر ترتيب التسليم الأصلي.',
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error))),
                    ]),
              ),
              const SizedBox(height: 16),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      labelText: 'بحث في المتطلبات والأقسام'),
                  onChanged: (value) => setState(() => search = value)),
              const SizedBox(height: 9),
              AcademySelectField<String>(
                  label: 'القسم الرئيسي',
                  icon: Icons.category_outlined,
                  value: selectedSection ?? 'all',
                  options: {
                    'all': 'كل الأقسام',
                    for (final group in catalog)
                      group['id'].toString(): group['title'].toString()
                  },
                  onChanged: (value) => setState(
                      () => selectedSection = value == 'all' ? null : value)),
              const SizedBox(height: 9),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final s
                    in {'all': 'الكل', ...RequirementTracker.states}.entries)
                  ChoiceChip(
                      label: Text(s.value),
                      selected: filter == s.key,
                      onSelected: (_) => setState(() => filter = s.key)),
                FilterChip(
                    avatar: const Icon(Icons.verified_outlined, size: 18),
                    label: const Text('بأدلة قبول آلية'),
                    selected: automatedOnly,
                    onSelected: (value) =>
                        setState(() => automatedOnly = value)),
              ]),
              const SizedBox(height: 10),
              Text('${visible.length} نتيجة مطابقة',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 10),
            ]))),
        SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
            sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
              final (group, item) = visible[index];
              final id = item['id'].toString();
              final status = _entry(id)?['status']?.toString() ?? 'not_started';
              final evidence = acceptance[id];
              final color = CatalogVisuals.color(group['color']) ??
                  Theme.of(context).colorScheme.primary;
              return HorizonPanel(
                  padding: EdgeInsets.zero,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: HorizonListRow(
                      leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: .12),
                          child: Icon(
                              CatalogVisuals.forEntry(item,
                                  parentId: group['id'].toString()),
                              color: color)),
                      title: Text(item['title'].toString()),
                      subtitle: Text(
                          '${group['title']} · ${RequirementTracker.states[status]}\n'
                          '${evidence != null ? 'أدلة قبول آلية: ${evidence.tests.length} اختباراً' : item['kind'] == 'enterprise_workflow' ? 'عقد تخطيط محلي' : 'نظام أصلي يتطلب فحص قبول'}',
                          maxLines: 3),
                      isThreeLine: true,
                      onTap: () => widget.onOpenModule(group, item),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (evidence != null)
                          IconButton(
                              tooltip: 'أدلة القبول الآلية',
                              onPressed: () => _showEvidence(evidence),
                              icon: const Icon(Icons.verified_outlined)),
                        IconButton(
                            tooltip: 'توثيق حالة التنفيذ',
                            onPressed:
                                widget.canManage ? () => _review(item) : null,
                            icon: const Icon(Icons.fact_check_outlined)),
                      ])));
            }, childCount: visible.length))),
      ]),
    );
  }
}
