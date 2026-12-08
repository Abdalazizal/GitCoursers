import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../core/security/session_bound_callable.dart';

/// Retention of private learning-hall journals, for institution admins.
///
/// The server never accepts a deletion policy from the client: it applies the
/// institution's approved policy, refuses deletion under a legal hold, and
/// executes only with an independently issued approval id. This screen always
/// shows a dry run first and asks for explicit confirmation before executing.
class LearningHallRetentionScreen extends StatefulWidget {
  const LearningHallRetentionScreen(
      {super.key, required this.institutionId, this.caller});
  final String institutionId;

  /// Test seam; defaults to the `academyLearningHallRetention` callable.
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> data)?
      caller;

  static const maxBatch = 100;

  @override
  State<LearningHallRetentionScreen> createState() =>
      _LearningHallRetentionScreenState();
}

class _LearningHallRetentionScreenState
    extends State<LearningHallRetentionScreen> {
  final _limit = TextEditingController(text: '50');
  final _approval = TextEditingController();
  Map<String, dynamic>? _dryRun, _executed;
  String? _error;
  bool _busy = false;

  static const _messages = {
    'retention_policy_not_configured':
        'لا توجد سياسة احتفاظ معتمدة لهذه المؤسسة بعد.',
    'retention_policy_not_approved': 'سياسة الاحتفاظ غير معتمدة أو غير مفعلة.',
    'retention_deletion_disabled':
        'الحذف معطل: السياسة تحت حجز قانوني أو لا تسمح بالحذف بعد انتهاء المدة.',
    'retention_approval_required': 'أدخل معرف الاعتماد المستقل للتنفيذ.',
    'retention_approval_invalid':
        'معرف الاعتماد غير صالح أو منتهٍ أو لا يطابق السياسة الحالية.',
    'permission_denied': 'هذه العملية لمسؤول المؤسسة فقط.',
    'invalid_retention_request': 'المدخلات غير صالحة.',
  };

  @override
  void dispose() {
    _limit.dispose();
    _approval.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> data) async {
    if (widget.caller case final caller?) return caller(data);
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable('academyLearningHallRetention')
        .call(data);
    return Map<String, dynamic>.from(result.data as Map);
  }

  String _explain(Object e) {
    final text = e is FirebaseFunctionsException ? '${e.message}' : '$e';
    for (final entry in _messages.entries) {
      if (text.contains(entry.key)) return entry.value;
    }
    return 'تعذرت العملية. تحقق من الاتصال والصلاحيات.';
  }

  int? get _validLimit {
    final value = int.tryParse(_limit.text.trim());
    return value != null &&
            value >= 1 &&
            value <= LearningHallRetentionScreen.maxBatch
        ? value
        : null;
  }

  Future<void> _run(String mode) async {
    final limit = _validLimit;
    if (limit == null) {
      setState(() => _error =
          'عدد السجلات في الدفعة من 1 إلى ${LearningHallRetentionScreen.maxBatch}.');
      return;
    }
    final approval = _approval.text.trim();
    if (mode == 'execute') {
      if (!RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(approval)) {
        setState(() => _error = _messages['retention_approval_required']);
        return;
      }
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تنفيذ الحذف وفق سياسة الاحتفاظ؟'),
                  content: Text(
                      'المعاينة وجدت ${_dryRun?['eligible'] ?? 0} سجلًا مؤهلًا من ${_dryRun?['examined'] ?? 0}. '
                      'الحذف نهائي ويُسجَّل في التدقيق. السجلات التي تغيرت منذ المعاينة لا تُحذف.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تنفيذ')),
                  ]));
      if (ok != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _call({
        'institutionId': widget.institutionId,
        'category': 'private_journal',
        'mode': mode,
        'limit': limit,
        if (mode == 'execute') 'approvalId': approval,
      });
      if (!mounted) return;
      setState(() {
        if (mode == 'dry_run') {
          _dryRun = result;
          _executed = null;
        } else {
          _executed = result;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = _explain(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _summary(String title, Map<String, dynamic> r) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            HorizonFlow(spacing: 8, runSpacing: 6, children: [
              for (final (key, label) in const [
                ('examined', 'فُحص'),
                ('eligible', 'مؤهل للحذف'),
                ('retained', 'يُحتفظ به'),
                ('review', 'يحتاج مراجعة'),
                ('deleted', 'حُذف'),
                ('conflicts', 'تغير منذ المعاينة'),
              ])
                HorizonInfoChip(label: Text('$label: ${r[key] ?? 0}')),
            ]),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AcademyAppBar(title: const Text('احتفاظ اليوميات الخاصة')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'تطبّق سياسة الاحتفاظ المعتمدة للمؤسسة على اليوميات الخاصة في قاعة التعلم. '
            'المعاينة لا تحذف شيئًا. التنفيذ يتطلب معرف اعتماد مستقل يتحقق منه الخادم.'),
        const SizedBox(height: 12),
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: _limit,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'عدد السجلات في الدفعة (حتى 100)')),
        const SizedBox(height: 8),
        FilledButton.icon(
            onPressed: _busy ? null : () => _run('dry_run'),
            icon: const Icon(Icons.preview_outlined),
            label: const Text('معاينة دون حذف')),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: TextStyle(color: theme.colorScheme.error))),
        if (_dryRun != null) ...[
          const SizedBox(height: 12),
          _summary('نتيجة المعاينة', _dryRun!),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: _approval,
              decoration: const InputDecoration(
                  labelText: 'معرف الاعتماد المستقل للتنفيذ')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
              onPressed: _busy || (_dryRun!['eligible'] ?? 0) == 0
                  ? null
                  : () => _run('execute'),
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('تنفيذ الحذف المعتمد')),
        ],
        if (_executed != null) _summary('نتيجة التنفيذ', _executed!),
      ]),
    );
  }
}
