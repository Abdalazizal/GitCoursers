import '../../app/widgets/horizon_surfaces.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Calls a root-console server function and returns its map result.
typedef FoundationCall = Future<Map<String, dynamic>> Function(String name,
    [Map<String, dynamic> data]);

String _when(Object? ms) {
  if (ms is! int) return '—';
  final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

/// Two-person approval for promoting an account to admin.
///
/// One platform root requests (a ticket is issued, valid 30 minutes), a
/// different root approves, and the approver then executes the promotion with
/// the ticket. The server enforces every rule; this panel only drives it.
class AdminApprovalsPanel extends StatefulWidget {
  const AdminApprovalsPanel(
      {super.key,
      required this.call,
      this.selectedUid,
      this.selectedEmail,
      required this.onExecuteTicket});
  final FoundationCall call;
  final String? selectedUid, selectedEmail;

  /// Fills the role form with this ticket and the admin role.
  final void Function(String ticket, String targetUid) onExecuteTicket;

  @override
  State<AdminApprovalsPanel> createState() => _AdminApprovalsPanelState();
}

class _AdminApprovalsPanelState extends State<AdminApprovalsPanel> {
  final _reason = TextEditingController();
  List<Map<String, dynamic>> _queue = [];
  String? _issuedTicket, _error;
  bool _busy = false, _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reason.dispose();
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
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _message(Object e) {
    final text = '$e';
    for (final entry in const {
      'admin_independent_approval_required':
          'لا يعتمد صاحب الطلب طلبه؛ يلزم مدير منصة آخر.',
      'admin_approval_expired_or_used': 'انتهت صلاحية التذكرة أو استُخدمت.',
      'admin_approval_not_found': 'التذكرة غير موجودة.',
      'invalid_approval_reason': 'اكتب سببًا من 12 إلى 500 حرف.',
      'self_role_change_forbidden': 'لا يطلب المدير ترقية حسابه.',
      'foundation_protected_account': 'هذا الحساب محمي.',
      'foundation_root_required': 'هذه العملية لمديري المنصة فقط.',
    }.entries) {
      if (text.contains(entry.key)) return entry.value;
    }
    return 'تعذرت العملية. تحقق من الاتصال والصلاحيات.';
  }

  Future<void> _load() => _run(() async {
        final result = await widget.call('foundationListAdminApprovals');
        if (!mounted) return;
        setState(() {
          _loaded = true;
          _queue = (result['approvals'] as List? ?? const [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        });
      });

  Future<void> _request() async {
    final uid = widget.selectedUid;
    final reason = _reason.text.trim();
    if (uid == null) return;
    if (reason.length < 12 || reason.length > 500) {
      setState(() => _error = 'اكتب سببًا من 12 إلى 500 حرف.');
      return;
    }
    await _run(() async {
      final result = await widget.call('foundationRequestAdminApproval',
          {'uid': uid, 'role': 'admin', 'reason': reason});
      if (!mounted) return;
      setState(() {
        _issuedTicket = result['ticket'] as String?;
        _reason.clear();
      });
    });
    if (_error == null) await _load();
  }

  Future<void> _approve(String ticket) async {
    await _run(() async {
      await widget.call('foundationApproveAdminRole', {'ticket': ticket});
    });
    if (_error == null) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text('اعتماد ترقية المديرين (شخصان)',
                    style: theme.textTheme.titleLarge)),
            IconButton(
                tooltip: 'تحديث قائمة الاعتمادات',
                onPressed: _busy ? null : _load,
                icon: const Icon(Icons.refresh)),
          ]),
          const Text(
              'مدير منصة يطلب، ومدير آخر يعتمد، ثم ينفّذ المعتمِد الترقية خلال 30 دقيقة. الخادم يرفض أي تجاوز لهذه الخطوات.'),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: TextStyle(color: theme.colorScheme.error))),
          const SizedBox(height: 12),
          if (widget.selectedUid != null) ...[
            Text(
                'طلب ترقية ${widget.selectedEmail ?? widget.selectedUid} إلى مدير',
                style: theme.textTheme.titleMedium),
            TextField(
                controller: _reason,
                maxLines: 2,
                maxLength: 500,
                decoration: const InputDecoration(
                    labelText: 'سبب الطلب (يُسجَّل في التدقيق)')),
            FilledButton.icon(
                onPressed: _busy ? null : _request,
                icon: const Icon(Icons.how_to_reg_outlined),
                label: const Text('طلب الاعتماد')),
          ] else
            const Text('اختر حسابًا من القائمة لطلب ترقيته.'),
          if (_issuedTicket != null)
            ListTile(
                leading: const Icon(Icons.confirmation_number_outlined),
                title: SelectableText(_issuedTicket!),
                subtitle: const Text(
                    'أرسل التذكرة إلى مدير منصة آخر ليعتمدها، أو سيجدها في قائمته.'),
                trailing: IconButton(
                    tooltip: 'نسخ التذكرة',
                    icon: const Icon(Icons.copy),
                    onPressed: () => Clipboard.setData(
                        ClipboardData(text: _issuedTicket!)))),
          const Divider(height: 28),
          Text('الطلبات القائمة', style: theme.textTheme.titleMedium),
          if (_loaded && _queue.isEmpty)
            const HorizonInlineEmpty('لا توجد طلبات قائمة.'),
          for (final row in _queue)
            ListTile(
              leading: Icon(row['status'] == 'approved'
                  ? Icons.verified_outlined
                  : Icons.hourglass_top_outlined),
              title: Text(
                  '${row['targetUid']} • ${row['status'] == 'approved' ? 'معتمد' : 'بانتظار الاعتماد'}'),
              subtitle: Text(
                  '${row['reason']}\nالطلب: ${_when(row['createdAtMs'])} • ينتهي: ${_when(row['expiresAtMs'])}'),
              isThreeLine: true,
              trailing: row['canApprove'] == true
                  ? FilledButton.tonal(
                      onPressed:
                          _busy ? null : () => _approve('${row['ticket']}'),
                      child: const Text('اعتماد'))
                  : row['canExecute'] == true
                      ? FilledButton(
                          onPressed: _busy
                              ? null
                              : () => widget.onExecuteTicket(
                                  '${row['ticket']}', '${row['targetUid']}'),
                          child: const Text('تنفيذ الترقية'))
                      : null,
            ),
        ]),
      ),
    );
  }
}

/// Platform-wide settings stored by the server (`foundation_settings`).
class PlatformSettingsPanel extends StatefulWidget {
  const PlatformSettingsPanel({super.key, required this.call});
  final FoundationCall call;
  @override
  State<PlatformSettingsPanel> createState() => _PlatformSettingsPanelState();
}

class _PlatformSettingsPanelState extends State<PlatformSettingsPanel> {
  final _email = TextEditingController();
  final _policy = TextEditingController();
  Map<String, dynamic> _settings = {};
  String? _error, _notice;
  bool _busy = false, _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    _policy.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => _error = '$e'.contains('invalid_setting_value')
            ? 'القيمة غير مقبولة.'
            : 'تعذر حفظ الإعداد أو قراءته. تحقق من الصلاحيات والاتصال.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
        final result = await widget.call('foundationGetSettings');
        if (!mounted) return;
        setState(() {
          _loaded = true;
          _settings =
              Map<String, dynamic>.from(result['settings'] as Map? ?? {});
          _email.text = '${_settings['supportEmail'] ?? ''}';
          _policy.text = '${_settings['privacyPolicyVersion'] ?? ''}';
        });
      });

  Future<void> _save(String key, Object value) async {
    final issue = PlatformSettingsPanelValidation.check(key, value);
    if (issue != null) {
      setState(() => _error = issue);
      return;
    }
    await _run(() async {
      await widget.call('foundationSetSetting', {'key': key, 'value': value});
      if (!mounted) return;
      setState(() {
        _settings[key] = value;
        _notice = 'حُفظ الإعداد وسُجّل في التدقيق.';
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('إعدادات المنصة', style: theme.textTheme.titleLarge),
          const Text('تطبق على المنصة كلها، وكل تغيير يُسجَّل في التدقيق.'),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          if (_notice != null) Text(_notice!),
          if (_loaded) ...[
            SwitchListTile(
                title: const Text('إتاحة التسجيل'),
                subtitle: const Text('السماح بإنشاء حسابات جديدة'),
                value: _settings['registrationEnabled'] == true,
                onChanged:
                    _busy ? null : (v) => _save('registrationEnabled', v)),
            SwitchListTile(
                title: const Text('وضع الصيانة'),
                subtitle: const Text('إعلام المستخدمين بأن المنصة تحت الصيانة'),
                value: _settings['maintenanceMode'] == true,
                onChanged: _busy ? null : (v) => _save('maintenanceMode', v)),
            Row(children: [
              Expanded(
                  child: TextField(
                      inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration:
                          const InputDecoration(labelText: 'بريد الدعم'))),
              TextButton(
                  onPressed: _busy
                      ? null
                      : () => _save('supportEmail', _email.text.trim()),
                  child: const Text('حفظ')),
            ]),
            Row(children: [
              Expanded(
                  child: TextField(
                      inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                      controller: _policy,
                      decoration: const InputDecoration(
                          labelText: 'إصدار سياسة الخصوصية'))),
              TextButton(
                  onPressed: _busy
                      ? null
                      : () =>
                          _save('privacyPolicyVersion', _policy.text.trim()),
                  child: const Text('حفظ')),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Client-side checks mirroring `validateSetting` on the server (which stays
/// authoritative): strings up to 160 characters, a well-formed support email.
abstract final class PlatformSettingsPanelValidation {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static String? check(String key, Object value) {
    if (value is String) {
      if (value.length > 160) return 'الحد 160 حرفًا';
      if (key == 'supportEmail' &&
          value.isNotEmpty &&
          !_emailPattern.hasMatch(value)) {
        return 'بريد غير صالح';
      }
    }
    return null;
  }
}
