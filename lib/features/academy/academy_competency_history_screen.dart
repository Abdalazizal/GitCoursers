import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_design_metrics.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Historical snapshots are archived training data, never live official grades.
class AcademyCompetencyHistoryScreen extends StatelessWidget {
  const AcademyCompetencyHistoryScreen(
      {super.key,
      required this.institutionId,
      required this.courseId,
      required this.competencyId,
      required this.title});

  final String institutionId, courseId, competencyId, title;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'تاريخ إتقان الشعب ومقارنتها',
      builder: (_) => _AcademyCompetencyHistoryScreenBody(
          institutionId: institutionId,
          courseId: courseId,
          competencyId: competencyId,
          title: title));
}

class _AcademyCompetencyHistoryScreenBody extends StatefulWidget {
  const _AcademyCompetencyHistoryScreenBody(
      {required this.institutionId,
      required this.courseId,
      required this.competencyId,
      required this.title});

  final String institutionId, courseId, competencyId, title;

  @override
  State<_AcademyCompetencyHistoryScreenBody> createState() => _HistoryState();
}

class _HistoryState extends State<_AcademyCompetencyHistoryScreenBody> {
  final _items = <Map<String, dynamic>>[];
  String? _cursor, _left, _right, _error;
  bool _more = true, _busy = false;
  Map<String, dynamic>? _comparison;
  late final String _userId;
  @override
  void initState() {
    super.initState();
    _userId = FirebaseAuth.instance.currentUser?.uid ?? '';
    _load();
  }

  Future<Map<String, dynamic>> _call(String action,
      [Map<String, dynamic> extras = const {}]) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != _userId || !user.emailVerified) {
      throw StateError('انتهت صلاحية الجلسة');
    }
    final claims = (await user.getIdTokenResult()).claims;
    if (claims?['role'] != 'admin' ||
        claims?['institutionId'] != widget.institutionId) {
      throw StateError('تقرير المقارنات متاح للإدارة المخولة فقط');
    }
    await ensureAcademyAppCheck();
    final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyCompetencies')
        .call({
      'action': action,
      'institutionId': widget.institutionId,
      'courseId': widget.courseId,
      'competencyId': widget.competencyId,
      ...extras
    });
    return Map<String, dynamic>.from(reply.data as Map);
  }

  List<Map<String, dynamic>> _rows(dynamic data) => (data as List? ?? const [])
      .whereType<Map>()
      .map((v) => Map<String, dynamic>.from(v))
      .toList();
  Future<void> _load({bool reset = false}) async {
    if (_busy) return;
    if (reset) {
      setState(() {
        _items.clear();
        _cursor = null;
        _left = null;
        _right = null;
        _comparison = null;
        _more = true;
      });
    }
    if (!_more) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final reply = await _call(
          'cohortHistoryList', {if (_cursor != null) 'cursor': _cursor});
      if (!mounted) return;
      setState(() {
        _items.addAll(_rows(reply['items']));
        _more = reply['hasMore'] == true;
        _cursor = reply['nextCursor'] as String?;
      });
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'تعذر تحميل التقارير التاريخية: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _compare() async {
    if (_busy || _left == null || _right == null || _left == _right) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _call(
          'cohortHistoryCompare', {'leftId': _left, 'rightId': _right});
      if (mounted) setState(() => _comparison = data);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذرت المقارنة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    if (_busy || _items.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      String? cursor;
      final content = StringBuffer();
      final seen = <String>{};
      for (int page = 0; page < 50; page++) {
        final data = await _call('cohortHistoryList',
            {'format': 'csv', if (cursor != null) 'cursor': cursor});
        final csv = '${data['csv'] ?? ''}'.replaceFirst('\ufeff', '');
        final lines = csv.split('\r\n');
        if (lines.isEmpty || !lines.first.startsWith('"')) {
          throw StateError('تنسيق تقرير غير متوقع');
        }
        if (page == 0) content.writeln('\ufeff${lines.first}');
        for (final row in lines.skip(1)) {
          if (row.isNotEmpty) content.writeln(row);
        }
        if (data['hasMore'] != true) {
          await FilePicker.platform.saveFile(
              dialogTitle: 'حفظ تاريخ إتقان الشعب',
              fileName: 'competency_history_${widget.competencyId}.csv',
              type: FileType.custom,
              allowedExtensions: const ['csv'],
              bytes: Uint8List.fromList(utf8.encode(content.toString())));
          return;
        }
        cursor = data['nextCursor'] as String?;
        if (cursor == null || !seen.add(cursor)) {
          throw StateError('مؤشر الصفحات غير صالح');
        }
      }
      throw StateError('بلغ التصدير حد 1000 لقطة؛ استخدم دفعات منفصلة');
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر التصدير: ${describeError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _itemLabel(Map<String, dynamic> item) {
    final date = '${item['completedAtUtc'] ?? ''}';
    return '${item['cohortId']} • ${item['termId']} • ${date.length >= 10 ? date.substring(0, 10) : date}';
  }

  Widget _metric(String name, Object? value, Color color) => Expanded(
      child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: AcademyProgramVisualIdentity.cardFor(context),
              borderRadius: AcademyDesignMetrics.scaled(context, 14)),
          child: Column(children: [
            Text(name,
                style: TextStyle(
                    color: AcademyProgramVisualIdentity.token(
                        context, AcademyProgramVisualIdentity.muted))),
            Text('$value',
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800, color: color)),
          ])));
  Widget _report(Map<String, dynamic> row) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.history_outlined),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(_itemLabel(row),
                      style: const TextStyle(fontWeight: FontWeight.w800))),
              const Chip(label: Text('تاريخي'))
            ]),
            const SizedBox(height: 8),
            Row(children: [
              _metric(
                  'إتقان تدريبي',
                  '${row['masteryRatePercent']}%',
                  AcademyProgramVisualIdentity.token(
                      context, AcademyProgramVisualIdentity.deepNavy)),
              const SizedBox(width: 8),
              _metric(
                  'تغطية الأدلة',
                  '${row['evidenceCoveragePercent']}%',
                  AcademyProgramVisualIdentity.token(
                      context, AcademyProgramVisualIdentity.royalBlue)),
            ]),
            const SizedBox(height: 6),
            Text(
                'الطلاب المؤهلون: ${row['eligible']} • المتقنون: ${row['mastered']}'),
          ])));
  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar:
              AcademyAppBar(title: const Text('تاريخ إتقان الشعب ومقارنتها')),
          body: Container(
              decoration: BoxDecoration(
                  gradient: AcademyProgramVisualIdentity.backgroundFor(
                      Theme.of(context))),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                        gradient: AcademyProgramVisualIdentity.navigationFor(
                            Theme.of(context)),
                        borderRadius: AcademyDesignMetrics.scaled(context, 22)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.title,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          const Text(
                              'مقارنة لقطات تاريخية بعد اكتمال فحص كل شعبة • ليست درجات رسمية أو مؤشرات حية',
                              style: TextStyle(color: Color(0xFFDBEDFF))),
                          const SizedBox(height: 5),
                          const Text(
                              'تغيّر عدد المسجلين أو المنهج بين الفترات قد يجعل المقارنة غير مباشرة',
                              style: TextStyle(color: Color(0xFFBCEFFE))),
                        ])),
                const SizedBox(height: 12),
                HorizonFlow(spacing: 8, runSpacing: 5, children: [
                  OutlinedButton.icon(
                      onPressed: _busy ? null : () => _load(reset: true),
                      icon: const Icon(Icons.refresh),
                      label: const Text('تحديث الأرشيف')),
                  OutlinedButton.icon(
                      onPressed: _busy ? null : _export,
                      icon: const Icon(Icons.download),
                      label: const Text('تصدير حتى 1000 لقطة CSV')),
                ]),
                if (_items.length >= 2)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(children: [
                            AcademyDropdownFormField<String>(
                                initialValue: _left,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                    labelText: 'التقرير الأساسي'),
                                items: [
                                  for (final item in _items)
                                    DropdownMenuItem(
                                        value: '${item['historyId']}',
                                        child: Text(_itemLabel(item)))
                                ],
                                onChanged: _busy
                                    ? null
                                    : (v) => setState(() => _left = v)),
                            const SizedBox(height: 9),
                            AcademyDropdownFormField<String>(
                                initialValue: _right,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                    labelText: 'التقرير المقارن'),
                                items: [
                                  for (final item in _items)
                                    DropdownMenuItem(
                                        value: '${item['historyId']}',
                                        child: Text(_itemLabel(item)))
                                ],
                                onChanged: _busy
                                    ? null
                                    : (v) => setState(() => _right = v)),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                                onPressed: _busy ||
                                        _left == null ||
                                        _right == null ||
                                        _left == _right
                                    ? null
                                    : _compare,
                                icon: const Icon(Icons.compare_arrows),
                                label: const Text('مقارنة التقريرين')),
                            if (_comparison != null)
                              Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text(
                                      'فرق الإتقان: ${_comparison!['deltaMasteryPercent']} نقطة مئوية • '
                                      'فرق تغطية الأدلة: ${_comparison!['deltaEvidenceCoveragePercent']} نقطة. '
                                      '${_comparison!['sameCurricularSource'] == true ? 'المرجع المنهجي متطابق. ' : 'تغير المرجع المنهجي؛ لا تُفسر النتيجة كتحسن مباشر. '}'
                                      'أحجام الشعب والفترات قد تختلف.')),
                          ]))),
                for (final item in _items) _report(item),
                if (_more)
                  OutlinedButton(
                      onPressed: _busy ? null : _load,
                      child: const Text('مزيد من اللقطات')),
                if (_items.isEmpty && !_busy)
                  const Card(
                      child: Padding(
                          padding: EdgeInsets.all(18),
                          child: Text(
                              'لا توجد تقارير مكتملة محفوظة بعد. تُنشأ اللقطات بدءًا من هذا الإصدار فقط.'))),
                if (_busy)
                  const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator())),
                if (_error != null)
                  Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))),
              ]))));
}
