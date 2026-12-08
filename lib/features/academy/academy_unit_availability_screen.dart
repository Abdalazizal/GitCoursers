import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Reviewed institutional unit availability. The client cannot edit any
/// lesson, course, publication policy or audit document directly.
class AcademyUnitAvailabilityScreen extends StatefulWidget {
  const AcademyUnitAvailabilityScreen({super.key, required this.courseId});
  final String courseId;
  @override
  State<AcademyUnitAvailabilityScreen> createState() =>
      _AcademyUnitAvailabilityState();
}

class _AcademyUnitAvailabilityState
    extends State<AcademyUnitAvailabilityScreen> {
  final _reason = TextEditingController();
  final _start = TextEditingController();
  final _end = TextEditingController();
  String? _institution, _userUid, _role, _selectedUnit;
  String _mode = 'open';
  bool _requiresPrevious = false;
  bool _hideTitle = false;
  int _courseRevision = 0;
  bool _busy = false;
  String? _message;
  List<Map<String, dynamic>> _units = [];
  List<Map<String, dynamic>> _policies = [];
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> payload) async {
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyUnitAvailability')
        .call({
      'institutionId': _institution,
      'courseId': widget.courseId,
      ...payload,
    });
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل الدخول ببريد مؤكد');
      }
      final token = await user.getIdTokenResult();
      final inst = token.claims?['institutionId'];
      final role = token.claims?['role'];
      if (inst is! String ||
          inst.isEmpty ||
          !const {'teacher', 'admin'}.contains(role)) {
        throw StateError('هذه الإدارة مخصصة للمعلم والإدارة المخوّلة');
      }
      _institution = inst;
      _userUid = user.uid;
      _role = role as String;
      final course = await FirebaseFirestore.instance
          .collection('institutions')
          .doc(inst)
          .collection('academy_catalog')
          .doc(widget.courseId)
          .get(const GetOptions(source: Source.server));
      final data = course.data();
      if (data == null ||
          data['status'] != 'published' ||
          data['type'] != 'course' ||
          data['outline'] is! List) {
        throw StateError('الدورة غير منشورة');
      }
      final response = await _call({'action': 'list'});
      final units = (data['outline'] as List)
          .whereType<Map>()
          .map((v) => Map<String, dynamic>.from(v))
          .toList();
      final policies = (response['policies'] as List? ?? [])
          .whereType<Map>()
          .map((v) => Map<String, dynamic>.from(v))
          .toList();
      final requests = (response['requests'] as List? ?? [])
          .whereType<Map>()
          .map((v) => Map<String, dynamic>.from(v))
          .toList();
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != _userUid) {
        return;
      }
      setState(() {
        _units = units;
        _policies = policies;
        _requests = requests;
        _courseRevision = (response['courseRevision'] as num).toInt();
        if (!_units.any((v) => v['id'] == _selectedUnit)) _selectedUnit = null;
        _message = 'تم تحميل أحدث حالة إتاحة وطلبات المراجعة من الخادم.';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر التحميل: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, dynamic>? get _current {
    for (final row in _policies) {
      if (row['unitId'] == _selectedUnit) return row;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy || _selectedUnit == null) return;
    if (_reason.text.trim().length < 8) {
      setState(() => _message = 'اكتب سببًا من 8 أحرف على الأقل');
      return;
    }
    if (_mode == 'scheduled') {
      final pattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
      if (!pattern.hasMatch(_start.text.trim()) ||
          !pattern.hasMatch(_end.text.trim()) ||
          _start.text.trim().compareTo(_end.text.trim()) >= 0) {
        setState(() => _message =
            'أدخل بداية ونهاية صحيحتين YYYY-MM-DD بتوقيت UTC، النهاية غير شاملة');
        return;
      }
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await _call({
        'action': 'propose',
        'unitId': _selectedUnit,
        'mode': _mode,
        'startOn': _mode == 'scheduled' ? _start.text.trim() : '',
        'endOn': _mode == 'scheduled' ? _end.text.trim() : '',
        'expectedCourseRevision': _courseRevision,
        'expectedGateRevision': _current?['revision'] ?? 0,
        'requiresPrevious': _requiresPrevious,
        'hideTitle': _hideTitle,
        'reason': _reason.text.trim(),
      });
      if (!mounted) return;
      _reason.clear();
      setState(() => _message =
          'سُجل الطلب ${result['requestId']} للمراجعة المستقلة، لم تتغير إتاحة الطلاب بعد.');
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر إرسال المقترح: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  Future<void> _decide(Map<String, dynamic> row, String action) async {
    if (_busy) return;
    String reason = '';
    if (action == 'reject') {
      final controller = TextEditingController();
      try {
        final value = await showSettledDialog<String>(
            context: context,
            builder: (context) => DiscardChangesGuard(
                controllers: [controller],
                child: AlertDialog(
                  title: const Text('سبب رفض طلب الإتاحة'),
                  content: TextField(
                      controller: controller,
                      maxLength: 400,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          labelText: 'سبب واضح (8 أحرف على الأقل)')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(context, controller.text.trim()),
                        child: const Text('تأكيد الرفض'))
                  ],
                )));
        if (value == null || value.length < 8) return;
        reason = value;
      } finally {
        controller.dispose();
      }
    } else if (action == 'approve') {
      final confirmed = await showSettledDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('تأكيد سياسة الإتاحة الجديدة؟'),
                content: const Text(
                    'سيُحدّث الخادم حالة دروس الوحدة ويراجع سجل إتمام الدورة. '
                    'المواعيد بتوقيت UTC ونهاية الإتاحة غير شاملة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('اعتماد مستقل'))
                ],
              ));
      if (confirmed != true) return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _call({
        'action': action,
        'requestId': row['requestId'],
        'expectedRevision': row['revision'],
        if (action == 'reject') 'decisionReason': reason
      });
      if (mounted) setState(() => _message = 'تم حفظ القرار في سجل التدقيق.');
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر تنفيذ القرار: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('نشر وإخفاء وجدولة الوحدات'),
              actions: [
                IconButton(
                    tooltip: 'تحديث',
                    onPressed: _busy ? null : _load,
                    icon: const Icon(Icons.refresh))
              ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'إتاحة المحتوى مؤسسيًا: المعلم يقترح، والإدارة المفوضة تعتمد. '
                'لا تظهر التغييرات للطالب قبل الموافقة المستقلة.'),
            const SizedBox(height: 10),
            Text('الدورة ${widget.courseId} • المراجعة $_courseRevision'),
            if (_busy) const LinearProgressIndicator(),
            if (_message != null)
              Padding(
                  padding: const EdgeInsets.all(12), child: Text(_message!)),
            if (_units.isNotEmpty) ...[
              AcademyDropdownFormField<String>(
                  isExpanded: true,
                  initialValue: _selectedUnit,
                  decoration: const InputDecoration(
                      labelText: 'الوحدة المطلوب ضبط إتاحتها'),
                  items: [
                    for (final unit in _units)
                      DropdownMenuItem<String>(
                          value: unit['id'] as String,
                          child: Text(unit['title'] as String))
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                            _selectedUnit = value;
                            Map<String, dynamic>? current;
                            for (final r in _policies) {
                              if (r['unitId'] == value) {
                                current = r;
                                break;
                              }
                            }
                            _mode = current?['mode'] as String? ?? 'open';
                            _requiresPrevious =
                                current?['requiresPrevious'] == true;
                            _hideTitle = current?['hideTitle'] == true;
                            _start.text = current?['startOn']?.toString() ?? '';
                            _end.text = current?['endOn']?.toString() ?? '';
                          })),
              if (_current != null)
                Card(
                    child: ListTile(
                        title: Text('الحالة المعتمدة: ${_current?['mode']}'),
                        subtitle: Text(
                            'متطلب سابق: ${_current?['requiresPrevious'] == true ? 'نعم' : 'لا'} • إخفاء الاسم: ${_current?['hideTitle'] == true ? 'نعم' : 'لا'} • الفترة: ${_current?['startOn']} — ${_current?['endOn']} '
                            '• مراجعة الإتاحة ${_current?['revision']}'))),
              AcademyDropdownFormField<String>(
                  isExpanded: true,
                  initialValue: _mode,
                  decoration:
                      const InputDecoration(labelText: 'الإتاحة الجديدة'),
                  items: const [
                    DropdownMenuItem(value: 'open', child: Text('إتاحة فورًا')),
                    DropdownMenuItem(
                        value: 'hidden', child: Text('إخفاء عن الطالب')),
                    DropdownMenuItem(
                        value: 'scheduled',
                        child: Text('جدولة زمنية بتوقيت UTC')),
                  ],
                  onChanged: _busy
                      ? null
                      : (v) {
                          if (v != null) setState(() => _mode = v);
                        }),
              if (_mode == 'scheduled') ...[
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _start,
                    decoration: const InputDecoration(
                        labelText: 'بداية الإتاحة UTC — YYYY-MM-DD')),
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _end,
                    decoration: const InputDecoration(
                        labelText: 'نهاية الإتاحة غير شاملة UTC — YYYY-MM-DD')),
              ],
              SwitchListTile(
                  title: const Text('اشتراط إنجاز الوحدة السابقة'),
                  subtitle: const Text(
                      'يتحقق الخادم من إنجاز الدروس المعتمد ومن تسجيل الطالب الحالي؛ لا يُتاح للوحدة الأولى'),
                  value: _requiresPrevious,
                  onChanged: _busy ||
                          _units.isEmpty ||
                          _selectedUnit == _units.first['id']
                      ? null
                      : (v) => setState(() => _requiresPrevious = v)),
              SwitchListTile(
                  title: const Text('إخفاء عنوان الوحدة في وصف الدورة للطلاب'),
                  subtitle: const Text(
                      'تظهر للطلاب وحدة غير معلنة؛ تُعرض التفاصيل للمسؤولين فقط'),
                  value: _hideTitle,
                  onChanged:
                      _busy ? null : (v) => setState(() => _hideTitle = v)),
              TextField(
                  controller: _reason,
                  maxLength: 400,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'السبب المؤسسي للتغيير')),
              FilledButton.icon(
                  onPressed: _busy || _selectedUnit == null ? null : _submit,
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('إرسال السياسة للمراجعة')),
              const Divider(),
              Text('طلبات الإتاحة (حتى 30 طلبًا لكل دورة)',
                  style: Theme.of(context).textTheme.titleMedium),
              if (_requests.isEmpty)
                const HorizonInlineEmpty('لا توجد طلبات مراجعة.'),
              for (final row in _requests)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  '${row['unitId']} • ${row['mode']} • ${row['status']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              Text('السبب: ${row['reason']}'),
                              Text(
                                  'إنجاز السابق: ${row['requiresPrevious'] == true ? 'مطلوب' : 'غير مطلوب'} • إخفاء العنوان: ${row['hideTitle'] == true ? 'نعم' : 'لا'}'),
                              if (row['mode'] == 'scheduled')
                                Text(
                                    'من ${row['startOn']} إلى ${row['endOn']} UTC'),
                              if ((row['decisionReason'] ?? '')
                                  .toString()
                                  .isNotEmpty)
                                Text('سبب القرار: ${row['decisionReason']}'),
                              if (row['status'] == 'submitted')
                                Wrap(spacing: 8, children: [
                                  if (_role == 'admin' &&
                                      row['requestedByUid'] != _userUid) ...[
                                    FilledButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _decide(row, 'approve'),
                                        child: const Text('اعتماد')),
                                    OutlinedButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _decide(row, 'reject'),
                                        child: const Text('رفض')),
                                  ],
                                  if (row['requestedByUid'] == _userUid)
                                    TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _decide(row, 'cancel'),
                                        child: const Text('إلغاء الطلب')),
                                ]),
                            ]))),
            ],
          ]),
        ),
      );
}
