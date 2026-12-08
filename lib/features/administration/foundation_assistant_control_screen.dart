import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../academy/assistant/assistant_cloud_client.dart';
import '../academy/assistant/assistant_policy_model.dart';
import 'assistant/assistant_usage_panel.dart';
import 'foundation_report_design.dart';

class FoundationAssistantControlScreen extends StatelessWidget {
  const FoundationAssistantControlScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'حوكمة المساعد التعليمي',
      builder: (_) => _FoundationAssistantControlScreenBody());
}

class _FoundationAssistantControlScreenBody extends StatefulWidget {
  const _FoundationAssistantControlScreenBody();

  @override
  State<_FoundationAssistantControlScreenBody> createState() =>
      _AssistantControlState();
}

class _AssistantControlState
    extends State<_FoundationAssistantControlScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  final _institution = TextEditingController(),
      _reason = TextEditingController(),
      _daily = TextEditingController(),
      _total = TextEditingController(),
      _localLimit = TextEditingController(),
      _historyRevision = TextEditingController();
  StreamSubscription<User?>? _sub;
  bool _busy = false, _invalid = false, _external = false, _local = false;
  AssistantPolicyModel? _policy;
  Map<String, dynamic>? _usage, _history;
  String? _message;
  int _days = 7;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _sub = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _clear();
          _institution.clear();
        });
      }
    });
  }

  void _clear() {
    _policy = null;
    _usage = null;
    _history = null;
    _message = null;
    _reason.clear();
    _daily.clear();
    _total.clear();
    _localLimit.clear();
    _historyRevision.clear();
  }

  @override
  void dispose() {
    _sub?.cancel();
    for (final c in [
      _institution,
      _reason,
      _daily,
      _total,
      _localLimit,
      _historyRevision
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _apply(AssistantPolicyModel p) {
    _policy = p;
    _external = p.externalEnabled;
    _local = p.localEnabled;
    _daily.text = '${p.dailyLimit}';
    _total.text = '${p.institutionDailyLimit}';
    _localLimit.text = '${p.localDailyLimit}';
  }

  Future<void> _run(String action) async {
    if (_busy || !_same) return;
    final id = _institution.text.trim(),
        reason = _reason.text.trim(),
        revision = int.tryParse(_historyRevision.text);
    if (id.isEmpty ||
        (['save', 'restore'].contains(action) &&
            (_policy == null || reason.length < 12))) {
      setState(() => _message = 'حمّل السياسة وأدخل سببًا لا يقل عن 12 حرفًا.');
      return;
    }
    final data = <String, dynamic>{'institutionId': id};
    String name = 'foundationAssistantPolicy';
    try {
      if (action == 'save') {
        name = 'foundationSaveAssistantPolicy';
        data['policy'] = AssistantPolicyModel.fromMap({
          'revision': _policy!.revision,
          'externalEnabled': _external,
          'localEnabled': _local,
          'dailyLimit': int.tryParse(_daily.text),
          'institutionDailyLimit': int.tryParse(_total.text),
          'localDailyLimit': int.tryParse(_localLimit.text)
        }).toMap();
        data['reason'] = reason;
      }
      if (action == 'usage') {
        name = 'foundationAssistantUsage';
        data['days'] = _days;
      }
      if (action == 'history') {
        if (revision == null || revision < 1) throw const FormatException();
        name = 'foundationAssistantPolicyHistory';
        data['revision'] = revision;
      }
      if (action == 'restore') {
        if (revision == null ||
            revision < 1 ||
            _history == null ||
            (_history!['policy'] as Map)['revision'] != revision) {
          throw const FormatException();
        }
        name = 'foundationRestoreAssistantPolicy';
        data.addAll({
          'expectedRevision': _policy!.revision,
          'sourceRevision': revision,
          'reason': reason
        });
      }
    } catch (_) {
      setState(() => _message =
          'تحقق من الحدود ورقم المراجعة، وحمّل المراجعة قبل استعادتها.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      if (action == 'get') _clear();
      if (action == 'usage') _usage = null;
      if (action == 'history') _history = null;
    });
    try {
      final r = await AssistantCloudClient(_uid!, admin: true).call(name, data);
      if (!mounted || !_same || _institution.text.trim() != id) return;
      setState(() {
        if (action == 'usage') {
          _usage = r;
        } else if (action == 'history') {
          _history = r;
        } else {
          _apply(AssistantPolicyModel.fromMap(r['policy'] as Map));
          _history = null;
          _usage = null;
        }
        _message = 'تم تنفيذ الطلب.';
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر تنفيذ العملية. أعد تحميل السياسة وتحقق من الصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _number(TextEditingController c, String title) => TextField(
      inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
      controller: c,
      enabled: !_busy,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: title));
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('حوكمة المساعد التعليمي')),
          body: !_same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: _institution,
                      enabled: !_busy,
                      onChanged: (_) => setState(_clear),
                      decoration:
                          const InputDecoration(labelText: 'معرف المؤسسة')),
                  FilledButton(
                      onPressed: _busy ? null : () => _run('get'),
                      child: const Text('تحميل السياسة')),
                  if (_policy != null) ...[
                    Text('المراجعة الحالية: ${_policy!.revision}'),
                    SwitchListTile(
                        value: _external,
                        onChanged:
                            _busy ? null : (v) => setState(() => _external = v),
                        title: const Text('السماح بالمزود الخارجي')),
                    SwitchListTile(
                        value: _local,
                        onChanged:
                            _busy ? null : (v) => setState(() => _local = v),
                        title: const Text('السماح بالبحث المحلي')),
                    _number(_daily, 'طلبات الطالب الخارجية يوميًا (1–30)'),
                    _number(_total, 'طلبات المؤسسة الخارجية يوميًا (1–10000)'),
                    _number(_localLimit, 'طلبات البحث المحلي للطالب (1–100)'),
                    TextField(
                        controller: _reason,
                        enabled: !_busy,
                        maxLength: 500,
                        decoration: const InputDecoration(
                            labelText: 'سبب التعديل أو الاستعادة')),
                    FilledButton(
                        onPressed: _busy ? null : () => _run('save'),
                        child: const Text('حفظ مراجعة جديدة')),
                    const Divider(),
                    _number(_historyRevision, 'رقم المراجعة السابقة'),
                    OutlinedButton(
                        onPressed: _busy ? null : () => _run('history'),
                        child: const Text('عرض المراجعة السابقة')),
                    if (_history != null) ...[
                      Text('سبب المراجعة: ${_history!['reason']}'),
                      SelectableText('${_history!['policy']}'),
                      OutlinedButton(
                          onPressed: _busy ? null : () => _run('restore'),
                          child: const Text('استعادة كمراجعة جديدة'))
                    ],
                    const Divider(),
                    AcademyDropdown<int>(
                        value: _days,
                        items: [
                          for (final d in [7, 14, 30])
                            DropdownMenuItem(value: d, child: Text('$d يومًا'))
                        ],
                        onChanged: _busy
                            ? null
                            : (v) => setState(() {
                                  _days = v!;
                                  _usage = null;
                                })),
                    OutlinedButton(
                        onPressed: _busy ? null : () => _run('usage'),
                        child: const Text('تحميل مؤشرات الاستخدام')),
                  ],
                  if (_usage != null) AssistantUsagePanel(usage: _usage!),
                  if (_busy) const LinearProgressIndicator(),
                  if (_message != null) Text(_message!),
                ])));
}
