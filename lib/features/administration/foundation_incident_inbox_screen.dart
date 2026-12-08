import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import '../../core/security/academy_firebase.dart';

/// Private server-scoped in-app escalation inbox (not push/email).
class FoundationIncidentInboxScreen extends StatelessWidget {
  const FoundationIncidentInboxScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'إشعارات التصعيد الخاصة بي',
      builder: (_) => _FoundationIncidentInboxScreenBody());
}

class _FoundationIncidentInboxScreenBody extends StatefulWidget {
  const _FoundationIncidentInboxScreenBody();

  @override
  State<_FoundationIncidentInboxScreenBody> createState() => _InboxState();
}

class _InboxState extends State<_FoundationIncidentInboxScreenBody> {
  final _functions = FirebaseFunctions.instanceFor(region: 'us-central1');
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  final _rows = <Map<String, dynamic>>[];
  String? _cursor, _error;
  bool _busy = false, _unreadOnly = false, _invalidated = false;
  int? _total, _unread;
  StreamSubscription<User?>? _authSubscription;
  bool get _sameAccount =>
      !_invalidated &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted && user?.uid != _uid) {
        setState(() {
          _invalidated = true;
          _rows.clear();
          _cursor = null;
          _total = null;
          _unread = null;
          _error = 'تغير الحساب؛ أعد فتح الصندوق.';
        });
      }
    });
    _load(true);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy || !mounted) return;
    if (!_sameAccount) {
      setState(() {
        _invalidated = true;
        _rows.clear();
        _cursor = null;
        _total = null;
        _unread = null;
        _error = 'تغير الحساب؛ أعد فتح الصندوق.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'تعذر تنفيذ العملية. تحقق من الاتصال والصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    await ensureAcademyAppCheck();
    final result = await _functions.sessionCallable(name).call(data);
    if (!_sameAccount) throw StateError('account changed');
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> _load(bool reset) => _run(() async {
        final data = await _call('foundationIncidentNotifications', {
          'limit': 20,
          'summary': true,
          if (_unreadOnly) 'status': 'unread',
          if (!reset && _cursor != null) 'cursor': _cursor
        });
        final rows = (data['notifications'] as List)
            .map((v) => Map<String, dynamic>.from(v as Map))
            .toList();
        if (!mounted) return;
        setState(() {
          final summary = data['summary'] as Map;
          _total = summary['total'] as int;
          _unread = summary['unread'] as int;
          if (reset) _rows.clear();
          for (final row in rows) {
            if (!_rows
                .any((r) => r['notificationId'] == row['notificationId'])) {
              _rows.add(row);
            }
          }
          _cursor = data['nextCursor'] as String?;
        });
      });
  Future<void> _readMany(List<String> ids) async {
    if (ids.isEmpty) return;
    var succeeded = false;
    await _run(() async {
      final result = await _call(
          'foundationReadIncidentNotifications', {'notificationIds': ids});
      if (!mounted || !_sameAccount) return;
      final changed = (result['notifications'] as List)
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
      setState(() {
        for (final updated in changed) {
          final i = _rows.indexWhere(
              (r) => r['notificationId'] == updated['notificationId']);
          if (i >= 0) _rows[i] = updated;
        }
        _cursor = null;
        _total = null;
        _unread = null;
      });
      succeeded = true;
    });
    if (succeeded && mounted && _sameAccount) await _load(true);
  }

  Future<void> _readNext() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد القراءة الجماعية'),
                content: const Text(
                    'سيتم تعليم أحدث 50 إشعارًا غير مقروء كأنها مقروءة، بما فيها الإشعارات غير المحمّلة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (confirmed != true || !mounted || !_sameAccount) return;
    var done = false;
    await _run(() async {
      final result =
          await _call('foundationReadNextIncidentNotifications', {'limit': 50});
      if (!mounted || !_sameAccount) return;
      setState(() {
        _rows.clear();
        _cursor = null;
        _total = null;
        _unread = null;
      });
      done = true;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم تحديث ${result['updated']} إشعارًا')));
    });
    if (done && mounted && _sameAccount) await _load(true);
  }

  Future<void> _read(Map<String, dynamic> row) =>
      _readMany([row['notificationId'] as String]);
  Future<void> _details(Map<String, dynamic> row) => _run(() async {
        final data =
            await _call('foundationGetIncident', {'id': row['incidentId']});
        if (!mounted || !_sameAccount) return;
        final record = Map<String, dynamic>.from(data['incident'] as Map);
        await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: Text('${record['title']}'),
                    content: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('الحالة الحالية: ${const {
                                'open': 'مفتوح',
                                'in_review': 'قيد المراجعة',
                                'resolved': 'مغلق'
                              }[record['status']] ?? 'غير معروفة'}'),
                          Text('المراجعة الحالية: ${record['revision']}'),
                          Text('الموعد الحالي: ${_date(record['dueAtMs'])}'),
                          Text(
                              'المسؤول الحالي: ${record['ownerUid'] ?? 'غير مسند'}'),
                          if (record['revision'] != row['sourceRevision'])
                            const Text('تغير السجل منذ وقت الإشعار.'),
                          const Text(
                              'للتعديل، استخدم سجل الحوادث والمخاطر والقرارات.'),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق'))
                    ]));
      });
  String _date(dynamic value) => value is int
      ? DateTime.fromMillisecondsSinceEpoch(value)
          .toLocal()
          .toString()
          .substring(0, 16)
      : '—';
  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('إشعارات التصعيد الخاصة بي'),
              actions: [
                IconButton(
                    onPressed: _busy ? null : () => _load(true),
                    icon: const Icon(Icons.refresh),
                    tooltip: 'تحديث')
              ]),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            const Text(
                'إشعارات داخل التطبيق فقط. لا تُرسل رسائل خارجية. اضغط على الإشعار للاطلاع على حالة السجل الحالية.'),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) Text(_error!),
            if (_sameAccount) ...[
              SwitchListTile(
                  title: const Text('غير المقروءة في الصندوق الكامل'),
                  value: _unreadOnly,
                  onChanged: _busy
                      ? null
                      : (v) {
                          setState(() {
                            _unreadOnly = v;
                            _rows.clear();
                            _cursor = null;
                          });
                          _load(true);
                        }),
              Text(
                  'إجمالي الصندوق: ${_total ?? '—'} • غير مقروء: ${_unread ?? '—'}'),
              OutlinedButton.icon(
                  onPressed: _busy || !_rows.any((r) => r['status'] == 'unread')
                      ? null
                      : () => _readMany(_rows
                          .where((r) => r['status'] == 'unread')
                          .take(50)
                          .map((r) => r['notificationId'] as String)
                          .toList()),
                  icon: const Icon(Icons.done_all),
                  label: const Text('قراءة حتى 50 إشعارًا من المحمّل')),
              OutlinedButton.icon(
                  onPressed: _busy || _unread == 0 ? null : _readNext,
                  icon: const Icon(Icons.mark_email_read_outlined),
                  label: const Text('قراءة أحدث 50 من الصندوق الكامل')),
              for (final row in _rows
                  .where((r) => !_unreadOnly || r['status'] == 'unread'))
                Card(
                    child: ListTile(
                        leading: Icon(row['status'] == 'read'
                            ? Icons.mark_email_read_outlined
                            : Icons.notifications_active_outlined),
                        title: Text(row['source'] == 'automatic'
                            ? 'تصعيد آلي'
                            : 'تصعيد يدوي'),
                        onTap: _busy ? null : () => _details(row),
                        subtitle: Text(
                            'معرّف السجل: ${row['incidentId']}\nالموعد: ${_date(row['dueAtMs'])}\nالتصعيد: ${_date(row['createdAtMs'])} • المراجعة ${row['sourceRevision']}'),
                        trailing: row['status'] == 'unread'
                            ? TextButton(
                                onPressed: _busy ? null : () => _read(row),
                                child: const Text('تمت القراءة'))
                            : null)),
              if (!_busy &&
                  _rows
                      .where((r) => !_unreadOnly || r['status'] == 'unread')
                      .isEmpty)
                const HorizonInlineEmpty('لا توجد إشعارات مطابقة ضمن المحمّل.'),
              if (_cursor != null)
                OutlinedButton(
                    onPressed: _busy ? null : () => _load(false),
                    child: const Text('تحميل المزيد')),
            ] else
              const Text('تغير الحساب؛ أعد فتح الصندوق.'),
          ])));
}
