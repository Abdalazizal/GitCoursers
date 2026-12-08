import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_operations_console.dart';
import 'foundation_my_security_screen.dart';
import 'foundation_platform_panels.dart';

/// Root console: client controls are advisory; every mutation is authorized server-side.
class FoundationAdminScreen extends StatelessWidget {
  const FoundationAdminScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مركز قيادة الهوية والأمان',
      builder: (_) => _FoundationAdminScreenBody());
}

class _FoundationAdminScreenBody extends StatefulWidget {
  const _FoundationAdminScreenBody();

  @override
  State<_FoundationAdminScreenBody> createState() =>
      _FoundationAdminScreenState();
}

class _FoundationAdminScreenState extends State<_FoundationAdminScreenBody> {
  final _functions = FirebaseFunctions.instanceFor(region: 'us-central1');
  final _search = TextEditingController();
  final _ticket = TextEditingController();
  final _reason = TextEditingController();
  String? _selectedUid;
  String _selectedEmail = '';
  String _role = 'student';
  String _filter = 'all';
  String? _pageToken;
  String? _error;
  bool _busy = false;
  bool _hasMore = false;
  Map<String, dynamic> _counts = {};
  bool _countsPartial = false;
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _events = [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    _ticket.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(String name,
      [Map<String, dynamic> data = const {}]) async {
    final response = await _functions.sessionCallable(name).call(data);
    return Map<String, dynamic>.from(response.data as Map);
  }

  List<Map<String, dynamic>> _rows(Object? value) =>
      (value as List? ?? const [])
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();

  Future<void> _execute(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'تعذرت العملية (${e.code}). راجع الصلاحيات أو البيانات.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر الاتصال بالخدمة. حاول مجددًا.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() => _execute(() async {
        final result = await Future.wait([
          _call('foundationListUsers', {'limit': 50}),
          _call('foundationAuditPage', {'limit': 30}),
          _call('foundationDashboardSummary'),
        ]);
        if (!mounted) return;
        setState(() {
          _users = _rows(result[0]['users']);
          _pageToken = result[0]['nextPageToken'] as String?;
          _hasMore = _pageToken != null;
          _events = _rows(result[1]['events']);
          _counts =
              Map<String, dynamic>.from(result[2]['counts'] as Map? ?? {});
          _countsPartial = result[2]['partial'] == true;
        });
      });

  Future<void> _nextPage() => _execute(() async {
        if (_pageToken == null) return;
        final result = await _call(
            'foundationListUsers', {'limit': 50, 'pageToken': _pageToken});
        if (!mounted) return;
        setState(() {
          final known = _users.map((e) => e['uid']).toSet();
          _users
              .addAll(_rows(result['users']).where((e) => known.add(e['uid'])));
          _pageToken = result['nextPageToken'] as String?;
          _hasMore = _pageToken != null;
        });
      });

  Future<void> _findExactUser() => _execute(() async {
        final value = _search.text.trim();
        if (value.isEmpty) throw StateError('أدخل بريدًا أو UID');
        final result = await _call('foundationFindUser',
            value.contains('@') ? {'email': value} : {'uid': value});
        if (!mounted) return;
        if (result['found'] != true) {
          setState(() => _error = 'لم يُعثر على حساب مطابق تمامًا.');
          return;
        }
        final user = Map<String, dynamic>.from(result['user'] as Map);
        setState(() {
          _users.removeWhere((row) => row['uid'] == user['uid']);
          _users.insert(0, user);
          _search.clear();
          _filter = 'all';
        });
        _select(user);
      });

  Future<bool> _confirm(String title, String detail) async =>
      await showDialog<bool>(
          context: context,
          builder: (context) =>
              AlertDialog(title: Text(title), content: Text(detail), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('تأكيد')),
              ])) ??
      false;

  Future<void> _changeRole() async {
    final uid = _selectedUid;
    if (uid == null) return;
    if (!await _confirm('تغيير صلاحيات الحساب',
        'سيتم تعيين الدور «$_role» للحساب $_selectedEmail. يجب أن يكون الاعتماد صالحًا عند ترقية مدير.')) {
      return;
    }
    await _execute(() async {
      await _call('foundationSetRole',
          {'uid': uid, 'role': _role, 'approvalTicket': _ticket.text.trim()});
    });
    if (mounted && _error == null) await _refresh();
  }

  Future<void> _setDisabled(bool disabled) async {
    final uid = _selectedUid;
    if (uid == null) return;
    if (!await _confirm(disabled ? 'تعطيل الحساب' : 'تفعيل الحساب',
        'هل تريد ${disabled ? 'تعطيل' : 'تفعيل'} حساب $_selectedEmail؟ قد تتأثر جلساته الحالية.')) {
      return;
    }
    await _execute(() async => _call(
            'foundationSetAccountDisabled', {'uid': uid, 'disabled': disabled})
        .then((_) {}));
    if (mounted && _error == null) await _refresh();
  }

  Future<void> _revokeSessions() async {
    final uid = _selectedUid;
    if (uid == null) return;
    if (!await _confirm('إبطال جلسات الدخول',
        'سيتم إبطال رموز تحديث الدخول للحساب $_selectedEmail. قد تظل رموز الوصول الحالية صالحة حتى انتهاء مدتها.')) {
      return;
    }
    await _execute(() async =>
        _call('foundationRevokeUserSessions', {'uid': uid}).then((_) {}));
    if (mounted && _error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إرسال طلب إبطال رموز التحديث')));
    }
  }

  void _select(Map<String, dynamic> user) {
    setState(() {
      _selectedUid = '${user['uid']}';
      _selectedEmail = '${user['email'] ?? user['uid']}';
      final role = '${user['role'] ?? 'student'}';
      _role = ['student', 'teacher', 'admin'].contains(role) ? role : 'student';
      _ticket.clear();
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Builder(builder: (context) {
        final query = _search.text.trim().toLowerCase();
        final filtered = _users.where((user) {
          final role = '${user['role'] ?? 'student'}';
          final matchesRole = _filter == 'all' ||
              _filter == role ||
              (_filter == 'disabled' && user['disabled'] == true) ||
              (_filter == 'unverified' && user['emailVerified'] != true);
          return matchesRole &&
              (query.isEmpty ||
                  '${user['email'] ?? ''} ${user['uid'] ?? ''}'
                      .toLowerCase()
                      .contains(query));
        }).toList();
        return Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              appBar: AcademyAppBar(
                  title: const Text('مركز قيادة الهوية والأمان'),
                  actions: [
                    IconButton(
                        tooltip: 'العمليات المؤسسية',
                        icon: const Icon(Icons.dashboard_customize),
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    const FoundationOperationsConsole()))),
                    IconButton(
                        tooltip: 'أمان حسابي',
                        icon: const Icon(Icons.shield_outlined),
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    const FoundationMySecurityScreen()))),
                    IconButton(
                        tooltip: 'تحديث',
                        icon: const Icon(Icons.refresh),
                        onPressed: _busy ? null : _refresh),
                  ]),
              body: Column(children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  MaterialBanner(content: Text(_error!), actions: [
                    TextButton(
                        onPressed: () => setState(() => _error = null),
                        child: const Text('إغلاق'))
                  ]),
                Expanded(
                    child: LayoutBuilder(
                        builder: (context, constraints) => ListView(
                                padding: EdgeInsets.all(
                                    constraints.maxWidth < 600 ? 12 : 24),
                                children: [
                                  Text('لوحة التحكم المؤسسية',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall),
                                  const SizedBox(height: 6),
                                  Text(
                                      _countsPartial
                                          ? 'المؤشرات جزئية: تجاوز عدد الحسابات حد المسح الآمن، وليست إجمالي النظام'
                                          : 'مؤشرات الحسابات المسجلة',
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant)),
                                  const SizedBox(height: 12),
                                  Wrap(spacing: 10, runSpacing: 10, children: [
                                    SizedBox(
                                        width: 185,
                                        child: FoundationMetric(
                                            title: 'الطلاب',
                                            value:
                                                '${_counts['student'] ?? '—'}',
                                            icon: Icons.school)),
                                    SizedBox(
                                        width: 185,
                                        child: FoundationMetric(
                                            title: 'المعلمون',
                                            value:
                                                '${_counts['teacher'] ?? '—'}',
                                            icon: Icons.cast_for_education)),
                                    SizedBox(
                                        width: 185,
                                        child: FoundationMetric(
                                            title: 'المديرون',
                                            value: '${_counts['admin'] ?? '—'}',
                                            icon: Icons.admin_panel_settings)),
                                    SizedBox(
                                        width: 185,
                                        child: FoundationMetric(
                                            title: 'الحسابات المعطلة',
                                            value:
                                                '${_counts['disabled'] ?? '—'}',
                                            icon: Icons.block,
                                            warning: true)),
                                    SizedBox(
                                        width: 185,
                                        child: FoundationMetric(
                                            title: 'بريد غير مؤكد',
                                            value:
                                                '${_counts['unverified'] ?? '—'}',
                                            icon: Icons.mark_email_unread,
                                            warning: true)),
                                  ]),
                                  const SizedBox(height: 20),
                                  Card(
                                      child: Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text('إدارة المستخدمين',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleLarge),
                                                const SizedBox(height: 12),
                                                TextField(
                                                    inputFormatters: [
                                                      LengthLimitingTextInputFormatter(
                                                          TextLimits.short)
                                                    ],
                                                    controller: _search,
                                                    onChanged: (_) =>
                                                        setState(() {}),
                                                    decoration:
                                                        const InputDecoration(
                                                            prefixIcon: Icon(
                                                                Icons.search),
                                                            labelText:
                                                                'بحث محلي أو أدخل بريدًا/UID للبحث الشامل المطابق')),
                                                const SizedBox(height: 8),
                                                Align(
                                                    alignment:
                                                        Alignment.centerRight,
                                                    child: OutlinedButton.icon(
                                                        onPressed: _busy
                                                            ? null
                                                            : _findExactUser,
                                                        icon: const Icon(Icons
                                                            .manage_search),
                                                        label: const Text(
                                                            'بحث مطابق في جميع حسابات النظام'))),
                                                const SizedBox(height: 8),
                                                AcademyDropdownFormField<
                                                        String>(
                                                    isExpanded: true,
                                                    initialValue: _filter,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'تصفية الحسابات المحملة'),
                                                    items: const [
                                                      DropdownMenuItem(
                                                          value: 'all',
                                                          child:
                                                              Text('الجميع')),
                                                      DropdownMenuItem(
                                                          value: 'student',
                                                          child:
                                                              Text('الطلاب')),
                                                      DropdownMenuItem(
                                                          value: 'teacher',
                                                          child:
                                                              Text('المعلمون')),
                                                      DropdownMenuItem(
                                                          value: 'admin',
                                                          child:
                                                              Text('المديرون')),
                                                      DropdownMenuItem(
                                                          value: 'disabled',
                                                          child:
                                                              Text('المعطلون')),
                                                      DropdownMenuItem(
                                                          value: 'unverified',
                                                          child: Text(
                                                              'بريد غير مؤكد')),
                                                    ],
                                                    onChanged: (value) =>
                                                        setState(() => _filter =
                                                            value ?? 'all')),
                                                const SizedBox(height: 8),
                                                Text(
                                                    'عرض ${filtered.length} من ${_users.length} حسابًا محملًا. البحث والتصفية محليان حتى تحميل بقية الصفحات.',
                                                    style: TextStyle(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .onSurfaceVariant)),
                                                ...filtered.map((user) => ListTile(
                                                    selected: _selectedUid ==
                                                        user['uid'],
                                                    selectedTileColor:
                                                        Theme.of(context)
                                                            .colorScheme
                                                            .primary
                                                            .withValues(
                                                                alpha: .12),
                                                    leading: Icon(
                                                        user['disabled'] == true
                                                            ? Icons.person_off
                                                            : Icons
                                                                .person_outline),
                                                    title: Text(
                                                        '${user['email'] ?? user['uid']}'),
                                                    subtitle: Text(
                                                        '${user['role'] ?? 'student'} • ${user['emailVerified'] == true ? 'بريد مؤكد' : 'بريد غير مؤكد'}'),
                                                    trailing: const Icon(
                                                        Icons.chevron_left),
                                                    onTap: () =>
                                                        _select(user))),
                                                if (_hasMore)
                                                  Center(
                                                      child: OutlinedButton.icon(
                                                          onPressed: _busy
                                                              ? null
                                                              : _nextPage,
                                                          icon: const Icon(Icons
                                                              .expand_more),
                                                          label: const Text(
                                                              'تحميل 50 حسابًا إضافيًا'))),
                                              ]))),
                                  if (_selectedUid != null)
                                    Card(
                                        child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text('إجراءات الحساب المحدد',
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .titleLarge),
                                                  const SizedBox(height: 8),
                                                  SelectableText(
                                                      _selectedEmail),
                                                  SelectableText(_selectedUid!,
                                                      style: TextStyle(
                                                          color: Theme.of(
                                                                  context)
                                                              .colorScheme
                                                              .onSurfaceVariant)),
                                                  const SizedBox(height: 12),
                                                  AcademyDropdownFormField<
                                                          String>(
                                                      isExpanded: true,
                                                      initialValue: _role,
                                                      decoration:
                                                          const InputDecoration(
                                                              labelText:
                                                                  'الدور الجديد'),
                                                      items: const [
                                                        DropdownMenuItem(
                                                            value: 'student',
                                                            child:
                                                                Text('طالب')),
                                                        DropdownMenuItem(
                                                            value: 'teacher',
                                                            child:
                                                                Text('معلم')),
                                                        DropdownMenuItem(
                                                            value: 'admin',
                                                            child:
                                                                Text('مدير')),
                                                      ],
                                                      onChanged: (value) =>
                                                          setState(() => _role =
                                                              value ??
                                                                  'student')),
                                                  if (_role == 'admin')
                                                    Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(top: 10),
                                                        child: TextField(
                                                            inputFormatters: [
                                                              LengthLimitingTextInputFormatter(
                                                                  TextLimits
                                                                      .short)
                                                            ],
                                                            controller: _ticket,
                                                            decoration:
                                                                const InputDecoration(
                                                                    labelText:
                                                                        'تذكرة الموافقة المستقلة المطلوبة لترقية المدير'))),
                                                  const SizedBox(height: 12),
                                                  HorizonFlow(
                                                      spacing: 8,
                                                      runSpacing: 8,
                                                      children: [
                                                        FilledButton.icon(
                                                            onPressed: _busy
                                                                ? null
                                                                : _changeRole,
                                                            icon: const Icon(Icons
                                                                .manage_accounts),
                                                            label: const Text(
                                                                'حفظ الدور')),
                                                        OutlinedButton.icon(
                                                            onPressed: _busy
                                                                ? null
                                                                : () =>
                                                                    _setDisabled(
                                                                        true),
                                                            icon: const Icon(
                                                                Icons.block),
                                                            label: const Text(
                                                                'تعطيل')),
                                                        OutlinedButton.icon(
                                                            onPressed: _busy
                                                                ? null
                                                                : () =>
                                                                    _setDisabled(
                                                                        false),
                                                            icon: const Icon(Icons
                                                                .check_circle_outline),
                                                            label: const Text(
                                                                'تفعيل')),
                                                        OutlinedButton.icon(
                                                            onPressed: _busy
                                                                ? null
                                                                : _revokeSessions,
                                                            icon: const Icon(Icons
                                                                .phonelink_erase),
                                                            label: const Text(
                                                                'إبطال الجلسات')),
                                                      ]),
                                                ]))),
                                  const SizedBox(height: 20),
                                  AdminApprovalsPanel(
                                      call: _call,
                                      selectedUid: _selectedUid,
                                      selectedEmail: _selectedEmail,
                                      onExecuteTicket: (ticket, uid) {
                                        final user = _users
                                            .where((u) => u['uid'] == uid)
                                            .firstOrNull;
                                        _select(user ?? {'uid': uid});
                                        setState(() {
                                          _role = 'admin';
                                          _ticket.text = ticket;
                                        });
                                      }),
                                  const SizedBox(height: 12),
                                  PlatformSettingsPanel(call: _call),
                                  const SizedBox(height: 20),
                                  Text('أحدث أحداث التدقيق',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge),
                                  ..._events.map((event) => Card(
                                      child: ListTile(
                                          leading: const Icon(Icons.history),
                                          title: Text(
                                              '${event['action'] ?? 'عملية'}'),
                                          subtitle: Text(
                                              '${event['target'] ?? ''} • ${event['actor'] ?? ''}')))),
                                ]))),
              ]),
            ));
      }));
}
