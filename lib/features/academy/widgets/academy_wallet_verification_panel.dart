import '../../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../core/security/academy_firebase.dart';

/// Read-only status of the last extended audit. No balance or evidence is
/// accepted from the client; the server rechecks it for every award operation.
class AcademyWalletVerificationPanel extends StatefulWidget {
  const AcademyWalletVerificationPanel(
      {super.key, required this.institutionId});
  final String institutionId;
  @override
  State<AcademyWalletVerificationPanel> createState() =>
      _WalletVerificationPanelState();
}

class _WalletVerificationPanelState
    extends State<AcademyWalletVerificationPanel> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _subscription;
  Map<String, dynamic>? _data;
  bool _busy = false, _invalid = false, _failed = false;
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
          _data = null;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant AcademyWalletVerificationPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.institutionId != widget.institutionId) {
      _data = null;
      _invalid = true;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_same || _busy) return;
    final institutionId = widget.institutionId;
    setState(() {
      _busy = true;
      _data = null;
      _failed = false;
    });
    try {
      await ensureAcademyAppCheck();
      if (!_same) return;
      final response =
          await FirebaseFunctions.instanceFor(region: 'us-central1')
              .sessionCallable('academyWalletVerificationStatus')
              .call({'institutionId': institutionId});
      if (!mounted || !_same || institutionId != widget.institutionId) return;
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['scope'] != 'wallet_verification_status' ||
          data['revision'] is! int ||
          data['directLimit'] is! int ||
          data['maxEvents'] is! int ||
          !_labels.containsKey(data['status'])) {
        throw StateError('status');
      }
      setState(() => _data = data);
    } catch (_) {
      if (mounted && _same) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _labels = <String, String>{
    'direct_check': 'يُفحص كامل السجل عند التنفيذ؛ لم يُعتمد الرصيد بعد',
    'verified': 'نتيجة التدقيق الممتد صالحة لحظة الاستعلام',
    'required': 'ابدأ التدقيق الذاتي إن سمحت المؤسسة، أو راجع الإدارة',
    'expired': 'انتهت صلاحية التدقيق؛ يلزم تدقيق جديد',
    'running': 'التدقيق قيد التنفيذ',
    'changed': 'تغير الرصيد؛ يلزم تدقيق جديد',
    'needs_repair': 'توجد فروق تتطلب مراجعة الإدارة',
    'invalid': 'تعذر اعتماد سلامة نتيجة التدقيق',
    'capacity': 'تجاوز السجل سقف التدقيق الممتد'
  };
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('جاهزية المحفظة للإنجازات',
                style: Theme.of(context).textTheme.titleMedium),
            const Text(
                'بعد 2000 إيصال، يلزم تدقيق ممتد صالح. يمكن التحقق من 200 إيصال إضافي دون تمديد صلاحية التدقيق. لا يمثل هذا العرض موافقة على منح نقاط أو شارات.'),
            OutlinedButton.icon(
                onPressed: _busy || !_same ? null : _load,
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('فحص جاهزية المحفظة')),
            if (_busy) const LinearProgressIndicator(),
            if (_failed)
              const Text(
                  'تعذر جلب حالة التدقيق. حدّث التطبيق والخادم أو راجع الإدارة.'),
            if (_same && _data != null) ...[
              Text(_labels[_data!['status']]!),
              Text('عدد الإيصالات حسب رأس المحفظة: ${_data!['revision']}'),
              if (_data!['checkedEvents'] is int)
                Text('إيصالات فحصتها المهمة: ${_data!['checkedEvents']}'),
              if (_data!['suffixChecked'] is int &&
                  (_data!['suffixChecked'] as int) > 0)
                Text(
                    'إيصالات إضافية تحققت منها الخدمة: ${_data!['suffixChecked']}'),
              if (_data!['expiresAtMs'] is int)
                Text(
                    'موعد انتهاء المهمة: ${DateTime.fromMillisecondsSinceEpoch(_data!['expiresAtMs'] as int).toLocal()}')
            ],
          ])));
}
