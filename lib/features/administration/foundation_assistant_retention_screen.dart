import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../academy/assistant/assistant_cloud_client.dart';
import 'foundation_report_design.dart';

class FoundationAssistantRetentionScreen extends StatelessWidget {
  const FoundationAssistantRetentionScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'احتفاظ عدادات المساعد',
      builder: (_) => _FoundationAssistantRetentionScreenBody());
}

class _FoundationAssistantRetentionScreenBody extends StatefulWidget {
  const _FoundationAssistantRetentionScreenBody();

  @override
  State<_FoundationAssistantRetentionScreenBody> createState() =>
      _RetentionState();
}

class _RetentionState extends State<_FoundationAssistantRetentionScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  final _institution = TextEditingController(),
      _reason = TextEditingController();
  StreamSubscription<User?>? _subscription;
  static const _collections = {
    'academy_learning_hall_ai_quotas': 'حصص المزود الخارجي',
    'academy_assistant_local_quotas': 'حصص البحث المحلي',
    'academy_assistant_daily_usage': 'إحصاءات المؤسسة اليومية'
  };
  String _collection = _collections.keys.first;
  Map<String, dynamic>? _preview;
  String? _message;
  bool _invalid = false, _busy = false;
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
          _preview = null;
          _institution.clear();
          _reason.clear();
          _message = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _institution.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(bool remove) async {
    if (!_same || _busy) return;
    final id = _institution.text.trim(),
        collection = _collection,
        reason = _reason.text.trim(),
        preview = _preview;
    if (id.isEmpty || remove && (preview == null || reason.length < 12)) {
      setState(
          () => _message = 'حدد المؤسسة واعرض المعاينة وأدخل سببًا كافيًا.');
      return;
    }
    if (remove) {
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('حذف العدادات القديمة'),
                  content: Text(
                      'سيُحذف ${preview!['eligible']} عدادًا أقدم من الحد المعروض. لا يمكن استعادتها من هذه الشاشة.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد'))
                  ]));
      if (yes != true ||
          !mounted ||
          !_same ||
          _busy ||
          _institution.text.trim() != id ||
          _collection != collection ||
          !identical(_preview, preview)) {
        return;
      }
    }
    setState(() {
      _busy = true;
      _message = null;
      _preview = null;
    });
    try {
      final r = await AssistantCloudClient(_uid!, admin: true)
          .call('foundationAssistantRetention', {
        'institutionId': id,
        'collection': collection,
        'action': remove ? 'delete' : 'preview',
        if (remove) 'expectedDigest': preview!['digest'],
        if (remove) 'reason': reason
      });
      if (!mounted ||
          !_same ||
          _institution.text.trim() != id ||
          _collection != collection) {
        return;
      }
      setState(() {
        if (!remove) _preview = r;
        _message = remove
            ? 'حُذف ${r['deleted']} سجلًا. أعد المعاينة للدفعة التالية.'
            : null;
      });
    } catch (_) {
      if (mounted && _same) {
        setState(
            () => _message = 'تعذرت العملية أو تغيرت المعاينة. أعد تحميلها.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(title: const Text('احتفاظ عدادات المساعد')),
          body: !_same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Card(
                      child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                              'يحمي النظام آخر 90 يومًا. التنظيف يدوي بعد المعاينة، ويقتصر على عدادات الطلبات؛ لا يحذف الدروس أو الدرجات.'))),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: _institution,
                      enabled: !_busy,
                      onChanged: (_) => setState(() => _preview = null),
                      decoration:
                          const InputDecoration(labelText: 'معرف المؤسسة')),
                  AcademyDropdownFormField<String>(
                      isExpanded: true,
                      initialValue: _collection,
                      items: [
                        for (final e in _collections.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value))
                      ],
                      onChanged: _busy
                          ? null
                          : (v) => setState(() {
                                _collection = v!;
                                _preview = null;
                              })),
                  FilledButton.icon(
                      onPressed: _busy ? null : () => _run(false),
                      icon: const Icon(Icons.search),
                      label: const Text('معاينة الدفعة')),
                  if (_preview != null) ...[
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('أقدم من: ${_preview!['cutoff']} UTC'),
                                  Text('صالحة للحذف: ${_preview!['eligible']}'),
                                  Text(
                                      'غير مطابقة (لن تُحذف): ${_preview!['invalid']}'),
                                  if (_preview!['mayHaveMore'] == true)
                                    const Text('قد توجد دفعات أخرى.')
                                ]))),
                    TextField(
                        controller: _reason,
                        enabled: !_busy,
                        maxLength: 500,
                        decoration:
                            const InputDecoration(labelText: 'سبب الحذف')),
                    FilledButton(
                        onPressed: _busy || _preview!['eligible'] == 0
                            ? null
                            : () => _run(true),
                        child: const Text('حذف الدفعة بعد التأكيد'))
                  ],
                  if (_busy) const LinearProgressIndicator(),
                  if (_message != null) Text(_message!),
                ])));
}
