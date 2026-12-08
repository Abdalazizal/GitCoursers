import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_wallet_batch_dialog.dart';
import 'foundation_institution_admin_session.dart';

class FoundationWalletAuditJobScreen extends StatelessWidget {
  const FoundationWalletAuditJobScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'التدقيق الممتد للمحافظ',
      builder: (_) => _FoundationWalletAuditJobScreenBody());
}

class _FoundationWalletAuditJobScreenBody extends StatefulWidget {
  const _FoundationWalletAuditJobScreenBody();

  @override
  State<_FoundationWalletAuditJobScreenBody> createState() => _AuditState();
}

class _AuditState extends FoundationInstitutionAdminState<
    _FoundationWalletAuditJobScreenBody> {
  final student = TextEditingController();
  final wallets = <Map<String, dynamic>>[];
  String? cursor, jobCursor;
  final jobs = <Map<String, dynamic>>[];
  String jobFilter = 'all';
  Map<String, dynamic>? worker, automationPolicy, selfAuditPolicy;
  Map<String, dynamic>? batchResult;
  Map<String, dynamic>? job;
  @override
  void clearData() {
    wallets.clear();
    jobs.clear();
    cursor = null;
    jobCursor = null;
    worker = null;
    automationPolicy = null;
    selfAuditPolicy = null;
    batchResult = null;
    job = null;
    student.clear();
  }

  @override
  void dispose() {
    student.dispose();
    super.dispose();
  }

  Future<void> directory({bool more = false}) => run(() async {
        final r = await call('foundationWalletDirectory', {
          'institutionId': institution.text.trim(),
          'cursor': more ? cursor : null
        });
        setState(() {
          if (!more) wallets.clear();
          wallets.addAll((r['items'] as List)
              .map((x) => Map<String, dynamic>.from(x as Map)));
          cursor = r['nextCursor'] as String?;
        });
      });
  Future<void> loadJobs({bool more = false}) => run(() async {
        final r = await call('foundationWalletAuditJobs', {
          'institutionId': institution.text.trim(),
          'cursor': more ? jobCursor : null,
          'status': jobFilter
        });
        setState(() {
          if (!more) jobs.clear();
          jobs.addAll((r['items'] as List)
              .map((x) => Map<String, dynamic>.from(x as Map)));
          jobCursor = r['nextCursor'] as String?;
        });
      });
  Future<void> loadWorker() => run(() async {
        final r = await call('foundationWalletAuditWorkerStatus', {});
        setState(() => worker = r);
      });
  Future<void> loadPolicy() => run(() async {
        final r = await call('foundationWalletAutomationPolicy',
            {'institutionId': institution.text.trim(), 'action': 'get'});
        setState(() =>
            automationPolicy = Map<String, dynamic>.from(r['policy'] as Map));
      });
  Future<void> changePolicy(bool paused) async {
    final p = automationPolicy, inst = institution.text.trim();
    if (p == null || busy || !same) return;
    final reason = await reasonDialog(
        paused ? 'إيقاف العامل للمؤسسة' : 'استئناف العامل للمؤسسة',
        'يحفظ الإجراء تقدم المهام ولا يمنع التدقيق اليدوي. مدة صلاحية المهام لا تتوقف.');
    if (reason == null ||
        !mounted ||
        !same ||
        automationPolicy != p ||
        institution.text.trim() != inst) {
      return;
    }
    await run(() async {
      final r = await call('foundationWalletAutomationPolicy', {
        'institutionId': inst,
        'action': 'save',
        'expectedRevision': p['revision'],
        'paused': paused,
        'reason': reason
      });
      setState(() =>
          automationPolicy = Map<String, dynamic>.from(r['policy'] as Map));
    });
  }

  Future<void> loadSelfAuditPolicy() => run(() async {
        final r = await call('foundationWalletSelfAuditPolicy',
            {'institutionId': institution.text.trim(), 'action': 'get'});
        setState(() =>
            selfAuditPolicy = Map<String, dynamic>.from(r['policy'] as Map));
      });
  Future<void> editSelfAuditPolicy() async {
    final p = selfAuditPolicy, inst = institution.text.trim();
    if (p == null || busy || !same) return;
    bool enabled = p['enabled'] == true;
    String maximum = p['maxEvents'].toString(), reason = '';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => AlertDialog(
                    title: const Text('سياسة التدقيق الذاتي'),
                    content: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      SwitchListTile(
                          title: const Text('السماح للطلاب بالتدقيق الذاتي'),
                          value: enabled,
                          onChanged: (v) => update(() => enabled = v)),
                      TextFormField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          initialValue: maximum,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'سقف الإيصالات (2001–20000)'),
                          onChanged: (v) => maximum = v),
                      const Text(
                          'جولة جديدة واحدة لكل طالب يوميًا؛ لا تسوية ذاتية. تغيير السياسة يوقف متابعة المهام الذاتية السابقة.'),
                      TextField(
                          maxLength: 500,
                          decoration:
                              const InputDecoration(labelText: 'سبب التعديل'),
                          onChanged: (v) => reason = v),
                    ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('حفظ'))
                    ])));
    final n = int.tryParse(maximum.trim());
    if (!mounted ||
        !same ||
        ok != true ||
        inst != institution.text.trim() ||
        p != selfAuditPolicy) {
      return;
    }
    if (n == null || n < 2001 || n > 20000 || reason.trim().length < 12) {
      setState(
          () => message = 'تحقق من السقف وسبب التعديل (12 حرفًا على الأقل).');
      return;
    }
    await run(() async {
      final r = await call('foundationWalletSelfAuditPolicy', {
        'institutionId': inst,
        'action': 'save',
        'expectedRevision': p['revision'],
        'enabled': enabled,
        'maxEvents': n,
        'reason': reason.trim()
      });
      setState(() =>
          selfAuditPolicy = Map<String, dynamic>.from(r['policy'] as Map));
    });
  }

  Future<void> startBatch() async {
    if (busy || !same) return;
    final inst = institution.text.trim();
    final selected = await selectWalletAuditBatch(context, wallets);
    if (!mounted ||
        !same ||
        selected == null ||
        selected.isEmpty ||
        inst != institution.text.trim()) {
      return;
    }
    await run(() async {
      final result = await call('foundationWalletAuditBatchStart',
          {'institutionId': inst, 'studentUids': selected});
      setState(() => batchResult = result);
    });
  }

  Future<void> act(String action, {bool? enabled}) async {
    if (busy || !same) return;
    final target = student.text.trim(),
        inst = institution.text.trim(),
        digest = job?['digest'];
    if (target.isEmpty) {
      setState(() => message = 'أدخل معرف الطالب أو اختر محفظة.');
      return;
    }
    String? reason;
    if (action == 'repair') {
      reason = await reasonDialog('تأكيد تسوية العدادات',
          'سيُصحح الرصيد وفق الإيصالات التي فحصتها المهمة، دون تعديل أي إيصال. تُرفض المعاينة إذا تغير الرصيد أو انتهت صلاحيتها.');
      if (reason == null) return;
    }
    if (!mounted ||
        !same ||
        target != student.text.trim() ||
        inst != institution.text.trim() ||
        digest != job?['digest']) {
      return;
    }
    await run(() async {
      final r = await call('foundationWalletAuditJob', {
        'institutionId': inst,
        'studentUid': target,
        'action': action,
        if (!['get', 'start', 'start_auto'].contains(action))
          'expectedDigest': digest,
        if (action == 'repair') 'reason': reason,
        if (action == 'automation') 'enabled': enabled
      });
      setState(() => job =
          r['job'] == null ? null : Map<String, dynamic>.from(r['job'] as Map));
    });
  }

  String status(Object? s) =>
      const {
        'running': 'قيد الفحص',
        'complete': 'اكتمل الفحص',
        'stale': 'انتهت الصلاحية أو تغير الرصيد',
        'invalid': 'سجل غير سليم',
        'cancelled': 'ملغاة',
        'repaired': 'تمت التسوية'
      }[s] ??
      'غير معروفة';
  @override
  Widget build(BuildContext context) {
    final j = job, b = j?['baseline'] as Map?, c = j?['computed'] as Map?;
    final n = (b?['revision'] as num?) ?? 0,
        done = (c?['revision'] as num?) ?? 0;
    return Theme(
        data: FoundationDesign.theme(context),
        child: Scaffold(
            appBar: AcademyAppBar(title: const Text('التدقيق الممتد للمحافظ')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              if (!same)
                const Text('تغير الحساب؛ أعد فتح الشاشة.')
              else ...[
                institutionField(),
                const Text(
                    'دليل المحافظ يعرض عدادات غير مدققة. مهمة الفحص تتقدم في دفعات من 200 إيصال، حتى 100 ألف إيصال، ويمكن تشغيلها تلقائيًا أو متابعة دفعاتها يدويًا خلال 24 ساعة. لا تُجرى التسوية تلقائيًا. نتيجة التدقيق المطابقة قد تُستخدم لمنح الشارات والترحيل ونشر الرصيد للمحافظ الكبيرة حتى انتهاء المهلة أو تغير الرصيد.'),
                OutlinedButton(
                    onPressed: busy ? null : () => loadPolicy(),
                    child: const Text('تحميل تحكم المؤسسة بالعامل')),
                if (automationPolicy != null)
                  SwitchListTile(
                      title: const Text('إيقاف التدقيق الآلي للمؤسسة'),
                      subtitle: Text(
                          'المراجعة: ${automationPolicy!['revision']} • ${automationPolicy!['reason'] ?? 'الوضع الافتراضي'}'),
                      value: automationPolicy!['paused'] == true,
                      onChanged: busy ? null : changePolicy),
                OutlinedButton(
                    onPressed: busy ? null : loadSelfAuditPolicy,
                    child: const Text('تحميل سياسة التدقيق الذاتي للطلاب')),
                if (selfAuditPolicy != null)
                  Card(
                      child: ListTile(
                          title: Text(selfAuditPolicy!['enabled'] == true
                              ? 'التدقيق الذاتي مفعّل'
                              : 'التدقيق الذاتي متوقف'),
                          subtitle: Text(
                              'السقف: ${selfAuditPolicy!["maxEvents"]} إيصال • مراجعة ${selfAuditPolicy!["revision"]}'),
                          trailing: IconButton(
                              onPressed: busy ? null : editSelfAuditPolicy,
                              icon: const Icon(Icons.edit),
                              tooltip: 'تعديل السياسة'))),
                OutlinedButton(
                    onPressed: busy ? null : () => loadWorker(),
                    child: const Text('حالة عامل التدقيق المجدول (المنصة)')),
                if (worker != null)
                  Card(
                      child: ListTile(
                          title: Text(worker!['lastRunAtMs'] == null
                              ? 'لم يسجل العامل تشغيلًا بعد'
                              : 'آخر تشغيل: ${DateTime.fromMillisecondsSinceEpoch(worker!['lastRunAtMs'] as int).toLocal()}'),
                          subtitle: Text(
                              'فُحصت ${worker!['scanned'] ?? 0} • تقدمت ${worker!['advanced'] ?? 0} • اكتملت ${worker!['complete'] ?? 0} • توقفت ${worker!['paused'] ?? 0} • مؤسسات متوقفة ${worker!['institutionPaused'] ?? 0} • فشلت ${worker!['failed'] ?? 0}'))),
                AcademyDropdown<String>(
                    value: jobFilter,
                    isExpanded: true,
                    items: [
                      for (final f in [
                        'all',
                        'running',
                        'complete',
                        'cancelled',
                        'stale',
                        'repaired',
                        'invalid'
                      ])
                        DropdownMenuItem(
                            value: f,
                            child: Text(
                                f == 'all' ? 'كل المهام الحالية' : status(f)))
                    ],
                    onChanged: busy
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() {
                                jobFilter = v;
                                jobs.clear();
                                jobCursor = null;
                              });
                            }
                          }),
                OutlinedButton(
                    onPressed: busy ? null : () => loadJobs(),
                    child: const Text('عرض مهام المؤسسة')),
                for (final task in jobs)
                  Card(
                      child: ListTile(
                          title: Text(
                              task['studentUid']?.toString() ?? 'سجل تالف'),
                          subtitle: Text(
                              '${status(task['status'])} • ${task['automatic'] == true ? 'آلي' : 'يدوي'}'),
                          onTap: busy || task['studentUid'] == null
                              ? null
                              : () async {
                                  setState(() {
                                    student.text = task['studentUid'] as String;
                                    job = null;
                                  });
                                  await act('get');
                                })),
                if (jobCursor != null)
                  OutlinedButton(
                      onPressed: busy ? null : () => loadJobs(more: true),
                      child: const Text('المزيد من المهام')),
                const Divider(),
                OutlinedButton(
                    onPressed: busy ? null : () => directory(),
                    child: const Text('عرض محافظ المؤسسة')),
                OutlinedButton(
                    onPressed:
                        busy || wallets.isEmpty ? null : () => startBatch(),
                    child: const Text('جدولة مجموعة من المحافظ المحملة')),
                if (batchResult != null)
                  Card(
                      child: Column(children: [
                    ListTile(
                        title: Text('مجدولة: ${batchResult!['queued']}'),
                        subtitle: Text(
                            'غير مؤهلة: ${batchResult!['ineligible']} • تعذر: ${batchResult!['failed']}')),
                    for (final r in batchResult!['items'] as List)
                      ListTile(
                          title: Text(r['studentUid'].toString()),
                          subtitle: Text(const {
                                'queued': 'مجدولة',
                                'ineligible': 'غير مؤهلة',
                                'failed': 'تعذر البدء'
                              }[r['status']] ??
                              'غير معروفة'))
                  ])),
                for (final w in wallets)
                  Card(
                      child: ListTile(
                          title: Text(
                              w['studentUid']?.toString() ?? 'هوية غير مطابقة'),
                          subtitle: Text(
                              '${w['status']} • ${w['revision'] ?? '—'} إيصال • ${w['points'] ?? '—'} نقطة'),
                          onTap: busy || w['studentUid'] == null
                              ? null
                              : () => setState(() {
                                    student.text = w['studentUid'] as String;
                                    job = null;
                                    message = null;
                                  }))),
                if (cursor != null)
                  OutlinedButton(
                      onPressed: busy ? null : () => directory(more: true),
                      child: const Text('المزيد من المحافظ')),
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: student,
                    enabled: !busy,
                    decoration:
                        const InputDecoration(labelText: 'معرف الطالب UID'),
                    onChanged: (_) => setState(() => job = null)),
                FilledButton(
                    onPressed: busy ? null : () => act('get'),
                    child: const Text('استرجاع المهمة المحفوظة')),
                OutlinedButton(
                    onPressed: busy ? null : () => act('start'),
                    child: const Text('بدء أو استئناف التدقيق')),
                OutlinedButton(
                    onPressed: busy ? null : () => act('start_auto'),
                    child: const Text('بدء مهمة بالتشغيل الآلي')),
                if (busy) const LinearProgressIndicator(),
                if (message != null) Text(message!),
                if (j != null) ...[
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(status(j['status']),
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                Text('$done / $n إيصال'),
                                LinearProgressIndicator(
                                    value: n == 0
                                        ? (j['status'] == 'complete' ? 1 : 0)
                                        : (done / n)
                                            .clamp(0.0, 1.0)
                                            .toDouble()),
                                for (final k in const {
                                  'points': 'النقاط',
                                  'assignmentCount': 'الواجبات',
                                  'quizCount': 'الاختبارات'
                                }.entries)
                                  ListTile(
                                      title: Text(k.value),
                                      subtitle: Text(
                                          'المحفوظ: ${b?[k.key]} • المحسوب: ${c?[k.key]}')),
                                if (j['failure'] != null)
                                  Text('سبب توقف الفحص: ${j['failure']}')
                              ]))),
                  if (j['status'] == 'running')
                    SwitchListTile(
                        title: const Text('التدقيق التلقائي'),
                        subtitle: Text(j['automationIssue'] == null
                            ? 'إعادة التحقق من أهلية المدير والطالب قبل كل دفعة'
                            : 'أوقف العامل المهمة: ${j['automationIssue']}'),
                        value: j['automatic'] == true,
                        onChanged:
                            busy ? null : (v) => act('automation', enabled: v)),
                  if (j['status'] == 'running')
                    FilledButton(
                        onPressed: busy ? null : () => act('step'),
                        child: const Text('فحص الدفعة التالية')),
                  if (j['status'] == 'complete' && j['matches'] == false)
                    FilledButton(
                        onPressed: busy ? null : () => act('repair'),
                        child: const Text('تسوية العدادات بعد المعاينة')),
                  if (['running', 'complete'].contains(j['status']))
                    OutlinedButton(
                        onPressed: busy ? null : () => act('cancel'),
                        child: const Text('إلغاء المهمة'))
                ],
              ]
            ])));
  }
}
