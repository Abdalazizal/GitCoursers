import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/academy/academy_official_results_cloud.dart';

import '../../core/errors/academy_error_text.dart';

/// Source-signed import amendments, isolated from internally-authored results.
/// Ed25519 signature and independent approval are verified by Cloud Functions.
class AcademyImportedCorrectionsScreen extends StatelessWidget {
  const AcademyImportedCorrectionsScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تصحيحات أدلة التقييم المستوردة',
      builder: (_) => _AcademyImportedCorrectionsScreenBody());
}

class _AcademyImportedCorrectionsScreenBody extends StatefulWidget {
  const _AcademyImportedCorrectionsScreenBody();

  @override
  State<_AcademyImportedCorrectionsScreenBody> createState() =>
      _AcademyImportedCorrectionsScreenState();
}

class _AcademyImportedCorrectionsScreenState
    extends State<_AcademyImportedCorrectionsScreenBody> {
  final AcademyOfficialResultsCloud _api = AcademyOfficialResultsCloud();
  final TextEditingController _id = TextEditingController();
  final TextEditingController _revision = TextEditingController(text: '0');
  final TextEditingController _signedJson = TextEditingController();
  List<Map<String, dynamic>> _pending = [];
  String _role = '';
  String? _error;
  String? _recordStatus;
  List<Map<String, dynamic>> _sources = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _id.dispose();
    _revision.dispose();
    _signedJson.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final identity = await _api.identity();
      final rows = identity.role == 'admin'
          ? await _api.importedCorrectionQueue()
          : <Map<String, dynamic>>[];
      final info = identity.role == 'admin'
          ? await _api.importedCorrectionSourceStatus()
          : <String, dynamic>{};
      final configured = (info['sources'] as List?) ?? [];
      if (mounted) {
        setState(() {
          _role = identity.role;
          _pending = rows;
          _sources = configured
              .map((value) => Map<String, dynamic>.from(value as Map))
              .toList();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _execute(Future<void> Function() action) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم حفظ العملية وتدقيقها على الخادم')));
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('رفض الخادم العملية: ${describeError(e)}')));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() async {
    final docId = _id.text.trim();
    if (docId.isEmpty) return;
    Map<String, dynamic>? item;
    final ok = await _execute(() async {
      item = await _api.importedCorrectionGet(docId);
    });
    if (ok && mounted && item != null) {
      setState(() {
        _revision.text = '${item!['revision']}';
        _recordStatus = '${item!['status']} — الإصدار ${item!['revision']}';
      });
    }
  }

  Future<void> _propose() async {
    final id = _id.text.trim();
    final rev = int.tryParse(_revision.text.trim());
    if (id.isEmpty || rev == null || rev < 0) {
      setState(() => _error = 'أدخل معرّف الدليل وإصداره الصحيح');
      return;
    }
    Map<String, dynamic> envelope;
    try {
      final parsed = jsonDecode(_signedJson.text);
      if (parsed is! Map) throw const FormatException('صيغة التوقيع');
      envelope = Map<String, dynamic>.from(parsed);
      if (envelope['statement'] is! Map || envelope['signature'] is! String) {
        throw const FormatException('يلزم statement وsignature');
      }
    } catch (e) {
      setState(
          () => _error = 'بيان JSON الموقّع غير صالح: ${describeError(e)}');
      return;
    }
    final ok = await _execute(() async {
      await _api.proposeImportedCorrection(id, envelope, rev);
    });
    if (ok && mounted) {
      setState(() {
        _recordStatus = 'أُرسل التصحيح إلى مسؤول مستقل للمراجعة';
        _revision.text = '${rev + 1}';
      });
      await _reload();
    }
  }

  Future<void> _decide(Map<String, dynamic> item, String action) async {
    final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(action == 'approve'
                  ? 'اعتماد تغيير المصدر الرسمي؟'
                  : 'رفض تغيير المصدر الرسمي؟'),
              content: Text(
                  'السجل ${item['evidenceDocumentId']} — الطالب ${item['studentUid']}\n'
                  'الإجراء: ${item['action']}\n'
                  'المصدر: ${item['sourceSystem']} • المفتاح: ${item['signatureKeyId']}\n'
                  'السبب: ${item['reason']}\n\n'
                  'يتحقق الخادم من التوقيع والاعتماد المستقل قبل التطبيق.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(action == 'approve'
                        ? 'تأكيد الاعتماد'
                        : 'تأكيد الرفض')),
              ],
            ));
    if (approved != true) return;
    final success = await _execute(() async {
      await _api.importedCorrectionDecision(
          item['evidenceDocumentId'] as String,
          action,
          item['revision'] as int);
    });
    if (success) await _reload();
  }

  Future<void> _showHistory(String documentId) async {
    List<Map<String, dynamic>> events = [];
    final ok = await _execute(() async {
      events = await _api.importedCorrectionHistory(documentId);
    });
    if (!ok || !mounted) return;
    await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('سجل قرارات التصحيح الخادمي'),
              content: SizedBox(
                  width: 550,
                  height: 410,
                  child: ListView(children: [
                    for (final e in events)
                      ListTile(
                        title: Text(
                            '${e['revision']} • ${e['action']} • ${e['at']}'),
                        subtitle: Text('المسؤول: ${e['actorUid']}\n'
                            'بصمة السجل: ${e['digest']}\n'
                            'بصمة السابق: ${e['previousDigest']}'),
                      ),
                  ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق'))
              ],
            ));
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(
            title: const Text('تصحيحات أدلة التقييم المستوردة'),
            actions: [
              IconButton(
                  onPressed: _busy ? null : _reload,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'تحديث الطلبات'),
            ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                      'هذا المسار منفصل عن نتائج الأكاديمية الداخلية والنشاط المحلي. '
                      'لا يُعتمد أي تصحيح أو سحب حتى توقّعه جهة التقييم المخوّلة بمفتاح Ed25519 '
                      'مُسجّل لدى الخادم، ثم يوافق مسؤول مختلف عن مقدم الطلب. '
                      'تبقى نتيجة الاستيراد الأصلية وإيصالها بلا تغيير. '
                      'إن لم تُهيّئ المؤسسة مصدرًا مفوضًا فلن يقبل الخادم أي توقيع.'))),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.all(8),
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error))),
          if (_role.isNotEmpty)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('إرسال إفادة تصحيح أو سحب موقّعة',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          const Text(
                              'احصل على الظرف JSON الموقّع من نظام التقييم الموثوق. '
                              'لا يمكن توليد التوقيع من التطبيق.'),
                          TextField(
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.short)
                              ],
                              controller: _id,
                              decoration: const InputDecoration(
                                  labelText:
                                      'معرّف الدليل المستورد (studentUid_e_...)')),
                          Row(children: [
                            Expanded(
                                child: TextField(
                                    inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                    controller: _revision,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'الإصدار الحالي (صفر عند أول طلب)'))),
                            TextButton(
                                onPressed: _busy ? null : _open,
                                child: const Text('فحص الحالة')),
                          ]),
                          if (_recordStatus != null) Text(_recordStatus!),
                          TextField(
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(
                                    TextLimits.bulk)
                              ],
                              controller: _signedJson,
                              minLines: 5,
                              maxLines: 10,
                              decoration: const InputDecoration(
                                  labelText: 'الظرف الموقّع JSON',
                                  hintText:
                                      '{"statement": {...}, "signature": "..."}',
                                  border: OutlineInputBorder())),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                              onPressed: _busy ? null : _propose,
                              icon: const Icon(
                                  Icons.assignment_turned_in_outlined),
                              label: const Text('إرسال إلى الاعتماد المستقل')),
                        ]))),
          if (_role == 'admin') ...[
            const SizedBox(height: 16),
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('حالة مصادر التوقيع المفوّضة',
                              style: Theme.of(context).textTheme.titleMedium),
                          if (_sources.isEmpty)
                            const Text('لا يوجد مصدر تصحيح موقّع ومفوّض '
                                'مُهيّأ لهذه المؤسسة على الخادم. طلبات جديدة لن تُقبل.'),
                          for (final source in _sources)
                            ListTile(
                              title: Text(
                                  '${source['sourceSystem']} • ${source['keyId']}'),
                              subtitle: Text(
                                  'سند التفويض: ${source['authorizationRef']}\n'
                                  'التخصصات: ${source['disciplineIds']}\n'
                                  'الصلاحية: ${source['validFrom']} — ${source['validUntil']}'),
                              trailing: Icon(
                                  source['accepting'] == true
                                      ? Icons.verified_user
                                      : Icons.block,
                                  color: source['accepting'] == true
                                      ? Colors.green
                                      : Colors.orange),
                            ),
                        ]))),
            const SizedBox(height: 16),
            Text('طلبات الاعتماد الخارجي',
                style: Theme.of(context).textTheme.titleLarge),
            if (!_busy && _pending.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(12),
                  child:
                      Text('لا توجد تصحيحات مؤسسية معلّقة في النطاق المخوّل.')),
            for (final row in _pending)
              Card(
                  child: ListTile(
                title: Text('${row['evidenceDocumentId']} • ${row['action']}'),
                subtitle: Text(
                    'الطالب: ${row['studentUid']} • التخصص: ${row['disciplineId']}\n'
                    'المصدر: ${row['sourceSystem']} • مراجعة الإصدار: ${row['revision']}\n'
                    'المقدّم: ${row['proposedBy']} • السبب: ${row['reason']}'),
                isThreeLine: true,
                trailing: Wrap(spacing: 4, children: [
                  IconButton(
                      onPressed: _busy
                          ? null
                          : () =>
                              _showHistory(row['evidenceDocumentId'] as String),
                      tooltip: 'سجل التدقيق',
                      icon: const Icon(Icons.history)),
                  IconButton(
                      onPressed: _busy ? null : () => _decide(row, 'approve'),
                      tooltip: 'اعتماد مستقل',
                      icon: const Icon(Icons.verified_outlined)),
                  IconButton(
                      onPressed: _busy ? null : () => _decide(row, 'reject'),
                      tooltip: 'رفض الطلب',
                      icon: const Icon(Icons.block_outlined)),
                ]),
              )),
          ],
        ]),
      );
}
