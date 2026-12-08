import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/academy_select_field.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/enterprise/enterprise_field_config.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/reference_design_shell.dart';
import '../../app/widgets/premium_stat_grid.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Each of the 136 schema-backed modules has an independent field designer.
/// Does not alter immutable technical keys or discard previous record values.
class EnterpriseFieldStudioScreen extends StatefulWidget {
  const EnterpriseFieldStudioScreen(
      {super.key,
      required this.store,
      required this.moduleId,
      required this.moduleTitle,
      required this.fields});
  final LocalStore store;
  final String moduleId;
  final String moduleTitle;
  final List<Map<String, dynamic>> fields;
  @override
  State<EnterpriseFieldStudioScreen> createState() =>
      _EnterpriseFieldStudioState();
}

class _EnterpriseFieldStudioState extends State<EnterpriseFieldStudioScreen> {
  late List<Map<String, dynamic>> fields;
  bool saving = false;
  String? error;
  late final String keyName = EnterpriseFieldConfig.key(widget.moduleId);
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    try {
      fields = EnterpriseFieldConfig.effective(
          widget.fields, widget.store.readRecords(keyName));
      error = null;
    } catch (e) {
      fields = EnterpriseFieldConfig.effective(widget.fields, const []);
      error =
          'تعذر قراءة التخصيصات؛ لن يُستبدل الملف غير المقروء: ${describeError(e)}';
    }
  }

  Future<void> _rename(Map<String, dynamic> item) async {
    final controller =
        TextEditingController(text: item['label']?.toString() ?? '');
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                title: const Text('تغيير اسم الحقل الظاهر'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('المفتاح التقني ثابت: ${item['key']}'),
                  const SizedBox(height: 12),
                  TextField(
                      controller: controller,
                      autofocus: true,
                      maxLength: 90,
                      decoration: const InputDecoration(
                          labelText: 'اسم الحقل',
                          border: OutlineInputBorder())),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('اعتماد الاسم'))
                ],
              )));
      if (accepted == true && controller.text.trim().isNotEmpty && mounted) {
        setState(() => item['label'] = controller.text.trim());
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _color(Map<String, dynamic> item) async {
    final text =
        TextEditingController(text: item['fillColor']?.toString() ?? '');
    try {
      final accepted = await horizonShowDialog<bool>(
          context: context,
          builder: (dialog) => DiscardChangesGuard(
              controllers: [text],
              child: AlertDialog(
                  title: const Text('لون خلفية الحقل'),
                  content: TextField(
                      controller: text,
                      maxLength: 6,
                      decoration: const InputDecoration(
                          prefixText: '#',
                          labelText: 'رمز لون HEX أو فارغ',
                          border: OutlineInputBorder())),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: const Text('تطبيق')),
                  ])));
      if (accepted == true && mounted) {
        final value = text.text.trim().replaceFirst('#', '');
        if (value.isNotEmpty && !RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('لون غير صالح؛ استخدم 6 رموز HEX')));
          return;
        }
        setState(() => item['fillColor'] = value.toUpperCase());
      }
    } finally {
      text.dispose();
    }
  }

  Future<void> _save({bool reset = false}) async {
    if (saving || error != null) return;
    final values =
        reset ? <Map<String, dynamic>>[] : EnterpriseFieldConfig.encode(fields);
    final problems =
        EnterpriseFieldConfig.validateSettings(widget.fields, values);
    if (problems.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problems.first)));
      return;
    }
    setState(() => saving = true);
    try {
      final expected = widget.store.read(keyName);
      await widget.store.writeRecordsBatch({keyName: values},
          expectedRaw: {keyName: expected});
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('لم تُحفظ إعدادات الحقول: ${describeError(e)}')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(title: Text('تصميم حقول ${widget.moduleTitle}')),
        bottomNavigationBar: SafeArea(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: LayoutBuilder(builder: (context, box) {
                  final restore = OutlinedButton.icon(
                      onPressed: saving || error != null
                          ? null
                          : () => _save(reset: true),
                      icon: const Icon(Icons.settings_backup_restore_rounded),
                      label: const Text('استعادة الأصل'));
                  final save = FilledButton.icon(
                      onPressed: saving || error != null ? null : _save,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('حفظ تخصيص الحقول'));
                  return box.maxWidth < 460
                      ? Column(mainAxisSize: MainAxisSize.min, children: [
                          SizedBox(width: double.infinity, child: save),
                          const SizedBox(height: 8),
                          SizedBox(width: double.infinity, child: restore),
                        ])
                      : Row(children: [
                          restore,
                          const SizedBox(width: 10),
                          Expanded(child: save),
                        ]);
                }))),
        body: error != null
            ? Center(
                child: Padding(
                    padding: const EdgeInsets.all(20), child: Text(error!)))
            : HorizonReorderableListView.builder(
                header: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ReferenceHeroDeck(
                      title: 'استوديو تصميم الحقول',
                      subtitle:
                          'اسحب لإعادة الترتيب، واضبط ظهور الحقول واللون والزوايا والالتزام. تظل المفاتيح التقنية والقيم المسجلة محفوظة.',
                      icon: Icons.tune_rounded,
                      compact: true,
                      metrics: [
                        PremiumStat(
                            label: 'إجمالي الحقول',
                            count: fields.length,
                            icon: Icons.view_column_outlined),
                        PremiumStat(
                            label: 'حقول ظاهرة',
                            count: fields
                                .where((e) => e['visible'] != false)
                                .length,
                            icon: Icons.visibility_outlined),
                        PremiumStat(
                            label: 'حقول مطلوبة',
                            count: fields
                                .where((e) => e['required'] == true)
                                .length,
                            icon: Icons.check_circle_outline),
                      ],
                    )),
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                buildDefaultDragHandles: false,
                itemCount: fields.length,
                onReorder: (oldIndex, newIndex) => setState(() {
                  if (newIndex > oldIndex) newIndex--;
                  fields.insert(newIndex, fields.removeAt(oldIndex));
                }),
                itemBuilder: (context, index) {
                  final entry = fields[index];
                  return HorizonPanel(
                      padding: EdgeInsets.zero,
                      key: ValueKey(entry['key']),
                      child: Column(children: [
                        HorizonListRow(
                            leading: ReorderableDragStartListener(
                                index: index,
                                child:
                                    const Icon(Icons.drag_indicator_rounded)),
                            title: Text(entry['label']?.toString() ??
                                entry['key'].toString()),
                            subtitle:
                                Text('${entry['key']}  ·  ${entry['type']}'),
                            trailing: IconButton(
                                tooltip: 'تغيير الاسم الظاهر',
                                onPressed: () => _rename(entry),
                                icon: const Icon(Icons.edit_outlined))),
                        Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Row(children: [
                              Expanded(
                                  child: SwitchListTile.adaptive(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text('إظهار'),
                                      value: entry['visible'] != false,
                                      onChanged: (value) => setState(() {
                                            entry['visible'] = value;
                                            if (!value) {
                                              entry['required'] = false;
                                            }
                                          }))),
                              const SizedBox(width: 16),
                              Expanded(
                                  child: SwitchListTile.adaptive(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text('مطلوب'),
                                      value: entry['required'] == true,
                                      onChanged: entry['visible'] == false
                                          ? null
                                          : (value) => setState(() =>
                                              entry['required'] = value))),
                            ])),
                        Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                                14, 0, 14, 12),
                            child: Wrap(
                                alignment: WrapAlignment.start,
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  OutlinedButton.icon(
                                      onPressed: () => _color(entry),
                                      icon:
                                          const Icon(Icons.color_lens_outlined),
                                      label: Text(entry['fillColor']
                                                  ?.toString()
                                                  .isEmpty ==
                                              true
                                          ? 'خلفية افتراضية'
                                          : '#${entry['fillColor']}')),
                                  SizedBox(
                                      width: 178,
                                      child: AcademySelectField<int>(
                                          label: 'استدارة الزوايا',
                                          icon: Icons.rounded_corner,
                                          value:
                                              entry['cornerRadius'] as int? ??
                                                  12,
                                          options: {
                                            for (final value in const [
                                              8,
                                              12,
                                              16,
                                              20,
                                              24,
                                              32
                                            ])
                                              value: '$value بكسل'
                                          },
                                          onChanged: (value) => setState(() =>
                                              entry['cornerRadius'] =
                                                  value ?? 12))),
                                ])),
                      ]));
                },
              ),
      );
}
