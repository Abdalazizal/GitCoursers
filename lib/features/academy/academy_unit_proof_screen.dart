import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

import '../../core/errors/academy_error_text.dart';

/// Student-led verification of previously *approved* lessons of a large unit.
/// The server owns the evidence, enrollment binding, epochs and audit trail.
class AcademyUnitProofScreen extends StatefulWidget {
  const AcademyUnitProofScreen(
      {super.key,
      required this.courseId,
      required this.programId,
      required this.units});
  final String courseId, programId;
  final List<Map<String, dynamic>> units;
  @override
  State<AcademyUnitProofScreen> createState() => _UnitProofState();
}

class _UnitProofState extends State<AcademyUnitProofScreen> {
  String? _inst, _uid, _cohort, _cohortTitle, _unit, _message;
  bool _busy = false, _stop = false, _current = false, _ownUnit = false;
  Map<String, dynamic>? _state;
  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || !user.emailVerified) {
        throw StateError('يلزم تسجيل دخول موثّق');
      }
      final token = await user.getIdTokenResult();
      final inst = token.claims?['institutionId'];
      if (token.claims?['role'] != 'student' ||
          inst is! String ||
          inst.isEmpty) {
        throw StateError('التحقق مخصص للطالب المسجل');
      }
      if (!mounted) return;
      setState(() {
        _inst = inst;
        _uid = user.uid;
        _unit =
            widget.units.length > 1 ? widget.units[1]['id'] as String : null;
      });
    } catch (e) {
      if (mounted) setState(() => _message = describeError(e));
    }
  }

  Future<Map<String, dynamic>> _call(String action, {int? revision}) async {
    if (_inst == null || _cohort == null || _unit == null) {
      throw StateError('اختر الشعبة والوحدة أولًا');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != _uid || !user.emailVerified) {
      throw StateError('تغير الحساب');
    }
    final token = await user.getIdTokenResult();
    if (token.claims?['institutionId'] != _inst ||
        token.claims?['role'] != 'student') {
      throw StateError('تغيرت الصلاحيات');
    }
    await ensureAcademyAppCheck();
    final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyUnitBatchProof')
        .call(<String, dynamic>{
      'action': action,
      'institutionId': _inst,
      'courseId': widget.courseId,
      'unitId': _unit,
      'cohortId': _cohort,
      'mode': _ownUnit ? 'ownUnit' : 'previous',
      if (revision != null) 'expectedRevision': revision,
    });
    return Map<String, dynamic>.from(reply.data as Map);
  }

  void _apply(Map<String, dynamic> data) {
    if (!mounted) return;
    setState(() {
      _state = data['proof'] is Map
          ? Map<String, dynamic>.from(data['proof'] as Map)
          : null;
      _current = data['current'] == true;
    });
  }

  Future<void> _chooseCohort() async {
    if (_busy || _inst == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final items = <Map<String, dynamic>>[];
      String? cursor;
      var pages = 0;
      await ensureAcademyAppCheck();
      do {
        final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
            .sessionCallable('academyProgramAdmissions')
            .call({
          'action': 'registrationCohorts',
          'institutionId': _inst,
          'programId': widget.programId,
          if (cursor != null) 'cursor': cursor
        });
        final data = Map<String, dynamic>.from(r.data as Map);
        for (final raw in data['items'] as List? ?? []) {
          if (raw is Map && raw['id'] is String && raw['title'] is String) {
            items.add(Map<String, dynamic>.from(raw));
          }
        }
        cursor = data['nextCursor'] as String?;
        pages++;
      } while (cursor != null && pages < 10 && items.length < 100);
      if (!mounted) return;
      final picked = await showDialog<Map<String, dynamic>>(
          context: context,
          builder: (dialog) =>
              SimpleDialog(title: const Text('اختر الشعبة المسجلة'), children: [
                if (items.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                          'لم تظهر شعب. تأكد من اعتماد تسجيلك في الدورة.')),
                for (final row in items)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(dialog, row),
                      child: Text(row['title'] as String)),
              ]));
      if (!mounted || picked == null) return;
      setState(() {
        _cohort = picked['id'] as String;
        _cohortTitle = picked['title'] as String;
        _state = null;
        _current = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر اختيار الشعبة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (_cohort != null && mounted) await _status();
  }

  Future<void> _status() async {
    if (_busy || _cohort == null || _unit == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      _apply(await _call('status'));
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'تعذر فحص الحالة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run() async {
    if (_busy || _cohort == null || _unit == null) return;
    setState(() {
      _busy = true;
      _stop = false;
      _message = null;
    });
    try {
      var data = await _call('status');
      _apply(data);
      var state = data['proof'] is Map
          ? Map<String, dynamic>.from(data['proof'] as Map)
          : null;
      if (state?['status'] == 'approved' && data['current'] == true) {
        if (mounted) {
          setState(() => _message = 'المتطلبات مثبتة ومعتمدة لهذا التسجيل.');
        }
        return;
      }
      if (state == null ||
          data['current'] != true ||
          state['stale'] == true ||
          state['status'] == 'approved') {
        data = await _call('start', revision: state?['revision'] as int? ?? 0);
        _apply(data);
        state = Map<String, dynamic>.from(data['proof'] as Map);
      }
      var pageLimit = 0;
      while (state?['status'] == 'scanning' && !_stop && pageLimit < 75) {
        data = await _call('advance', revision: state!['revision'] as int);
        _apply(data);
        state = Map<String, dynamic>.from(data['proof'] as Map);
        pageLimit++;
      }
      if (_stop) {
        if (mounted) {
          setState(() => _message = 'توقّف الفحص، يمكنك استكماله لاحقًا.');
        }
        return;
      }
      if (state?['status'] == 'ready') {
        data = await _call('finish', revision: state!['revision'] as int);
        _apply(data);
        state = Map<String, dynamic>.from(data['proof'] as Map);
      }
      if (mounted) {
        setState(() => _message = state?['status'] == 'approved'
            ? 'تم التحقق من جميع الدروس السابقة المعتمدة، ويمكن فتح الوحدة وفق بقية شروط الإتاحة.'
            : 'لم يكتمل الفحص؛ اضغط استكمال بعد مراجعة المتطلبات.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'لم يُعتمد الإثبات: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar:
                AcademyAppBar(title: const Text('إثبات متطلبات فتح الوحدة')),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              const Text(
                  'فحص آمن للدروس المعتمدة في الوحدة السابقة أو الوحدة المختارة نفسها. '
                  'يُنفّذ على دفعات، ولا يعتمد على نسب يرسلها التطبيق أو على درجات رسمية.'),
              SwitchListTile(
                  title: const Text('التحقق من إنجاز الوحدة المختارة نفسها'),
                  subtitle: const Text(
                      'يساعد في إثبات إنجاز الوحدة الأخيرة للتقارير المؤسسية.'),
                  value: _ownUnit,
                  onChanged: _busy
                      ? null
                      : (v) => setState(() {
                            _ownUnit = v;
                            _unit = null;
                            _state = null;
                            _current = false;
                          })),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                  onPressed: _busy ? null : _chooseCohort,
                  icon: const Icon(Icons.groups_outlined),
                  label:
                      Text(_cohortTitle ?? 'اختر الشعبة ذات التسجيل المعتمد')),
              if (widget.units.isNotEmpty &&
                  (_ownUnit || widget.units.length > 1))
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _unit,
                    decoration: InputDecoration(
                        labelText: _ownUnit
                            ? 'الوحدة المراد إثبات إنجازها'
                            : 'الوحدة المراد فتحها'),
                    items: [
                      for (final u
                          in (_ownUnit ? widget.units : widget.units.skip(1)))
                        DropdownMenuItem<String>(
                            value: u['id'] as String,
                            child: Text(u['title'] as String))
                    ],
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                              _unit = v;
                              _state = null;
                              _current = false;
                            })),
              const SizedBox(height: 12),
              if (_state != null)
                Card(
                    child: ListTile(
                        leading: Icon(
                            _current && _state!['status'] == 'approved'
                                ? Icons.verified_outlined
                                : Icons.rule_outlined),
                        title: Text('الحالة: ${_state!['status']}'),
                        subtitle: Text(
                            'الدروس المفحوصة: ${_state!['processed'] ?? 0} — '
                            'الصفحات: ${_state!['pages'] ?? 0} — '
                            'مراجعة: ${_state!['revision'] ?? 0}'))),
              if (_busy) const LinearProgressIndicator(),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    onPressed: _busy ? null : _run,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('بدء / استكمال التحقق المعتمد')),
                OutlinedButton.icon(
                    onPressed:
                        _busy ? () => setState(() => _stop = true) : _status,
                    icon: Icon(_busy ? Icons.pause : Icons.refresh),
                    label: Text(
                        _busy ? 'إيقاف بعد الصفحة الحالية' : 'تحديث الحالة')),
              ]),
              if (_message != null)
                Padding(
                    padding: const EdgeInsets.all(12), child: Text(_message!)),
              const SizedBox(height: 14),
              const Text(
                  'أي تعديل لاحق في محتوى الدورة أو قرار اعتماد درس قد يستلزم إعادة التحقق. '
                  'إتمام الوحدة لا يصدر شهادة أو درجة أكاديمية رسمية.'),
            ])),
      );
}
