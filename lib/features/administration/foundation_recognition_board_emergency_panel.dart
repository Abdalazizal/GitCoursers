import '../../app/widgets/horizon_flow.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';

class FoundationRecognitionBoardEmergencyPanel extends StatefulWidget {
  const FoundationRecognitionBoardEmergencyPanel(
      {super.key, required this.institutionId});
  final String institutionId;
  @override
  State<FoundationRecognitionBoardEmergencyPanel> createState() => _State();
}

class _State extends State<FoundationRecognitionBoardEmergencyPanel> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  final _reason = TextEditingController();
  StreamSubscription<User?>? _subscription;
  Map<String, dynamic>? _state;
  bool _busy = false, _invalid = false;
  String? _message;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _subscription = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _state = null;
          _reason.clear();
          _message = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(String action) async {
    if (!_same || _busy) return;
    final institution = widget.institutionId,
        old = _state,
        reason = _reason.text.trim();
    if (action != 'get') {
      if (old == null || reason.length < 12 || reason.length > 500) return;
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تأكيد إجراء الخصوصية'),
                  content: Text(action == 'resume'
                      ? 'السماح بمشاركات جديدة وفق السياسة. المنشورات المبطلة لن تعود.'
                      : 'ستصبح جميع المنشورات السابقة غير ظاهرة. لن تُحذف الجوائز أو النقاط.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('رجوع')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد'))
                  ]));
      if (yes != true ||
          !mounted ||
          !_same ||
          _busy ||
          widget.institutionId != institution ||
          _state != old) {
        return;
      }
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ensureAcademyAppCheck();
      if (!_same) return;
      final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('foundationRecognitionBoardEmergency')
          .call({
        'institutionId': institution,
        'action': action,
        if (action != 'get') ...{
          'expectedEpoch': old!['epoch'],
          'expectedFrozen': old['frozen'],
          'reason': reason
        }
      });
      if (!mounted || !_same || widget.institutionId != institution) return;
      final p = Map<String, dynamic>.from(r.data as Map);
      if (p['institutionId'] != institution ||
          p['epoch'] is! int ||
          p['frozen'] is! bool) {
        throw StateError('response');
      }
      setState(() {
        _state = p;
        _reason.clear();
        _message = 'تم تحميل حالة الخصوصية الحالية.';
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() {
          _state = null;
          _message =
              'تعذر التنفيذ؛ أعد تحميل الحالة للتحقق من المراجعة الحالية.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('طوارئ خصوصية لوحة الشرف',
                style: Theme.of(context).textTheme.titleMedium),
            const Text(
                'تحكم مستقل عن النسخ الاحتياطية للكتالوج. الإبطال يمنع عودة المنشورات السابقة، ولا يمس رصيد الطالب أو جوائزه.'),
            OutlinedButton(
                onPressed: _busy || !_same ? null : () => _run('get'),
                child: const Text('تحميل الحالة الحالية')),
            if (_busy) const LinearProgressIndicator(),
            if (_message != null) Text(_message!),
            if (_same && _state != null) ...[
              Text(_state!['frozen'] == true
                  ? 'النشر مجمد'
                  : 'لا يوجد تجميد طارئ'),
              Text('جيل الخصوصية: ${_state!['epoch']}'),
              TextField(
                  controller: _reason,
                  enabled: !_busy,
                  maxLength: 500,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      labelText: 'سبب الإجراء (12 حرفًا على الأقل)')),
              HorizonFlow(spacing: 8, children: [
                for (final a in <String, String>{
                  if (_state!['frozen'] == true)
                    'resume': 'رفع التجميد'
                  else
                    'freeze': 'تجميد وإبطال',
                  'invalidate': 'إبطال كل المنشورات'
                }.entries)
                  OutlinedButton(
                      onPressed: _busy || _reason.text.trim().length < 12
                          ? null
                          : () => _run(a.key),
                      child: Text(a.value))
              ])
            ]
          ])));
}
