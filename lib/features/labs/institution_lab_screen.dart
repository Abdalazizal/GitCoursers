import '../../app/widgets/academy_app_bar.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';

class InstitutionLabScreen extends StatefulWidget {
  const InstitutionLabScreen({super.key, this.caller});

  /// Test seam: replaces the Firebase callable client (and implies a ready
  /// cloud). Production code never passes it.
  final Future<Map<String, dynamic>> Function(String name,
      [Map<String, dynamic> data])? caller;
  @override
  State<InstitutionLabScreen> createState() => _InstitutionLabScreenState();
}

class _InstitutionLabScreenState extends State<InstitutionLabScreen> {
  // Lazy: FirebaseFunctions throws when the cloud is not configured; created
  // eagerly, opening this screen in local mode showed a grey error box.
  late final api = FirebaseFunctions.instanceFor(region: 'us-central1');
  bool get cloudReady => widget.caller != null || Firebase.apps.isNotEmpty;
  List<Map<String, dynamic>> items = [];
  bool busy = false;
  String message = '';
  Future<Map<String, dynamic>> call(String name,
      [Map<String, dynamic> data = const {}]) async {
    if (widget.caller case final caller?) return caller(name, data);
    final result = await api.sessionCallable(name).call(data);
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await task();
    } catch (_) {
      if (mounted) {
        setState(() => message =
            'تعذر تنفيذ العملية. تحقق من الاتصال والصلاحيات وحالة الجلسة.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    final result = await call('labList');
    if (mounted) {
      setState(() => items = (result['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList());
    }
  }

  @override
  void initState() {
    super.initState();
    if (!cloudReady) {
      message =
          'المختبرات المؤسسية تتطلب خدمة الحسابات، وهي غير مهيأة أو أن التطبيق في الوضع المحلي. مختبراتك المحلية لم تتأثر.';
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) run(load);
    });
  }

  Future<String?> input(String title, {String initial = ''}) async {
    String value = initial;
    return showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(title),
                content: TextFormField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.long)
                    ],
                    initialValue: initial,
                    maxLines: 6,
                    onChanged: (v) => value = v),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, value),
                      child: const Text('تأكيد'))
                ]));
  }

  /// Asks for every design field, prefilled from [row]. Returns the payload
  /// shared by labCreate, labUpdate and labEditTemplate, or null if cancelled.
  Future<Map<String, dynamic>?> promptDesign(Map<String, dynamic>? row) async {
    final title =
        await input('عنوان المختبر', initial: row?['title'] as String? ?? '');
    if (title == null || !mounted) return null;
    final description = await input('وصف المختبر',
        initial: row?['description'] as String? ?? '');
    if (description == null || !mounted) return null;
    final steps = await input('خطوات التجربة: كل خطوة في سطر',
        initial: (row?['steps'] as List?)?.join('\n') ?? '');
    if (steps == null || !mounted) return null;
    final criteria = await input(
        'معايير التقييم: الاسم|الدرجة، كل معيار في سطر (المجموع 100)',
        initial: (row?['criteria'] as List?)
                ?.map((e) => '${e['title']}|${e['points']}')
                .join('\n') ??
            '');
    if (criteria == null || !mounted) return null;
    final time =
        await input('المدة بالثواني', initial: '${row?['timeSeconds'] ?? 600}');
    if (time == null || !mounted) return null;
    final attempts =
        await input('عدد المحاولات', initial: '${row?['attemptLimit'] ?? 3}');
    if (attempts == null || !mounted) return null;
    return {
      'title': title,
      'description': description,
      'steps': steps.split('\n').where((s) => s.trim().isNotEmpty).toList(),
      'criteria':
          criteria.split('\n').where((s) => s.trim().isNotEmpty).map((s) {
        final p = s.split('|');
        return {'title': p.first, 'points': int.parse(p.last)};
      }).toList(),
      'timeSeconds': int.parse(time),
      'attemptLimit': int.parse(attempts)
    };
  }

  Future<void> design([Map<String, dynamic>? row]) async {
    final Map<String, dynamic> data;
    try {
      final prompted = await promptDesign(row);
      if (prompted == null || !mounted) return;
      data = prompted;
    } on FormatException {
      setState(() => message = 'المدة والمحاولات ودرجات المعايير أرقام صحيحة');
      return;
    }
    await run(() async {
      if (row != null) {
        data.addAll({'id': row['id'], 'expectedRevision': row['revision']});
      }
      await call(row == null ? 'labCreate' : 'labUpdate', data);
      await load();
    });
  }

  /// Edits a private template's content (new revision; the server archives
  /// the previous one under `versions`).
  Future<void> editTemplate(String id) async {
    final template = await call('labGetTemplate', {'id': id});
    if (!mounted) return;
    final Map<String, dynamic> data;
    try {
      final prompted = await promptDesign(template);
      if (prompted == null || !mounted) return;
      data = prompted;
    } on FormatException {
      setState(() => message = 'المدة والمحاولات ودرجات المعايير أرقام صحيحة');
      return;
    }
    final criteriaCount = (data['criteria'] as List).length;
    final key = await input(
        'نموذج الإجابة: سطر لكل معيار بالترتيب ($criteriaCount)، أو اتركه فارغًا',
        initial: (template['answerKey'] as List?)?.join('\n') ?? '');
    if (key == null || !mounted) return;
    final lines = key.split('\n').where((s) => s.trim().isNotEmpty).toList();
    if (lines.isNotEmpty && lines.length != criteriaCount) {
      setState(() => message =
          'نموذج الإجابة يحتاج $criteriaCount سطرًا، سطرًا لكل معيار، أو يُترك فارغًا');
      return;
    }
    await call('labEditTemplate', {
      ...data,
      'id': id,
      'expectedRevision': template['revision'],
      'answerKey': lines.isEmpty ? null : lines,
    });
    if (mounted) {
      setState(() => message =
          'حُفظ القالب (النسخة ${(template['revision'] as int? ?? 1) + 1})، والنسخة السابقة مؤرشفة');
    }
  }

  Future<void> submissions(Map<String, dynamic> row) async {
    await run(() async {
      final result = await call('labSubmissions', {'id': row['id']});
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('سجل التسليمات'),
                  content: SizedBox(
                      width: 500,
                      child: ListView(shrinkWrap: true, children: [
                        for (final s in result['items'] as List)
                          ListTile(
                              title: Text(
                                  'محاولة ${s['attempt']} • ${s['state']}'),
                              subtitle: Text(
                                  '${s['text']}\nالدرجة: ${s['score'] ?? "غير مقيم"}\n${s['feedback'] ?? ""}'),
                              onTap: row['isOwner'] == true &&
                                      s['state'] == 'pending_review'
                                  ? () async {
                                      Navigator.pop(ctx);
                                      final scores = await input(
                                          'الدرجات بالترتيب: ${(s['criteria'] as List).map((c) => "${c['title']} (${c['points']})").join("، ")}');
                                      if (scores == null || !mounted) return;
                                      final feedback =
                                          await input('ملاحظات المعلم');
                                      if (feedback == null || !mounted) return;
                                      try {
                                        await call('labReview', {
                                          'labId': row['id'],
                                          'id': s['id'],
                                          'scores': scores
                                              .split(RegExp(r'[,،\s]+'))
                                              .map(int.parse)
                                              .toList(),
                                          'feedback': feedback
                                        });
                                        if (mounted) {
                                          setState(
                                              () => message = 'تم حفظ التقييم');
                                        }
                                      } catch (_) {
                                        if (mounted) {
                                          setState(() =>
                                              message = 'تعذر حفظ التقييم');
                                        }
                                      }
                                    }
                                  : null)
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    });
  }

  Future<void> analytics(Map<String, dynamic> row) async {
    await run(() async {
      final a = await call('labAnalytics', {'id': row['id']});
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تحليلات المختبر'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('الطلاب: ${a['students']}'),
                    Text('المحاولات المسلمة: ${a['attempts']}'),
                    Text('المقيمة: ${a['reviewed']}'),
                    Text('بانتظار التقييم: ${a['pending']}'),
                    Text('متوسط الدرجة: ${a['averageScore'] ?? "—"}'),
                    Text('متوسط الزمن بالثواني: ${a['averageSeconds'] ?? "—"}')
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    });
  }

  Future<void> rosterReport(Map<String, dynamic> row) async {
    await run(() async {
      final r = await call('labRosterReport', {'id': row['id']});
      if (!mounted) return;
      final students = r['students'] as List;
      final csv = [
        'UID,attempts,reviewed,bestScore',
        for (final s in students)
          '${s['student']},${s['attempts']},${s['reviewed']},${s['bestScore'] ?? ""}'
      ].join('\n');
      await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('إنجاز الطلاب المخصصين'),
                  content: SizedBox(
                      width: 560,
                      child: ListView(shrinkWrap: true, children: [
                        Text(
                            'المخصصون: ${r['assigned']} • المسلمون: ${r['submitted']}'),
                        Text('نسبة التسليم: ${r['completion'] ?? "—"}%'),
                        for (final s in students)
                          ListTile(
                              title: Text('${s['student']}'),
                              subtitle: Text(
                                  'التسليمات: ${s['attempts']} • أفضل درجة: ${s['bestScore'] ?? "—"}'))
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: csv));
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('نسخ CSV')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]));
    });
  }

  Future<void> clone(Map<String, dynamic> row) async {
    final title =
        await input('عنوان النسخة الجديدة', initial: '${row['title']} - نسخة');
    if (title == null || !mounted) return;
    await run(() async {
      await call('labClone', {'id': row['id'], 'title': title});
      await load();
    });
  }

  Future<void> assign(Map<String, dynamic> row) async {
    final value = await input("معرفات حسابات الطلاب UID، كل معرف في سطر",
        initial: (row["audience"] as List?)?.join("\n") ?? "");
    if (value == null || !mounted) return;
    await run(() async {
      await call("labAssign", {
        "id": row["id"],
        "students": value
            .split("\n")
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList()
      });
      await load();
    });
  }

  Future<void> grading(Map<String, dynamic> row) async {
    final value = await input(
        'إجابات المطابقة النصية: إجابة لكل معيار في سطر. اترك الحقل فارغاً للتقييم اليدوي.',
        initial: (row['answerKey'] as List?)?.join('\n') ?? '');
    if (value == null || !mounted) return;
    await run(() async {
      await call('labConfigureGrading', {
        'id': row['id'],
        'expectedRevision': row['revision'],
        'answers': value.trim().isEmpty ? null : value.split('\n')
      });
      await load();
    });
  }

  Future<void> saveTemplate(Map<String, dynamic> row) async {
    final title = await input('اسم القالب الخاص', initial: '${row['title']}');
    if (title == null || !mounted) return;
    await run(() async {
      await call('labSaveTemplate', {'id': row['id'], 'title': title});
      if (mounted) setState(() => message = 'تم حفظ القالب الخاص');
    });
  }

  Future<void> templates() async {
    await run(() async {
      String? cursor;
      while (mounted) {
        final page = await call('labListTemplates', {'cursor': cursor});
        if (!mounted) return;
        final choice = await showDialog<Map<String, dynamic>>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('مكتبة القوالب الخاصة'),
                    content: SizedBox(
                        width: 500,
                        child: ListView(shrinkWrap: true, children: [
                          for (final t in page['items'] as List)
                            ListTile(
                                title: Text('${t['title']}'),
                                subtitle: Text('${t['description']}'),
                                onTap: () => Navigator.pop(
                                    ctx, {'id': t['id'], 'title': t['title']}),
                                trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                          tooltip: 'تعديل المحتوى',
                                          icon: const Icon(
                                              Icons.edit_note_outlined),
                                          onPressed: () => Navigator.pop(
                                              ctx, {'edit': t['id']})),
                                      IconButton(
                                          tooltip: 'إعادة تسمية',
                                          icon: const Icon(Icons.edit_outlined),
                                          onPressed: () => Navigator.pop(ctx, {
                                                'rename': t['id'],
                                                'title': t['title']
                                              })),
                                      IconButton(
                                          tooltip: 'حذف',
                                          icon:
                                              const Icon(Icons.delete_outline),
                                          onPressed: () => Navigator.pop(
                                              ctx, {'delete': t['id']}))
                                    ]))
                        ])),
                    actions: [
                      if (page['next'] != null)
                        TextButton(
                            onPressed: () =>
                                Navigator.pop(ctx, {'next': page['next']}),
                            child: const Text('التالي')),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق'))
                    ]));
        if (choice == null || !mounted) return;
        if (choice['next'] != null) {
          cursor = choice['next'] as String;
          continue;
        }
        if (choice['edit'] != null) {
          await editTemplate('${choice['edit']}');
          continue;
        }
        if (choice['rename'] != null) {
          final title =
              await input('تعديل اسم القالب', initial: '${choice['title']}');
          if (title != null && mounted) {
            await call('labRenameTemplate', {
              'id': choice['rename'],
              'expectedTitle': choice['title'],
              'title': title
            });
          }
          continue;
        }
        if (choice['delete'] != null) {
          final yes = await showDialog<bool>(
              context: context,
              builder: (ctx) =>
                  AlertDialog(title: const Text('حذف القالب؟'), actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حذف'))
                  ]));
          if (yes == true) {
            await call('labDeleteTemplate', {'id': choice['delete']});
          }
          cursor = null;
          continue;
        }
        final title =
            await input('عنوان المختبر الجديد', initial: '${choice['title']}');
        if (title != null && mounted) {
          await call('labUseTemplate', {'id': choice['id'], 'title': title});
          await load();
        }
        return;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          // Colours come from the app theme (appearance engine), not
          // hard-coded values that ignored the user's design settings.
          appBar: AcademyAppBar(
              title: const Text('مركز المختبرات المؤسسية'),
              actions: [
                IconButton(
                    tooltip: 'تحديث',
                    onPressed: busy || !cloudReady ? null : () => run(load),
                    icon: const Icon(Icons.refresh))
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (busy) const LinearProgressIndicator(),
            if (message.isNotEmpty)
              Text(message,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface)),
            FilledButton.icon(
                onPressed: busy || !cloudReady ? null : () => design(),
                icon: const Icon(Icons.add),
                label: const Text('تصميم مختبر (للمعلم المخول)')),
            OutlinedButton.icon(
                onPressed: busy || !cloudReady ? null : templates,
                icon: const Icon(Icons.folder_copy_outlined),
                label: const Text('القوالب الخاصة (للمعلم)')),
            for (final row in items)
              Card(
                  color: Colors.white,
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${row['title']}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.bold)),
                            if (row['isOwner'] == true)
                              Text(row['answerKey'] == null
                                  ? 'التقييم: يدوي'
                                  : 'التقييم: مطابقة نصية آلية'),
                            Text('${row['description']}',
                                style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant)),
                            Text(
                                'المدة: ${row['timeSeconds']} ثانية • المحاولات: ${row['attemptLimit']}',
                                style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant)),
                            for (final step in row['steps'] as List)
                              Text('• $step',
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface)),
                            Wrap(spacing: 8, children: [
                              if (row['isOwner'] == true) ...[
                                TextButton(
                                    onPressed:
                                        busy ? null : () => saveTemplate(row),
                                    child: const Text('حفظ كقالب')),
                                TextButton(
                                    onPressed: busy ? null : () => assign(row),
                                    child: const Text('تخصيص الطلاب')),
                                TextButton(
                                    onPressed:
                                        busy ? null : () => rosterReport(row),
                                    child:
                                        const Text('إنجاز الطلاب وتصدير CSV')),
                                TextButton(
                                    onPressed:
                                        busy ? null : () => analytics(row),
                                    child: const Text('التحليلات')),
                                TextButton(
                                    onPressed: busy ? null : () => clone(row),
                                    child: const Text('نسخ كمسودة'))
                              ],
                              if (row['isOwner'] == true &&
                                  row['published'] != true) ...[
                                TextButton(
                                    onPressed: busy ? null : () => grading(row),
                                    child: const Text('ضبط التقييم الآلي')),
                                TextButton(
                                    onPressed: busy ? null : () => design(row),
                                    child: const Text('تعديل')),
                                TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => run(() async {
                                              await call('labPublish',
                                                  {'id': row['id']});
                                              await load();
                                            }),
                                    child: const Text('نشر'))
                              ],
                              if (row['isOwner'] != true &&
                                  row['published'] == true) ...[
                                TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => run(() async {
                                              final s = await call('labStart',
                                                  {'id': row['id']});
                                              if (mounted) {
                                                setState(() => message =
                                                    'تنتهي الجلسة: ${DateTime.fromMillisecondsSinceEpoch(s['deadline'] as int)}');
                                              }
                                            }),
                                    child: const Text('بدء / استئناف')),
                                TextButton(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            final text = await input(
                                                'الحل: إجابة لكل معيار في سطر عند استخدام المطابقة النصية');
                                            if (text != null && mounted) {
                                              await run(() async {
                                                await call('labSubmit', {
                                                  'labId': row['id'],
                                                  'text': text
                                                });
                                                if (mounted) {
                                                  setState(() =>
                                                      message = 'تم التسليم');
                                                }
                                              });
                                            }
                                          },
                                    child: const Text('تسليم الحل')),
                                TextButton(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            final yes = await showDialog<bool>(
                                                context: context,
                                                builder: (ctx) => AlertDialog(
                                                        title: const Text(
                                                            'التخلي يستهلك محاولة'),
                                                        actions: [
                                                          TextButton(
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                      ctx,
                                                                      false),
                                                              child: const Text(
                                                                  'إلغاء')),
                                                          TextButton(
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                      ctx,
                                                                      true),
                                                              child: const Text(
                                                                  'تأكيد'))
                                                        ]));
                                            if (yes == true && mounted) {
                                              await run(() async {
                                                await call('labAbandon',
                                                    {'id': row['id']});
                                                if (mounted) {
                                                  setState(() => message =
                                                      'تم إنهاء المحاولة');
                                                }
                                              });
                                            }
                                          },
                                    child: const Text('إنهاء المحاولة'))
                              ],
                              TextButton(
                                  onPressed:
                                      busy ? null : () => submissions(row),
                                  child: const Text('التسليمات والتقييم'))
                            ])
                          ])))
          ])));
}
