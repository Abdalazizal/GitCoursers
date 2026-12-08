import 'package:flutter/material.dart';
import '../../core/storage/local_store.dart';
import 'academy_premium_menu.dart';

import '../../core/errors/academy_error_text.dart';

/// Presentation-only settings: no learner scores, roles or catalog records are
/// ever changed by these preferences. The list is validated before writes.
class DashboardVisualOptions {
  const DashboardVisualOptions(
      {this.showCharts = true, this.compact = false, this.recent = 12});
  final bool showCharts;
  final bool compact;

  /// 0 = all, otherwise the number of recent corrected attempts.
  final int recent;

  DashboardVisualOptions copyWith(
          {bool? showCharts, bool? compact, int? recent}) =>
      DashboardVisualOptions(
          showCharts: showCharts ?? this.showCharts,
          compact: compact ?? this.compact,
          recent: recent ?? this.recent);
}

class DashboardVisualPrefs {
  static const key = 'dashboard_visual_preferences_v1';
  static const scopes = {
    'quiz',
    'knowledge',
    'enterprise',
    'labs',
    'library',
    'learner',
    'learning',
    'assistant'
  };

  static List<String> validate(List<Map<String, dynamic>> rows) {
    final errors = <String>[];
    final seen = <String>{};
    if (rows.length > scopes.length) {
      errors.add('عدد غير صالح من ملفات التصميم');
    }
    for (final row in rows) {
      final id = row['id'];
      if (id is! String ||
          !scopes.contains(id) ||
          !seen.add(id) ||
          row.keys.any((key) =>
              !{'id', 'showCharts', 'compact', 'recent'}.contains(key)) ||
          row['showCharts'] is! bool ||
          row['compact'] is! bool ||
          row['recent'] is! int ||
          !{0, 5, 12}.contains(row['recent'])) {
        errors.add('ملف تصميم غير صالح: $id');
      }
    }
    return errors;
  }

  static DashboardVisualOptions read(
      List<Map<String, dynamic>> records, String scope) {
    if (!scopes.contains(scope)) {
      throw const FormatException('نطاق تصميم غير معروف');
    }
    final errors = validate(records);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    for (final row in records) {
      if (row['id'] == scope) {
        return DashboardVisualOptions(
            showCharts: row['showCharts'] as bool,
            compact: row['compact'] as bool,
            recent: row['recent'] as int);
      }
    }
    return const DashboardVisualOptions();
  }

  static List<Map<String, dynamic>> upsert(List<Map<String, dynamic>> records,
      String scope, DashboardVisualOptions options) {
    read(records, scope);
    final result = [
      for (final row in records)
        if (row['id'] != scope) row,
      <String, dynamic>{
        'id': scope,
        'showCharts': options.showCharts,
        'compact': options.compact,
        'recent': options.recent
      }
    ];
    final errors = validate(result);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return result;
  }
}

/// One reusable preference control for real dashboards. Changes are committed
/// through LocalStore's guarded serial write; malformed saved data is never
/// silently overwritten and a stale editor is not allowed to discard changes.
class DashboardVisualScope extends StatefulWidget {
  const DashboardVisualScope(
      {super.key,
      required this.store,
      required this.scope,
      required this.title,
      required this.builder});
  final LocalStore store;
  final String scope;
  final String title;
  final Widget Function(BuildContext, DashboardVisualOptions) builder;

  @override
  State<DashboardVisualScope> createState() => _DashboardVisualScopeState();
}

class _DashboardVisualScopeState extends State<DashboardVisualScope> {
  DashboardVisualOptions options = const DashboardVisualOptions();
  String? error;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      options = DashboardVisualPrefs.read(
          widget.store.readRecords(DashboardVisualPrefs.key), widget.scope);
      error = null;
    } catch (e) {
      error = 'تعذر قراءة تخصيصات اللوحة؛ لم تُستبدل: ${describeError(e)}';
    }
  }

  Future<void> _select(String choice) async {
    if (saving || error != null) return;
    final next = switch (choice) {
      'charts' => options.copyWith(showCharts: !options.showCharts),
      'compact' => options.copyWith(compact: !options.compact),
      'last5' => options.copyWith(recent: 5),
      'last12' => options.copyWith(recent: 12),
      'all' => options.copyWith(recent: 0),
      'reset' => const DashboardVisualOptions(),
      _ => options,
    };
    setState(() => saving = true);
    try {
      final raw = widget.store.read(DashboardVisualPrefs.key);
      final before = widget.store.readRecords(DashboardVisualPrefs.key);
      final expected = DashboardVisualPrefs.read(before, widget.scope);
      if (expected.showCharts != options.showCharts ||
          expected.compact != options.compact ||
          expected.recent != options.recent) {
        throw StateError('تغيرت التخصيصات في نافذة أخرى؛ أعد تحميلها');
      }
      await widget.store.writeRecordsBatch({
        DashboardVisualPrefs.key:
            DashboardVisualPrefs.upsert(before, widget.scope, next)
      }, expectedRaw: {
        DashboardVisualPrefs.key: raw
      });
      if (mounted) setState(() => options = next);
    } catch (e) {
      if (mounted) {
        setState(_load);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('لم تُحفظ خيارات اللوحة: ${describeError(e)}')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(widget.title,
                style: Theme.of(context).textTheme.titleSmall)),
        PopupMenuButton<String>(
            tooltip: 'تخصيص عرض اللوحة',
            enabled: !saving && error == null,
            position: PopupMenuPosition.under,
            constraints: BoxConstraints(
                minWidth: 270,
                maxWidth: AcademyPremiumMenu.width,
                maxHeight: MediaQuery.sizeOf(context).height * .7),
            icon: const Icon(Icons.tune_rounded),
            onSelected: _select,
            itemBuilder: (_) => [
                  AcademyPremiumMenu.action<String>('charts',
                      'إظهار المخططات البيانية', Icons.bar_chart_rounded,
                      selected: options.showCharts),
                  AcademyPremiumMenu.action<String>('compact', 'العرض المكثّف',
                      Icons.view_compact_alt_rounded,
                      selected: options.compact),
                  if (widget.scope == 'quiz') ...[
                    const PopupMenuDivider(),
                    AcademyPremiumMenu.section<String>(
                        'سجل المحاولات', Icons.history_rounded),
                    AcademyPremiumMenu.action<String>(
                        'last5', 'آخر 5 محاولات', Icons.filter_5_rounded,
                        selected: options.recent == 5),
                    AcademyPremiumMenu.action<String>('last12', 'آخر 12 محاولة',
                        Icons.history_toggle_off_rounded,
                        selected: options.recent == 12),
                    AcademyPremiumMenu.action<String>(
                        'all', 'جميع المحاولات', Icons.all_inclusive_rounded,
                        selected: options.recent == 0),
                  ],
                  const PopupMenuDivider(),
                  AcademyPremiumMenu.action<String>('reset',
                      'استعادة العرض الافتراضي', Icons.restart_alt_rounded),
                ]),
      ]),
      if (error != null)
        Text(error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      widget.builder(context, options),
    ]);
  }
}
