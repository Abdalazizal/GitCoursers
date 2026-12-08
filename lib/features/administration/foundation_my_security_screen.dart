import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/cloud_required.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_identity_screen.dart';

/// Authenticated account security controls. Server authorizes every request.
class FoundationMySecurityScreen extends StatelessWidget {
  const FoundationMySecurityScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'أمان حسابي وخصوصيتي',
      builder: (_) => _FoundationMySecurityScreenBody());
}

class _FoundationMySecurityScreenBody extends StatefulWidget {
  const _FoundationMySecurityScreenBody();

  @override
  State<_FoundationMySecurityScreenBody> createState() =>
      _FoundationMySecurityScreenState();
}

class _FoundationMySecurityScreenState
    extends State<_FoundationMySecurityScreenBody> {
  final _functions = FirebaseFunctions.instanceFor(region: 'us-central1');
  bool _loading = true,
      _saving = false,
      _analytics = false,
      _discoverable = false;
  String? _error, _lastSignIn;
  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    final result = await _functions.sessionCallable(name).call(data);
    return Map<String, dynamic>.from(result.data as Map);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await _call('foundationGetMySecurity', {});
      final preferences =
          Map<String, dynamic>.from(result['preferences'] as Map);
      if (mounted) {
        setState(() {
          _analytics = preferences['productAnalytics'] == true;
          _discoverable = preferences['profileDiscoverable'] == true;
          _lastSignIn = result['lastSignInAt']?.toString();
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل إعدادات الحساب');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _call('foundationReviseMyConsent', {
        'productAnalytics': _analytics,
        'profileDiscoverable': _discoverable,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حفظ تفضيلات الخصوصية')));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'لم يتم حفظ الإعدادات');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _revoke() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('إنهاء الجلسات'),
              content: const Text(
                  'سيتم إبطال رموز تحديث تسجيل الدخول. قد تظل رموز الوصول الحالية صالحة حتى انتهاء مدتها.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('تأكيد'))
              ],
            ));
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await _call('foundationRevokeMySessions', {});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم إبطال رموز تحديث الجلسات')));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر إبطال الجلسات');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _privacyRequest() async {
    String kind = 'access';
    final note = TextEditingController();
    final submitted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => DiscardChangesGuard(
            controllers: [note],
            child: StatefulBuilder(
              builder: (dialogContext, setDialogState) => AlertDialog(
                title: const Text('طلب متعلق ببياناتي'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AcademyDropdownFormField<String>(
                      isExpanded: true,
                      initialValue: kind,
                      decoration: const InputDecoration(labelText: 'نوع الطلب'),
                      items: const [
                        DropdownMenuItem(
                            value: 'access',
                            child: Text('الاطلاع على البيانات')),
                        DropdownMenuItem(
                            value: 'correction', child: Text('تصحيح البيانات')),
                        DropdownMenuItem(
                            value: 'deletion', child: Text('طلب حذف البيانات')),
                        DropdownMenuItem(
                            value: 'restriction',
                            child: Text('تقييد معالجة البيانات')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => kind = v);
                      }),
                  TextField(
                      controller: note,
                      maxLength: 1000,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          labelText: 'تفاصيل الطلب (اختياري)')),
                  const Text(
                      'إرسال طلب الحذف لا يحذف البيانات تلقائيًا؛ يخضع الطلب للمراجعة.'),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('إرسال'))
                ],
              ),
            )));
    final details = note.text;
    note.dispose();
    if (submitted != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await _call(
          'foundationSubmitPrivacyRequest', {'kind': kind, 'note': details});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم تسجيل الطلب للمراجعة')));
      }
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'تعذر تسجيل الطلب أو يوجد طلب نشط من النوع نفسه');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showPrivacyRequests() async {
    try {
      final response =
          await _call('foundationListMyPrivacyRequests', {'limit': 20});
      if (!mounted) return;
      final requests = (response['requests'] as List? ?? []).cast<dynamic>();
      await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                title: const Text('طلبات الخصوصية'),
                content: SizedBox(
                    width: 450,
                    child: requests.isEmpty
                        ? const HorizonInlineEmpty('لا توجد طلبات مسجلة')
                        : ListView(
                            shrinkWrap: true,
                            children: requests.map((item) {
                              final entry =
                                  Map<String, dynamic>.from(item as Map);
                              return ListTile(
                                  title: Text(entry['kind']?.toString() ?? ''),
                                  subtitle: Text(
                                      'الحالة: ${entry['status'] ?? ''}\n${entry['decisionReason'] ?? ''}'));
                            }).toList())),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('إغلاق'))
                ],
              ));
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر عرض طلبات الخصوصية');
    }
  }

  Future<void> _showSecurityHistory() async {
    try {
      final response = await _call('foundationMySecurityEvents', {'limit': 30});
      if (!mounted) return;
      final events = (response['events'] as List? ?? []).cast<dynamic>();
      await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                title: const Text('سجل تغييرات الموافقات'),
                content: SizedBox(
                    width: 480,
                    child: events.isEmpty
                        ? const HorizonInlineEmpty(
                            'لا توجد تغييرات مسجلة حتى الآن')
                        : ListView(
                            shrinkWrap: true,
                            children: events.map((item) {
                              final event =
                                  Map<String, dynamic>.from(item as Map);
                              final keys = (event['changedKeys'] as List? ?? [])
                                  .join('، ');
                              return ListTile(
                                leading: const Icon(Icons.history),
                                title: Text(keys.isEmpty
                                    ? 'تغيير إعدادات الأمان'
                                    : keys),
                                subtitle: Text(event['createdAt']?.toString() ??
                                    'التاريخ غير متاح'),
                              );
                            }).toList())),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('إغلاق'))
                ],
              ));
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر عرض سجل تغييرات الخصوصية');
    }
  }

  Future<void> _showAccountSummary() async {
    try {
      final response = await _call('foundationExportMyAccountSummary', {});
      if (!mounted) return;
      final account = Map<String, dynamic>.from(response['account'] as Map);
      await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
                title: const Text('ملخص بيانات حسابي'),
                content: SizedBox(
                    width: 460,
                    child: SingleChildScrollView(
                        child: SelectableText(
                            'المعرف: ${account['uid']}\nالبريد: ${account['email'] ?? 'غير متاح'}\n'
                            'البريد موثق: ${account['emailVerified'] == true ? 'نعم' : 'لا'}\n'
                            'تاريخ الإنشاء: ${account['createdAt'] ?? 'غير متاح'}\n'
                            'آخر دخول: ${account['lastSignInAt'] ?? 'غير متاح'}\n\n'
                            'هذا ملخص الهوية والموافقات فقط، وليس تصديرًا كاملًا لبيانات الأكاديمية.'))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('إغلاق'))
                ],
              ));
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر جلب ملخص الحساب');
    }
  }

  Future<void> _showAccountAudit() async {
    final events = <Map<String, dynamic>>[];
    String? cursor;
    bool more = true, loading = false;
    Future<void> load(StateSetter refresh, BuildContext dialogContext) async {
      if (loading || !more) return;
      refresh(() => loading = true);
      try {
        final response = await _call('foundationMyAccountAudit', {
          'limit': 25,
          if (cursor != null) 'cursor': cursor,
        });
        events.addAll((response['events'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)));
        cursor = response['nextCursor']?.toString();
        more = cursor != null;
      } catch (_) {
        more = false;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تعذر تحميل سجل الحساب')));
        }
      } finally {
        if (dialogContext.mounted) refresh(() => loading = false);
      }
    }

    if (!mounted) return;
    await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
              builder: (dialogContext, refresh) {
                if (events.isEmpty && !loading && more) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (dialogContext.mounted) load(refresh, dialogContext);
                  });
                }
                return AlertDialog(
                    title: const Text('سجل العمليات المتعلقة بحسابي'),
                    content: SizedBox(
                        width: 480,
                        height: 400,
                        child: ListView(children: [
                          ...events.map((e) => ListTile(
                              leading: const Icon(Icons.history),
                              title: Text(e['action']?.toString() ?? 'عملية'),
                              subtitle: Text(e['createdAt']?.toString() ??
                                  'التاريخ غير متاح'))),
                          if (loading)
                            const Center(child: CircularProgressIndicator()),
                          if (!loading && more)
                            TextButton(
                                onPressed: () => load(refresh, dialogContext),
                                child: const Text('تحميل المزيد')),
                          if (!loading && !more && events.isEmpty)
                            const HorizonInlineEmpty('لا توجد عمليات مسجلة'),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('إغلاق'))
                    ]);
              },
            ));
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AcademyAppBar(title: const Text('أمان حسابي وخصوصيتي')),
            body: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (_error != null)
                      Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ListTile(
                        title: const Text('آخر تسجيل دخول'),
                        subtitle: Text(_lastSignIn ?? 'غير متاح')),
                    const SwitchListTile(
                        value: true,
                        onChanged: null,
                        title: Text('تنبيهات أمان الحساب'),
                        subtitle: Text('إلزامية للحفاظ على حماية الحساب')),
                    SwitchListTile(
                        value: _analytics,
                        onChanged: _saving
                            ? null
                            : (v) => setState(() => _analytics = v),
                        title: const Text('السماح بتحليلات استخدام المنتج')),
                    SwitchListTile(
                        value: _discoverable,
                        onChanged: _saving
                            ? null
                            : (v) => setState(() => _discoverable = v),
                        title: const Text('إظهار ملفي في البحث الداخلي')),
                    FilledButton(
                        onPressed: _saving ? null : _save,
                        child: const Text('حفظ إعدادات الخصوصية')),
                    TextButton.icon(
                        onPressed: _saving ? null : _showSecurityHistory,
                        icon: const Icon(Icons.history),
                        label: const Text('سجل تغييرات الموافقات')),
                    TextButton.icon(
                        onPressed: _saving ? null : _showAccountSummary,
                        icon: const Icon(Icons.account_box_outlined),
                        label: const Text('عرض ملخص بيانات حسابي')),
                    TextButton.icon(
                        onPressed: _saving ? null : _showAccountAudit,
                        icon: const Icon(Icons.manage_search),
                        label: const Text('سجل العمليات المتعلقة بحسابي')),
                    OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) =>
                                        const FoundationIdentityScreen())),
                        icon: const Icon(Icons.devices),
                        label: const Text('الهوية والأجهزة وعوامل المصادقة')),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                        onPressed: _saving ? null : _revoke,
                        icon: const Icon(Icons.phonelink_erase),
                        label: const Text('إبطال جلسات تسجيل الدخول')),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                        onPressed: _saving ? null : _privacyRequest,
                        icon: const Icon(Icons.privacy_tip_outlined),
                        label: const Text('تقديم طلب خصوصية أو حذف بيانات')),
                    TextButton(
                        onPressed: _saving ? null : _showPrivacyRequests,
                        child: const Text('عرض طلبات الخصوصية السابقة')),
                    if (_saving) const LinearProgressIndicator(),
                  ]),
          )));
}
