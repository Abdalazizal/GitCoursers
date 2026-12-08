import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../core/security/session_bound_callable.dart';

/// Calls `academyPrivateMessages` with an action; replaceable in tests.
typedef MessagesCall = Future<Map<String, dynamic>> Function(
    Map<String, dynamic> data);

const _messages = {
  'message_students_not_allowed':
      'الرسائل الخاصة بين الطلاب غير متاحة؛ تواصلوا في نقاش الدرس.',
  'message_recipient_unavailable': 'لا يوجد حساب موثق بهذا البريد في مؤسستك.',
  'message_rate_limited': 'بلغت حد الرسائل لهذه الساعة. حاول لاحقًا.',
  'invalid_message_text': 'الرسالة نص فقط حتى 2000 حرف، دون روابط أو وسوم.',
  'invalid_message_reason': 'اكتب سببًا من 8 أحرف على الأقل دون روابط.',
  'message_already_reported': 'سبق أن أبلغت عن هذه الرسالة.',
  'message_own_report': 'لا يمكن الإبلاغ عن رسالتك.',
  'permission_denied': 'هذه العملية غير متاحة لحسابك.',
};

String explainMessagesError(Object e) {
  final text = e is FirebaseFunctionsException ? '${e.message}' : '$e';
  for (final entry in _messages.entries) {
    if (text.contains(entry.key)) return entry.value;
  }
  return 'تعذرت العملية. تحقق من الاتصال.';
}

MessagesCall _cloudCall() => (data) async {
      final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('academyPrivateMessages')
          .call(data);
      return Map<String, dynamic>.from(result.data as Map);
    };

String _time(Object? ms) {
  if (ms is! int) return '';
  final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

Future<String?> _askReason(BuildContext context, String title) =>
    showDialog<String>(
        context: context, builder: (_) => _ReasonDialog(title: title));

/// Owns its controller, so it is disposed with the dialog, after the closing
/// animation, never while the text field is still on screen.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title});
  final String title;
  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.title),
          content: TextField(
              controller: _controller,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'السبب')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () =>
                    Navigator.pop(context, _controller.text.trim()),
                child: const Text('إرسال')),
          ]);
}

class _ComposeDialog extends StatefulWidget {
  const _ComposeDialog();
  @override
  State<_ComposeDialog> createState() => _ComposeDialogState();
}

class _ComposeDialogState extends State<_ComposeDialog> {
  final _email = TextEditingController(), _text = TextEditingController();
  @override
  void dispose() {
    _email.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('رسالة جديدة'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'بريد المعلم أو المسؤول في مؤسستك')),
            TextField(
                controller: _text,
                maxLines: 4,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: 'الرسالة')),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(
                    context, (_email.text.trim(), _text.text.trim())),
                child: const Text('إرسال')),
          ]);
}

/// Private messages between a student and staff of one institution.
class PrivateMessagesScreen extends StatefulWidget {
  const PrivateMessagesScreen(
      {super.key, required this.institutionId, this.caller});
  final String institutionId;
  final MessagesCall? caller;
  @override
  State<PrivateMessagesScreen> createState() => _PrivateMessagesScreenState();
}

class _PrivateMessagesScreenState extends State<PrivateMessagesScreen> {
  late final MessagesCall _call = widget.caller ?? _cloudCall();
  List<Map<String, dynamic>> _items = [];
  String? _error;
  bool _busy = false, _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _do(Map<String, dynamic> data) =>
      _call({'institutionId': widget.institutionId, ...data});

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await _do({'action': 'inbox'});
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _items = (r['items'] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = explainMessagesError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _compose() async {
    final input = await showDialog<(String, String)>(
        context: context, builder: (_) => const _ComposeDialog());
    if (input == null || !mounted) return;
    try {
      final r =
          await _do({'action': 'send', 'toEmail': input.$1, 'text': input.$2});
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      final row = _items
          .where((i) => i['conversationId'] == r['conversationId'])
          .firstOrNull;
      if (row != null) await _openThread(row);
    } catch (e) {
      if (mounted) setState(() => _error = explainMessagesError(e));
    }
  }

  Future<void> _openThread(Map<String, dynamic> row) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _ThreadScreen(call: _do, row: row)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('الرسائل'), actions: [
        IconButton(
            tooltip: 'بلاغات الرسائل (للمسؤول)',
            icon: const Icon(Icons.flag_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => _ReportsScreen(call: _do)))),
        IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: _busy ? null : _load),
      ]),
      floatingActionButton: autoHideFab(FloatingActionButton.extended(
          onPressed: _busy ? null : _compose,
          icon: const Icon(Icons.edit_outlined),
          label: const Text('رسالة جديدة'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const Text(
            'رسائل خاصة بينك وبين معلمي مؤسستك ومسؤوليها. نص فقط بلا روابط، ويمكن الإبلاغ عن أي رسالة.'),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        if (_loaded && _items.isEmpty)
          const HorizonEmptyState(
              icon: Icons.forum_outlined,
              title: 'لا توجد محادثات بعد',
              body:
                  'ابدأ محادثة مع معلم أو زميل في مؤسستك من زر «رسالة جديدة».'),
        for (final row in _items)
          ListTile(
            leading: Badge(
                isLabelVisible: (row['unread'] as int? ?? 0) > 0,
                label: Text('${row['unread']}'),
                child: const Icon(Icons.mail_outline)),
            title: Text('${row['otherLabel']}'),
            subtitle: Text(
                '${row['lastFromSelf'] == true ? 'أنت: ' : ''}${row['lastText']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            trailing: Text(_time(row['lastAtMs'])),
            onTap: () => _openThread(row),
          ),
      ]),
    );
  }
}

class _ThreadScreen extends StatefulWidget {
  const _ThreadScreen({required this.call, required this.row});
  final MessagesCall call;
  final Map<String, dynamic> row;
  @override
  State<_ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends State<_ThreadScreen> {
  final _text = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  String? _error;
  bool _busy = false;

  String get _id => '${widget.row['conversationId']}';
  String get _other => '${widget.row['otherUid']}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = explainMessagesError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
        final r = await widget.call({'action': 'read', 'conversationId': _id});
        if (!mounted) return;
        setState(() => _items = (r['items'] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList());
      });

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    await _run(() async {
      await widget.call({'action': 'send', 'toUid': _other, 'text': text});
      _text.clear();
    });
    if (_error == null) await _load();
  }

  Future<void> _report(Map<String, dynamic> m) async {
    final reason = await _askReason(context, 'الإبلاغ عن الرسالة');
    if (reason == null || !mounted) return;
    await _run(() async {
      await widget.call({
        'action': 'report',
        'conversationId': _id,
        'seq': m['seq'],
        'reason': reason
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('وصل البلاغ إلى مسؤول المؤسسة للمراجعة.')));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AcademyAppBar(title: Text('${widget.row['otherLabel']}')),
      body: Column(children: [
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_error!, style: TextStyle(color: scheme.error))),
        Expanded(
            child: ListView(padding: const EdgeInsets.all(12), children: [
          for (final m in _items)
            Align(
              alignment: m['fromUid'] == _other
                  ? AlignmentDirectional.centerEnd
                  : AlignmentDirectional.centerStart,
              child: GestureDetector(
                onLongPress: m['fromUid'] == _other ? () => _report(m) : null,
                child: Card(
                  color: m['fromUid'] == _other
                      ? scheme.surfaceContainerHigh
                      : scheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${m['text']}'),
                          Text(_time(m['createdAtMs']),
                              style: Theme.of(context).textTheme.labelSmall),
                        ]),
                  ),
                ),
              ),
            ),
          if (_items.any((m) => m['fromUid'] == _other))
            const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('اضغط مطولًا على رسالة للإبلاغ عنها.',
                    textAlign: TextAlign.center)),
        ])),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                  child: TextField(
                      controller: _text,
                      maxLength: 2000,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                          labelText: 'اكتب ردك', counterText: ''))),
              IconButton(
                  tooltip: 'إرسال',
                  onPressed: _busy ? null : _send,
                  icon: const Icon(Icons.send)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Admin queue of reported messages: confirm (hides the message) or dismiss.
class _ReportsScreen extends StatefulWidget {
  const _ReportsScreen({required this.call});
  final MessagesCall call;
  @override
  State<_ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<_ReportsScreen> {
  List<Map<String, dynamic>> _items = [];
  String? _error;
  bool _busy = false, _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.call({'action': 'reports'});
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _items = (r['items'] as List? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = explainMessagesError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(Map<String, dynamic> row, String decision) async {
    final reason = await _askReason(context,
        decision == 'confirm' ? 'تأكيد البلاغ وإخفاء الرسالة' : 'رفض البلاغ');
    if (reason == null || !mounted) return;
    try {
      await widget.call({
        'action': 'resolveReport',
        'reportId': row['reportId'],
        'decision': decision,
        'reason': reason
      });
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = explainMessagesError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AcademyAppBar(title: const Text('بلاغات الرسائل')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (_loaded && _items.isEmpty)
            const HorizonEmptyState(
                icon: Icons.verified_user_outlined,
                title: 'لا توجد بلاغات مفتوحة',
                body: 'تظهر هنا البلاغات عن الرسائل حين يرسلها المستخدمون.'),
          for (final row in _items)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${row['text']}'),
                      const SizedBox(height: 4),
                      Text(
                          'السبب: ${row['reason']} • ${_time(row['createdAtMs'])}'),
                      HorizonFlow(spacing: 8, children: [
                        FilledButton.tonal(
                            onPressed: () => _decide(row, 'confirm'),
                            child: const Text('تأكيد وإخفاء')),
                        TextButton(
                            onPressed: () => _decide(row, 'dismiss'),
                            child: const Text('رفض البلاغ')),
                      ]),
                    ]),
              ),
            ),
        ]),
      );
}
