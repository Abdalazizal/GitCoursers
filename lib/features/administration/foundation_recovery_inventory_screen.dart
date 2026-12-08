import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/bounded_report_picker.dart';
import 'package:flutter/material.dart';
import '../../core/administration/recovery_inventory/inventory_report.dart';
import '../../core/administration/recovery_inventory/inventory_filter.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';
import 'widgets/recovery_inventory_summary.dart';
import 'widgets/recovery_inventory_entry_card.dart';
import 'widgets/recovery_inventory_scenario_card.dart';

class FoundationRecoveryInventoryScreen extends StatelessWidget {
  const FoundationRecoveryInventoryScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'جرد النسخ وسياسة الاحتفاظ',
      builder: (_) => _FoundationRecoveryInventoryScreenBody());
}

class _FoundationRecoveryInventoryScreenBody extends StatefulWidget {
  const _FoundationRecoveryInventoryScreenBody();

  @override
  State<_FoundationRecoveryInventoryScreenBody> createState() =>
      _InventoryState();
}

class _InventoryState extends FoundationInstitutionAdminState<
    _FoundationRecoveryInventoryScreenBody> {
  RecoveryInventoryReport? report;
  String filter = 'all', query = '';
  int generation = 0;
  @override
  void clearData() {
    report = null;
    filter = 'all';
    query = '';
    generation++;
  }

  Future<void> load() => run(() async {
        final scope = institution.text.trim();
        setState(clearData);
        bool active() => mounted && same && scope == institution.text.trim();
        final selection = await pickBoundedReports(
            maxBytes: RecoveryInventoryReport.maxBytes, active: active);
        if (selection == null || !active()) return;
        final next = RecoveryInventoryReport.parse(selection.single, scope);
        if (mounted && same && scope == institution.text.trim()) {
          setState(() {
            clearData();
            report = next;
          });
        }
      });
  @override
  Widget build(BuildContext context) {
    final r = report;
    final rows =
        r == null ? null : filterRecoveryInventory(r.entries, filter, query);
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('جرد النسخ وسياسة الاحتفاظ'),
                actions: [
                  IconButton(
                      tooltip: 'تحديث البيانات',
                      onPressed: busy || !same ? null : load,
                      icon: const Icon(Icons.refresh_rounded))
                ]),
            body: !same
                ? const Center(child: Text('تغير الحساب؛ أعد فتح الشاشة.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    const Card(
                        child: ListTile(
                            leading: Icon(Icons.info_outline),
                            title: Text('ملف محلي غير موقع'),
                            subtitle: Text(
                                'تعرض الشاشة محتوى تقرير الجرد فقط. لا تتحقق من الأرشيفات نفسها، ولا تعتبر الملف إثباتًا للصلاحيات أو أمرًا بالحذف. تاريخ النسخة مستمد من اسم الملف غير الموثق.'))),
                    institutionField(),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                        onPressed: busy ? null : load,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('فتح تقرير JSON محلي')),
                    if (busy) const LinearProgressIndicator(),
                    if (message != null) Text(message!),
                    if (r != null && rows != null) ...[
                      RecoveryInventorySummary(report: r),
                      RecoveryInventoryScenarioCard(report: r),
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          key: ValueKey(generation),
                          decoration: const InputDecoration(
                              labelText: 'بحث باسم النسخة',
                              prefixIcon: Icon(Icons.search)),
                          onChanged: (v) => setState(() => query = v)),
                      Wrap(spacing: 8, children: [
                        for (final item in const [
                          ('all', 'الكل'),
                          ('verified', 'مفحوصة'),
                          ('unverified', 'غير متحققة'),
                          ('candidate', 'للمراجعة'),
                          ('budget', 'خارج حد الفحص')
                        ])
                          ChoiceChip(
                              label: Text(item.$2),
                              selected: filter == item.$1,
                              onSelected: (_) =>
                                  setState(() => filter = item.$1))
                      ]),
                      Text('عرض ${rows.length} من ${r.entries.length}'),
                      for (final row in rows)
                        RecoveryInventoryEntryCard(entry: row),
                      OutlinedButton.icon(
                          onPressed: busy ? null : () => setState(clearData),
                          icon: const Icon(Icons.clear),
                          label: const Text('إغلاق التقرير')),
                    ]
                  ])));
  }
}
