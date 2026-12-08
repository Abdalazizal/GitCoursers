import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'foundation_policy_restore_delegation_screen.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../../core/administration/portable_policy_cipher.dart';
import '../../core/files/bounded_file_stream.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_institution_admin_session.dart';

class FoundationInstitutionPolicyBackupScreen extends StatelessWidget {
  const FoundationInstitutionPolicyBackupScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'النسخ الاحتياطي لسياسات المؤسسة',
      builder: (_) => _FoundationInstitutionPolicyBackupScreenBody());
}

class _FoundationInstitutionPolicyBackupScreenBody extends StatefulWidget {
  const _FoundationInstitutionPolicyBackupScreenBody();

  @override
  State<_FoundationInstitutionPolicyBackupScreenBody> createState() =>
      _BackupState();
}

class _BackupState extends FoundationInstitutionAdminState<
    _FoundationInstitutionPolicyBackupScreenBody> {
  final items = <Map<String, dynamic>>[];
  String? cursor;
  Map<String, dynamic>? preview;
  @override
  void clearData() {
    items.clear();
    cursor = null;
    preview = null;
  }

  Future<void> delegate({bool issue = false}) async {
    final scope = institution.text.trim(), p = preview;
    if (!same || busy || scope.isEmpty || issue && p == null) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => FoundationPolicyRestoreDelegationScreen(
            institutionId: scope,
            backupId: issue ? (p!['backup'] as Map)['id'] as String : null,
            expectedDigest:
                issue ? (p!['current'] as Map)['digest'] as String : null)));
    if (mounted && same) setState(() => preview = null);
  }

  Future<void> load({bool more = false}) => run(() async {
        final r = await call('foundationListInstitutionPolicyBundles', {
          'institutionId': institution.text.trim(),
          'cursor': more ? cursor : null
        });
        setState(() {
          if (!more) items.clear();
          items.addAll((r['items'] as List)
              .map((x) => Map<String, dynamic>.from(x as Map)));
          cursor = r['nextCursor'] as String?;
        });
      });
  Future<void> create() => run(() async {
        final r = await call('foundationCreateInstitutionPolicyBundle',
            {'institutionId': institution.text.trim(), 'schema': 2});
        setState(() => message = r['existing'] == true
            ? 'نسخة مطابقة موجودة مسبقًا.'
            : 'حُفظت نسخة السياسات الست.');
      });
  Future<void> inspect(String id) => run(() async {
        setState(() => preview = null);
        final r = await call('foundationPreviewInstitutionPolicyBundle',
            {'institutionId': institution.text.trim(), 'backupId': id});
        setState(() => preview = r);
      });
  Future<void> restore() async {
    final p = preview;
    final scope = institution.text.trim();
    if (p == null) return;
    final reason = await reasonDialog('استعادة السياسات المحددة',
        'تُحفظ كمراجعات جديدة في معاملة واحدة. قد تعيد تفعيل المساعد أو التنبيهات وفق القيم المحفوظة. لا تُستعاد مفاتيح التوقيع أو حالات الطوارئ أو الموافقات الشخصية. إذا كانت سياسة النقاط موروثة فستستخدم إعدادات المنصة الحالية.');
    if (reason == null ||
        !mounted ||
        !same ||
        scope != institution.text.trim() ||
        !identical(p, preview)) {
      return;
    }
    await run(() async {
      await call('foundationRestoreInstitutionPolicyBundle', {
        'institutionId': scope,
        'backupId': (p['backup'] as Map)['id'],
        'expectedDigest': (p['current'] as Map)['digest'],
        'reason': reason
      });
      setState(() {
        preview = null;
        message = 'استعيدت السياسات المحددة كمراجعات جديدة.';
      });
    });
  }

  Future<String?> passwordDialog(bool exporting) async {
    String password = '', repeat = '';
    final result = await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                    title: Text(exporting
                        ? 'تشفير النسخة الخارجية'
                        : 'فتح النسخة المشفرة'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text(
                          'كلمة السر لا تُرسل للخادم. فقدانها يعني تعذر فتح الملف.'),
                      TextField(
                          obscureText: true,
                          enableSuggestions: false,
                          autocorrect: false,
                          maxLength: 128,
                          onChanged: (v) => update(() => password = v),
                          decoration: const InputDecoration(
                              labelText: 'كلمة السر (12 حرفًا على الأقل)')),
                      if (exporting)
                        TextField(
                            obscureText: true,
                            enableSuggestions: false,
                            autocorrect: false,
                            maxLength: 128,
                            onChanged: (v) => update(() => repeat = v),
                            decoration: const InputDecoration(
                                labelText: 'تأكيد كلمة السر')),
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: password.length < 12 ||
                                  exporting && repeat != password
                              ? null
                              : () => Navigator.pop(ctx, password),
                          child: const Text('متابعة'))
                    ])));
    if (!mounted || !same) return null;
    return result;
  }

  Future<void> exportPortable() async {
    final selected = preview?['backup'];
    if (selected is! Map || busy || !same) return;
    final scope = institution.text.trim();
    final password = await passwordDialog(true);
    if (password == null ||
        !same ||
        scope != institution.text.trim() ||
        !identical(preview?['backup'], selected)) {
      return;
    }
    await run(() async {
      final raw = await PortablePolicyCipher.encrypt(
          Map<String, dynamic>.from(selected), password);
      if (!mounted || !same || scope != institution.text.trim()) return;
      final file = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ نسخة سياسات مشفرة خارج النظام',
          fileName: 'shca_policy_${selected['id']}.shcapolicy',
          type: FileType.custom,
          allowedExtensions: ['shcapolicy'],
          bytes: Uint8List.fromList(utf8.encode(raw)));
      if (mounted && same) {
        setState(() => message = file == null
            ? 'أُلغي حفظ النسخة.'
            : 'تم طلب حفظ الملف المشفر؛ احتفظ به في موقع مستقل.');
      }
    });
  }

  Future<void> importPortable() async {
    if (busy || !same || institution.text.trim().isEmpty) return;
    final scope = institution.text.trim();
    final reason = await reasonDialog('تسجيل نسخة خارجية',
        'ستُسجل نسخة احتياطية فقط للمؤسسة نفسها. لن تُغير أي سياسة حية؛ يلزم معاينة ثم استعادة منفصلة.');
    if (reason == null || !same || scope != institution.text.trim()) return;
    final password = await passwordDialog(false);
    if (password == null || !same || scope != institution.text.trim()) return;
    await run(() async {
      final selected = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['shcapolicy'],
          withData: false,
          withReadStream: true);
      bool active() => same && mounted && scope == institution.text.trim();
      if (selected == null || !active()) return;
      final file = selected.files.single;
      if (file.readStream == null) {
        throw const FormatException('قراءة الملف التدريجية غير متاحة');
      }
      final bytes = await readBoundedFile(file.readStream!,
          size: file.size,
          maxBytes: PortablePolicyCipher.maxFileBytes,
          active: active);
      if (!active()) return;
      final portable = await PortablePolicyCipher.decrypt(
          utf8.decode(bytes), password, scope);
      if (!mounted || !same || scope != institution.text.trim()) return;
      final r = await call('foundationRegisterPortablePolicyBundle',
          {'institutionId': scope, 'portable': portable, 'reason': reason});
      setState(() => message = r['existing'] == true
          ? 'هذه النسخة مسجلة بالفعل.'
          : 'تم تسجيل النسخة دون تغيير السياسات.');
    });
  }

  String summary(Map s) {
    final c = s['catalog'] as Map,
        g = s['share'] as Map,
        p = s['participation'] as Map;
    final o = p['override'] as Map?;
    return 'كتالوج: ${(c['levels'] as List).length} رتب، ${(c['badges'] as List).length} شارات، لوحة الشرف ${c['boardEnabled'] == true ? 'متاحة' : 'معطلة'}\nرموز: ${g['dailyLimit']} يوميًا، ${g['maxHours']} ساعة، ${g['enabled'] == true ? 'متاحة' : 'معطلة'}\nالنقاط: ${o == null ? 'وراثة المنصة' : '${o['pointsPerActivity']} للنشاط / ${o['pointsPerLevel']} للمستوى • شارات المشاركة: ${o['firstBadge']}/${o['lessonBadge']}/${o['loadedBadge']}'}';
  }

  Widget detail(String label, Map s) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: Theme.of(context).textTheme.titleMedium),
            Text(summary(s)),
            if (s['assistant'] is Map) ...[
              const Divider(),
              Text('المساعد: ${s['assistant']}'),
              Text('التنبيهات: ${s['calendarPush']}'),
              Text('التوصيات: ${s['recommendations']}')
            ],
            for (final x in (s['catalog'] as Map)['levels'] as List)
              Text('${x['name']}: ${x['minimum']}'),
            for (final x in (s['catalog'] as Map)['badges'] as List)
              Text(
                  '${x['name']} • ${x['metric']} ≥ ${x['minimum']} • ${x['enabled'] == true ? 'مفعلة' : 'معطلة'}${x['additional'] != null ? ' • ${x['conditionMode']} ${x['additional']}' : ''} • ${x['style'] ?? 'افتراضي'}')
          ])));
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('النسخ الاحتياطي لسياسات المؤسسة')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (!same)
              const Text('تغير الحساب؛ أعد فتح الشاشة.')
            else ...[
              institutionField(),
              const Text(
                  'نسخة إعدادات ستة أنظمة داخل قاعدة البيانات. لا تشمل حسابات الطلاب أو ملفاتهم أو المفاتيح ؛ ويمكن حفظ السياسات في ملف خارجي مشفر واستيراده للمؤسسة نفسها. تدعم قراءة النسخ القديمة ذات السياسات الثلاث.'),
              FilledButton(
                  onPressed: busy ? null : create,
                  child: const Text('إنشاء نسخة موحدة')),
              OutlinedButton(
                  onPressed: busy ? null : () => load(),
                  child: const Text('عرض النسخ')),
              OutlinedButton(
                  onPressed: busy ? null : () => delegate(),
                  child: const Text('مراجعة وإلغاء تفويضات الاستعادة')),
              OutlinedButton.icon(
                  onPressed: busy ? null : importPortable,
                  icon: const Icon(Icons.file_open),
                  label: const Text('استيراد نسخة خارجية مشفرة')),
              if (busy) const LinearProgressIndicator(),
              if (message != null) Text(message!),
              for (final r in items)
                Card(
                    child: ListTile(
                        title: Text('مراجعات ${r['revisions']}'),
                        subtitle: Text(
                            '${DateTime.fromMillisecondsSinceEpoch(r['createdAtMs'] as int).toLocal()}'),
                        onTap: busy ? null : () => inspect(r['id'] as String))),
              if (cursor != null)
                OutlinedButton(
                    onPressed: busy ? null : () => load(more: true),
                    child: const Text('المزيد')),
              if (preview != null) ...[
                detail(
                    'الحالي', (preview!['current'] as Map)['settings'] as Map),
                detail('النسخة المختارة',
                    (preview!['backup'] as Map)['settings'] as Map),
                OutlinedButton.icon(
                    onPressed: busy ? null : exportPortable,
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('حفظ نسخة خارجية مشفرة')),
                OutlinedButton.icon(
                    onPressed: busy ? null : () => delegate(issue: true),
                    icon: const Icon(Icons.admin_panel_settings_outlined),
                    label: const Text('تفويض استعادة النسخة المعاينة')),
                FilledButton(
                    onPressed: busy ? null : restore,
                    child: const Text('استعادة الإعدادات المحددة'))
              ]
            ]
          ])));
}
