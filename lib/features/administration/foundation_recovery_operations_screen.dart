import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import 'foundation_enterprise_cycle_screen.dart';
import 'foundation_bundle_rehearsal_screen.dart';
import 'foundation_bundle_migration_screen.dart';
import 'foundation_bundle_retention_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'foundation_design.dart';
import 'foundation_institution_readiness_screen.dart';
import 'foundation_recovery_inventory_screen.dart';
import 'foundation_recovery_replica_screen.dart';
import 'foundation_recovery_cycle_screen.dart';
import 'foundation_recovery_bundle_screen.dart';
import 'foundation_bundle_cycle_screen.dart';
import 'foundation_bundle_audit_screen.dart';

/// Operator workflow for the separate Admin SDK tool. No credentials or backup
/// contents are entered into the mobile application; no cloud write from here.
class FoundationRecoveryOperationsScreen extends StatefulWidget {
  const FoundationRecoveryOperationsScreen({super.key});
  @override
  State<FoundationRecoveryOperationsScreen> createState() => _RecoveryState();
}

class _RecoveryState extends State<FoundationRecoveryOperationsScreen> {
  final _institution = TextEditingController();
  final _source = TextEditingController();
  final _target = TextEditingController();
  final _stage = TextEditingController();
  final _approval = TextEditingController();
  final _repairApproval = TextEditingController();
  final _cycleApproval = TextEditingController();
  final _bundleStageApproval = TextEditingController();
  final _bundleRehearsalApproval = TextEditingController();
  final _enterpriseApproval = TextEditingController();
  final _enterpriseRun = TextEditingController();
  final _policyBatchApproval = TextEditingController();
  bool _validProject(String v) =>
      RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(v);
  bool get _validSource =>
      RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(_institution.text) &&
      !RegExp(r'^__.*__$').hasMatch(_institution.text) &&
      _validProject(_source.text);
  bool get _valid =>
      _validSource &&
      _validProject(_target.text) &&
      _source.text != _target.text;
  bool get _validStage => RegExp(r'^[a-f0-9]{64}$').hasMatch(_stage.text);
  @override
  void dispose() {
    _institution.dispose();
    _source.dispose();
    _target.dispose();
    _stage.dispose();
    _approval.dispose();
    _repairApproval.dispose();
    _cycleApproval.dispose();
    _bundleStageApproval.dispose();
    _bundleRehearsalApproval.dispose();
    _enterpriseApproval.dispose();
    _enterpriseRun.dispose();
    _policyBatchApproval.dispose();
    super.dispose();
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم نسخ الأمر فقط؛ لم يتم تنفيذه.')));
    }
  }

  Widget _field(TextEditingController c, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
          inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
          controller: c,
          onChanged: (_) => setState(() {}),
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: label),
          textDirection: TextDirection.ltr));
  Widget _command(
          String title, String command, bool enabled, String description) =>
      Card(
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(description),
                    if (enabled) ...[
                      const SizedBox(height: 10),
                      SelectableText(command, textDirection: TextDirection.ltr)
                    ],
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                        onPressed: enabled ? () => _copy(command) : null,
                        icon: const Icon(Icons.copy),
                        label: const Text('نسخ الأمر')),
                  ])));
  @override
  Widget build(BuildContext context) {
    final i = _institution.text,
        s = _source.text,
        t = _target.text,
        f = _stage.text;
    final approval = _approval.text,
        repairApproval = _repairApproval.text,
        cycleApproval = _cycleApproval.text;
    final stageApproved =
        _valid && RegExp(r'^[a-f0-9]{64}$').hasMatch(_bundleStageApproval.text);
    final repairApproved =
        _validSource && RegExp(r'^[a-f0-9]{64}$').hasMatch(repairApproval);
    final cycleApproved =
        _validSource && RegExp(r'^[a-f0-9]{64}$').hasMatch(cycleApproval);
    final demo =
        _valid && t.startsWith('demo-shca-') && t.length > 'demo-shca-'.length;
    final approved = demo && RegExp(r'^[a-f0-9]{64}$').hasMatch(approval);
    final rehearsalApproved = demo &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(_bundleRehearsalApproval.text);
    const npm = 'npm --silent --prefix backend run recovery --';
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(title: const Text('مركز التعافي المؤسسي')),
            body: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child:
                        ListView(padding: const EdgeInsets.all(16), children: [
                      const Card(
                          child: ListTile(
                              leading:
                                  Icon(Icons.admin_panel_settings_outlined),
                              title: Text('مسار تشغيل مسؤول البنية التحتية'),
                              subtitle: Text(
                                  'الأوامر تُشغّل خارج التطبيق باستخدام حساب خدمة مقيّد. الشاشة لا تتصل بمشروع التعافي ولا تعرض حالة تنفيذ غير مؤكدة.'))),
                      const Card(
                          child: ListTile(
                              leading: Icon(Icons.lock_outline),
                              title: Text('نسخ كامل لسجلات عشرة أقسام محددة'),
                              subtitle: Text(
                                  'قد يتضمن الأرشيف مفاتيح الإجابات والمحتوى الخاص. لا يتضمن جميع المجموعات الفرعية أو حسابات المستخدمين أو ملفات الوسائط.'))),
                      FilledButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationInstitutionReadinessScreen())),
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('فتح فحص الجاهزية الفعلي')),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationRecoveryCycleScreen())),
                          icon: const Icon(Icons.monitor_heart_outlined),
                          label: const Text('مراقبة دورة النسخ وجدولتها')),
                      const Card(
                          child: ListTile(
                              leading: Icon(Icons.schedule),
                              title: Text('دورة النسخ اليومية'),
                              subtitle: Text(
                                  'استخدم ملف إعداد recovery-cycle-config وأمر cycle-preview ثم cycle-run أو أدوات Windows. الدورة تنشئ النسخة الأساسية والثانية وتراجع السياسة، دون حذف. راجع دليل V6.192.'))),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationRecoveryBundleScreen())),
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: const Text('مراجعة حزمة البيانات والوسائط')),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationBundleCycleScreen())),
                          icon: const Icon(Icons.timeline),
                          label: const Text(
                              'تاريخ الدورات ومطابقة تقارير التخزين')),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationBundleAuditScreen())),
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('مطابقة الحزم وإصلاح الفجوات')),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationBundleMigrationScreen())),
                          icon: const Icon(Icons.compare_arrows),
                          label: const Text('استوديو مراجعة الترحيل')),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationBundleRetentionScreen())),
                          icon: const Icon(Icons.rule),
                          label: const Text('سياسة الاحتفاظ بالحزم الموحدة')),
                      const SizedBox(height: 16),
                      _field(_institution, 'معرف المؤسسة'),
                      _field(_source, 'مشروع المصدر'),
                      _field(_target, 'مشروع التعافي المعزول'),
                      if (!_valid)
                        const Text(
                            'أدخل معرفات صالحة، ويجب أن يختلف مشروع التعافي عن المصدر.'),
                      const Text(
                          'اضبط متغيرات البيئة الآمنة SHCA_RECOVERY_PASSWORD وGOOGLE_CLOUD_PROJECT وSHCA_RECOVERY_TARGET وفق دليل الإصدار. لا تحفظ كلمة المرور في سجل الأوامر.'),
                      _command(
                          '1 — التصدير المشفر',
                          '$npm export $i $s academic-backup.shcaenc --include-sensitive-academic-content',
                          _validSource,
                          'قراءة الأقسام المحددة بعد ضبط مشروع المصدر؛ لا يتغير الأصل.'),
                      _command(
                          '2 — التحقق',
                          '$npm verify $i academic-backup.shcaenc',
                          _validSource,
                          'مطابقة نطاق المؤسسة وبصمة المحتوى والتشفير.'),
                      _command(
                          'جرد أسماء دورات الحزم',
                          '$npm bundle-catalog primary-directory replica-directory',
                          true,
                          'يقرأ أسماء مجلدات الدورات فقط؛ لا يتحقق من المحتوى. استبدل المسارات بأسماء مجلداتك.'),
                      _command(
                          'ملخص تقارير دورة الحزم',
                          '$npm bundle-cycle-summary $i $s report-directory',
                          _validSource,
                          'قراءة التقارير المحلية دون مفاتيح التشفير؛ لا يثبت وجود الحزم.'),
                      _command(
                          'فحص مطابقة الحزم وإخراج التقرير',
                          '$npm bundle-audit-report $i $s primary-directory replica-directory bundle-audit.json RUN_ID',
                          _validSource,
                          'استبدل المسارات ومعرفات الدورات. حد 20 دورة و1 GiB قبل فحص التشفير.'),
                      _command(
                          'معاينة إصلاح حزمة مفقودة',
                          '$npm bundle-repair-preview $i $s primary-directory replica-directory primary-to-replica RUN_ID',
                          _validSource,
                          'معاينة اتجاه النسخ فقط؛ يتطلب معرفة بصمة الموافقة. لا يستبدل مجلدًا موجودًا. راجع دليل V6.194.'),
                      _command(
                          'معاينة إعداد دورة البيانات والوسائط',
                          '$npm bundle-cycle-preview recovery-bundle-cycle.json',
                          true,
                          'إعداد جديد يجمع البيانات والوسائط المنشورة والنسخة الثانية. راجع دليل V6.193؛ يتطلب اعتمادًا صريحًا ومجلدات مستقلة.'),
                      const Card(
                          child: ListTile(
                              leading: Icon(Icons.schedule),
                              title:
                                  Text('جدولة Windows لحزمة البيانات والوسائط'),
                              subtitle: Text(
                                  'راجع START_V6199_HERE_AR.md. أنشئ ملفي أسرار DPAPI مستقلين، ثم عاين REGISTER_BUNDLE_CYCLE_WINDOWS.ps1 قبل التسجيل الصريح. يعمل للمستخدم الحالي أثناء تسجيل الدخول فقط، وليس مجدولًا سحابيًا.'))),
                      _command(
                          'تصدير الوسائط وفق الأرشيف الأكاديمي',
                          '$npm bundle-export-media $i $s academic-backup.shcaenc $s.firebasestorage.app media-backup',
                          _validSource,
                          'تصدير الوسائط المنشورة المطابقة للأرشيف المحدد. تأكد من اسم bucket واضبط كلمة مرور الوسائط منفصلة.'),
                      _command(
                          'معاينة حزمة التعافي الموحدة',
                          '$npm bundle-preview $i $s academic-backup.shcaenc media-backup recovery-bundle',
                          _validSource,
                          'تتحقق الأداة من تطابق السجلات والمرفقات وتصدر بصمة اعتماد. راجع دليل V6.193 لإنشاء الحزمة.'),
                      _command(
                          'فحص الحزمة الموحدة',
                          '$npm bundle-verify $i $s recovery-bundle',
                          _validSource,
                          'فحص التشفير وبصمات الملفات وتطابق محتوى الأرشيفين.'),
                      _command(
                          'تقرير الحزمة الموحدة',
                          '$npm bundle-report $i $s recovery-bundle bundle-report.json',
                          _validSource,
                          'إنشاء تقرير محلي جديد بعد فحص الحزمة؛ يمكن فتحه من شاشة المراجعة.'),
                      _command(
                          'معاينة ترحيل حزم مؤسسية',
                          '$npm bundle-migration-report $i $s source-bundle $t target-bundle migration.json',
                          _valid,
                          'مقارنة حزمتين متحققتين دون كتابة إنتاجية؛ يمكن ضبط كلمات مرور الوجهة مستقلة. استعرض التقرير في الاستوديو.'),
                      _command(
                          'معاينة إنشاء حزمة ترحيل محلية',
                          '$npm bundle-stage-preview $i $s source-bundle $t target-bundle offline-stage',
                          _valid,
                          'يربط الاعتماد بالحزمتين ومساراتهما والوجهة الجديدة. يجب ألا تكون هناك تعارضات أو علاقات معطلة.'),
                      _field(_bundleStageApproval,
                          'بصمة موافقة إنشاء الحزمة المحلية'),
                      _command(
                          'إنشاء اتحاد مشفر معتمد',
                          '$npm bundle-stage-create $i $s source-bundle $t target-bundle offline-stage ${_bundleStageApproval.text}',
                          stageApproved,
                          'يتطلب SHCA_STAGE_RECOVERY_PASSWORD وSHCA_STAGE_MEDIA_PASSWORD. ينتج مجلدًا محليًا جديدًا لا يكتب إلى Firebase. لا تضع الناتج في دورة نسخ المصدر أو الوجهة.'),
                      _command(
                          'التحقق المستقل من الحزمة المنشأة',
                          '$npm bundle-stage-verify $i $s $t offline-stage',
                          _valid,
                          'يفحص الحزمة المشفرة وتقريرها مجددًا. استورد stage_report.json في استوديو مراجعة الترحيل. لا تستعد إلى الإنتاج.'),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationBundleRehearsalScreen())),
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('مراجعة الاستعادة المعزولة')),
                      _command(
                          'معاينة استعادة الحزمة إلى محاكي معزول',
                          '$npm bundle-rehearsal-preview $i $s recovery-bundle $t local-media',
                          demo,
                          'يتطلب مجلد وسائط مستقلًا وخطة موافقة؛ لا يكتب إلى الإنتاج.'),
                      _field(_bundleRehearsalApproval,
                          'بصمة موافقة الاستعادة المعزولة'),
                      _command(
                          'تنفيذ الاستعادة المعزولة',
                          '$npm bundle-rehearsal-run $i $s recovery-bundle $t local-media REHEARSE:$t:$i ${_bundleRehearsalApproval.text} --allow-local-plaintext-media',
                          rehearsalApproved,
                          'يتطلب محاكي Firestore محليًا وموافقة واعية على تخزين الوسائط غير المشفرة في مجلد خاص. راجع START_V6200_HERE_AR.md.'),
                      _command(
                          'التحقق من الاستعادة المعزولة',
                          '$npm bundle-rehearsal-check $i $s recovery-bundle $t local-media REHEARSE:$t:$i ${_bundleRehearsalApproval.text}',
                          rehearsalApproved,
                          'قراءة مستقلة لقاعدة الاختبار والوسائط المحلية؛ لا يكتب إلى الإنتاج.'),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationEnterpriseCycleScreen())),
                          icon: const Icon(Icons.history),
                          label: const Text('دورات النسخ المؤسسية الشاملة')),
                      _command(
                          'معاينة دورة البيانات والوسائط والسياسات',
                          '$npm enterprise-cycle-preview bundle-cycle.json',
                          _validSource,
                          'موافقة مستقلة على ثلاثة أنواع من الأرشيفات وكلمات مرور مختلفة.'),
                      _field(
                          _enterpriseApproval, 'بصمة موافقة الدورة المؤسسية'),
                      _command(
                          'تنفيذ الدورة المؤسسية',
                          '$npm enterprise-cycle-run bundle-cycle.json ${_enterpriseApproval.text} --include-academic-media-and-policy-history',
                          _validSource &&
                              RegExp(r'^[a-f0-9]{64}$')
                                  .hasMatch(_enterpriseApproval.text),
                          'تُشغّل خارج التطبيق بعد إعداد هوية قراءة مقيدة والأسرار الثلاثة. لا تُعد اللقطات متزامنة ذرّيًا.'),
                      _field(_enterpriseRun, 'معرف دورة مؤسسية مكتملة UUID'),
                      _command(
                          'فحص مستقل للنسخ الثلاثية',
                          '$npm enterprise-cycle-audit bundle-cycle.json ${_enterpriseRun.text} enterprise-audit.json',
                          _validSource &&
                              RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
                                  .hasMatch(_enterpriseRun.text),
                          'يتحقق من الحزم الأكاديمية والوسائط والسياسات في المجلدين. يتطلب الأسرار الثلاثة؛ لا يحذف أو يستبدل الملفات.'),
                      _command(
                          'معاينة استعادة أرشيف السياسات المجزأة',
                          '$npm policy-history-batch-preview $i $s policy.enc $t',
                          demo && t.startsWith('demo-shca-policy-'),
                          'استعادة حتى 6000 سجل إلى محاكي معزول.'),
                      _field(_policyBatchApproval,
                          'بصمة خطة استعادة السياسات المجزأة'),
                      _command(
                          'استعادة السياسات المجزأة',
                          '$npm policy-history-batch-rehearse $i $s policy.enc $t REHEARSE:$t:$i ${_policyBatchApproval.text}',
                          demo &&
                              t.startsWith('demo-shca-policy-') &&
                              RegExp(r'^[a-f0-9]{64}$')
                                  .hasMatch(_policyBatchApproval.text),
                          'إنشاء فقط على المحاكي؛ يمكن استئناف الدفعات بعد التحقق من الجزء السابق.'),
                      _command(
                          'تحقق من استعادة السياسات',
                          '$npm policy-history-batch-check $i $s policy.enc $t REHEARSE:$t:$i ${_policyBatchApproval.text}',
                          demo &&
                              t.startsWith('demo-shca-policy-') &&
                              RegExp(r'^[a-f0-9]{64}$')
                                  .hasMatch(_policyBatchApproval.text),
                          'قراءة ومطابقة حالة الدفعات دون كتابة.'),
                      const Card(
                          child: ListTile(
                              leading: Icon(Icons.dns_outlined),
                              title: Text('جدولة خادم Linux'),
                              subtitle: Text(
                                  'وحدات systemd في deploy/recovery-systemd؛ تتطلب إعداد هوية الخدمة والمجلدات وملفي الأسرار واعتماد إعداد الدورة. لم تُسجّل خدمة من التطبيق.'))),
                      _command(
                          'معاينة سياسة الاحتفاظ بالحزم',
                          '$npm bundle-retention-report $i $s primary-directory replica-directory report-directory 3 5 30 retention.json',
                          _validSource,
                          'فحص جميع الدورات حتى 20 وتطبيق سياسة مراجعة فقط. لا حذف، وتواريخ التقارير غير موثقة.'),
                      _command(
                          '3 — فحص العلاقات',
                          '$npm audit $i academic-backup.shcaenc',
                          _validSource,
                          'تقرير جاهزية منفصل عن صلاحية الأرشيف.'),
                      _command(
                          '4 — إنشاء منطقة التعافي',
                          '$npm stage $i academic-backup.shcaenc $t STAGE:$t:$i',
                          _valid,
                          'بعد ضبط مشروع التعافي وقواعد الوصول؛ كتابة مشفرة في منطقة معزولة فقط.'),
                      _field(_stage, 'بصمة منطقة التعافي (64 محرفًا)'),
                      _command(
                          '5 — استرجاع الأرشيف',
                          '$npm recover-stage $i $t $f RECOVER:$t:$i recovered.shcaenc',
                          _valid && _validStage,
                          'استرجاع نسخة مشفرة جديدة من المنطقة المتحقق منها، دون استبدال ملف موجود.'),
                      _command(
                          '6 — تشغيل النسخ المجدول مرة واحدة',
                          '$npm scheduled-export $i $s backups --include-sensitive-academic-content',
                          _validSource,
                          'مجلد backups موجود مسبقًا؛ اربط الأمر بمجدول نظام التشغيل بعد إعداد الحساب وكلمة المرور.'),
                      _command(
                          '7 — مطابقة المرفقات المنشورة',
                          '$npm verify-media $i academic-backup.shcaenc media-archive',
                          _validSource,
                          'يتحقق من محتوى أرشيف الوسائط المشفر ومطابقته لبيانات السجلات. يتطلب كلمة مرور الوسائط المستقلة.'),
                      _command(
                          '8 — معاينة تجربة الاستعادة',
                          '$npm rehearsal-preview $i academic-backup.shcaenc',
                          _validSource,
                          'فحص العلاقات والأنواع والحدود قبل تجربة محلية معزولة. الحد 200 سجل و3 MiB.'),
                      _command(
                          '9 — معاينة الاستعادة المجزأة',
                          '$npm batch-preview $i academic-backup.shcaenc',
                          _validSource,
                          'ترتيب التبعيات وتقسيم حتى 6000 سجل حسب حدود الأرشيف. كل دفعة بحد أقصى 100 سجل و2 MiB من الترميز.'),
                      _field(_approval,
                          'بصمة موافقة المعاينة المجزأة (64 محرفًا)'),
                      _command(
                          '10 — استعادة مجزأة قابلة للاستئناف',
                          '$npm batch-rehearse $i academic-backup.shcaenc $t REHEARSE:$t:$i $approval',
                          approved,
                          'محاكي محلي معزول فقط. راجع إعداد المتغيرات في دليل V6.189. لا تُعتبر المؤسسة التجريبية جاهزة للتشغيل.'),
                      _command(
                          '11 — تحقق مستقل من الاستعادة',
                          '$npm batch-check $i academic-backup.shcaenc $t REHEARSE:$t:$i $approval',
                          approved,
                          'قراءة التقدم ومطابقة السجلات. لا يكتب إلى قاعدة البيانات.'),
                      _command(
                          '12 — تقرير جرد النسخ',
                          '$npm inventory-report $i $s backups 3 30 inventory-report.json',
                          _validSource,
                          'يفحص سلامة الأرشيفات ويعرض مرشحات للمراجعة فقط. لا يحذف ملفات ولا يثبت تاريخ اسم الملف.'),
                      _command(
                          'دليل ملخص الدورات المحلية',
                          '$npm cycle-summary $i $s reports',
                          _validSource,
                          'قراءة تقارير محلية فقط، لا تتطلب بيانات اعتماد Firebase. لا تثبت وجود النسخ حاليًا.'),
                      _command(
                          'معاينة سد فجوات النسخ التاريخية',
                          '$npm cycle-repair-preview recovery-cycle.json',
                          _validSource,
                          'يحدد حتى 20 ملفًا متحققًا مفقودًا في التخزين الثاني. استخدم ملف الإعداد المعتمد وكلمة مرور الأرشيف.'),
                      _field(_repairApproval, 'بصمة معاينة سد الفجوات'),
                      _command(
                          'اعتماد النسخ التاريخي',
                          '$npm cycle-repair-copy recovery-cycle.json $repairApproval',
                          repairApproved,
                          'استعمل بصمة معاينة سد الفجوات، لا بصمة الاستعادة. لا حذف ولا كتابة فوق ملف موجود.'),
                      _command(
                          'معاينة إعداد دورة النسخ',
                          '$npm cycle-preview recovery-cycle.json',
                          _validSource,
                          'تحقق من نطاق المؤسسة والمشروع ومسارات التخزين الثلاثة والسياسة قبل الاعتماد.'),
                      _field(_cycleApproval, 'بصمة اعتماد إعداد الدورة'),
                      _command(
                          'تنفيذ دورة واحدة',
                          '$npm cycle-run recovery-cycle.json $cycleApproval --include-sensitive-academic-content',
                          cycleApproved,
                          'شغل الأمر في جهاز مسؤول البنية التحتية بعد ضبط بيانات الاعتماد وكلمة المرور. راجع دليل V6.192 للجدولة.'),
                      _command(
                          '13 — مقارنة سياستي الاحتفاظ',
                          '$npm inventory-policy-compare $i $s backups 3 30 5 90',
                          _validSource,
                          'مثال يقارن 3 بصمات و30 يومًا مع 5 بصمات و90 يومًا. يفحص الملفات مرة واحدة ولا يحذفها. غيّر الأرقام وفق السياسة المعتمدة.'),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationRecoveryReplicaScreen())),
                          icon: const Icon(Icons.copy_all_outlined),
                          label: const Text('فحص تقرير النسخة الثانية')),
                      const Card(
                          child: ListTile(
                              leading: Icon(Icons.copy_all_outlined),
                              title: Text('نسخة ثانية متحققة من الأرشيفات'),
                              subtitle: Text(
                                  'استخدم replica-preview ثم replica-copy من أداة recovery. اختر أسماء الأرشيفات المؤرخة (حتى 20)، ومجلدًا مستقلًا موجودًا مسبقًا. الموافقة مرتبطة ببصمة الملفات ومساري المجلدين؛ لا حذف أو استبدال. راجع دليل V6.191.'))),
                      OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const FoundationRecoveryInventoryScreen())),
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: const Text('فتح جرد النسخ وسياسة الاحتفاظ')),
                      const Card(
                          child: ListTile(
                              leading: Icon(Icons.science_outlined),
                              title: Text('تجربة محاكي Firestore المحلي'),
                              subtitle: Text(
                                  'راجع دليل V6.189 لتشغيل rehearse باستخدام مشروع demo-shca-rehearsal، ومعرف محلي وبصمة الموافقة. لا تنفذ التجربة على الإنتاج.'))),
                      const Card(
                          child: ListTile(
                              leading: Icon(Icons.warning_amber_outlined),
                              title: Text('لا ترحيل إلى الإنتاج'),
                              subtitle: Text(
                                  'هذه منطقة تعافٍ وليست استعادة تشغيلية لبيانات Firestore الأصلية. يتطلب اعتماد الإنتاج مراجعة مخطط البيانات والتكامل والصلاحيات.'))),
                    ])))));
  }
}
