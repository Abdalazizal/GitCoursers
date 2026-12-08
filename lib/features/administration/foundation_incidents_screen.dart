import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/security/academy_firebase.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'foundation_design.dart';
import 'foundation_incident_inbox_screen.dart';

/// Private platform-root register. Authorization and revisions are checked on the server.
class FoundationIncidentsScreen extends StatelessWidget {
  const FoundationIncidentsScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'الحوادث والمخاطر والقرارات',
      builder: (_) => _FoundationIncidentsScreenBody());
}

class _FoundationIncidentsScreenBody extends StatefulWidget {
  const _FoundationIncidentsScreenBody();

  @override
  State<_FoundationIncidentsScreenBody> createState() =>
      _FoundationIncidentsScreenState();
}

class _FoundationIncidentsScreenState
    extends State<_FoundationIncidentsScreenBody> {
  final _functions = FirebaseFunctions.instanceFor(region: 'us-central1');
  final _rows = <Map<String, dynamic>>[];
  String? _cursor, _error;
  bool _busy = false;
  Map<String, dynamic>? _summary, _riskAnalytics;
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _authSubscription;
  bool _invalidated = false;
  bool get _sameAccount =>
      !_invalidated &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  Future<void> _loadRiskAnalytics() => _run(() async {
        final result = await _call('foundationRiskAnalytics', {});
        if (result['scope'] != 'whole_register_independent_counts') {
          throw StateError('scope');
        }
        if (mounted && _sameAccount) setState(() => _riskAnalytics = result);
      });
  String _riskCell(String severity, int likelihood) {
    final cells = _riskAnalytics?['cells'] as List? ?? const [];
    for (final cell in cells) {
      if (cell is Map &&
          cell['severity'] == severity &&
          cell['likelihood'] == likelihood) {
        return '${cell['count']} (درجة ${cell['score']})';
      }
    }
    return '—';
  }

  String? _summaryError;
  String _filter = 'all', _typeFilter = 'all', _severityFilter = 'all';
  bool _overdueOnly = false, _priorityOnly = false;
  int _riskThreshold = 15;
  Map<String, dynamic>? _governance;
  int _required(Map<String, dynamic> row) =>
      row['requiredApprovals'] as int? ?? 2;
  Future<void> _editGovernance() async {
    final current = _governance;
    if (current == null || _busy) return;
    var stages = current['approvalStages'] as int,
        threshold = current['riskThreshold'] as int;
    var automatic = current['autoEscalation'] as bool;
    final grace = TextEditingController(text: '${current['graceMinutes']}');
    final defaults = List<int>.generate(20, (i) => (i ~/ 5 + 1) * (i % 5 + 1));
    final matrix = List<int>.from(current['riskMatrix'] as List? ?? defaults);
    final groups = current['approvalStageUids'] as List?;
    var restricted = groups != null;
    final stageControllers = List.generate(
        5,
        (i) => TextEditingController(
            text: groups != null && i < groups.length
                ? ((groups[i] as Map)['uids'] as List).join(', ')
                : ''));
    String? policyError;
    Map<String, dynamic>? result;
    try {
      result = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [grace],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: const Text('سياسة الحوكمة المؤسسية'),
                        content: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              AcademyDropdownFormField<int>(
                                  isExpanded: true,
                                  initialValue: stages,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'عدد المعتمدين للقرارات الجديدة'),
                                  items: [
                                    for (var i = 2; i <= 5; i++)
                                      DropdownMenuItem(
                                          value: i, child: Text('$i'))
                                  ],
                                  onChanged: (v) {
                                    if (v != null) update(() => stages = v);
                                  }),
                              Text('عتبة أولوية المخاطر: $threshold / 20'),
                              Slider(
                                  value: threshold.toDouble(),
                                  min: 1,
                                  max: 20,
                                  divisions: 19,
                                  onChanged: (v) =>
                                      update(() => threshold = v.round())),
                              SwitchListTile(
                                  title: const Text('تعيين معتمدين لكل مرحلة'),
                                  value: restricted,
                                  onChanged: (v) =>
                                      update(() => restricted = v)),
                              if (restricted)
                                for (var i = 0; i < stages; i++)
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      controller: stageControllers[i],
                                      decoration: InputDecoration(
                                          labelText:
                                              'معرفات مديري المرحلة ${i + 1} (بفاصلة)')),
                              const Text(
                                  'لا يجوز تكرار معتمد بين المراحل. التعيين لا يمنح صلاحية جديدة.'),
                              ExpansionTile(
                                  title: const Text(
                                      'تخصيص مصفوفة الدرجات (20 خانة)'),
                                  children: [
                                    for (var r = 0; r < 4; r++) ...[
                                      Text(_severity.values.elementAt(r)),
                                      Wrap(spacing: 4, children: [
                                        for (var c = 0; c < 5; c++)
                                          SizedBox(
                                              width: 75,
                                              child: AcademyDropdown<int>(
                                                  isExpanded: true,
                                                  value: matrix[r * 5 + c],
                                                  items: [
                                                    for (var n = 1;
                                                        n <= 20;
                                                        n++)
                                                      DropdownMenuItem(
                                                          value: n,
                                                          child: Text('$n'))
                                                  ],
                                                  onChanged: (v) {
                                                    if (v != null) {
                                                      update(() =>
                                                          matrix[r * 5 + c] =
                                                              v);
                                                    }
                                                  }))
                                      ])
                                    ],
                                    TextButton(
                                        onPressed: () => update(() {
                                              matrix.setAll(0, defaults);
                                            }),
                                        child: const Text(
                                            'إعادة المصفوفة الافتراضية')),
                                    const Text(
                                        'لا يجوز أن تنخفض الدرجة مع ارتفاع الأهمية أو الاحتمال.'),
                                  ]),
                              if (policyError != null)
                                Text(policyError!,
                                    style: TextStyle(
                                        color:
                                            Theme.of(ctx).colorScheme.error)),
                              SwitchListTile(
                                  title: const Text('التصعيد الآلي في السجل'),
                                  value: automatic,
                                  onChanged: (v) =>
                                      update(() => automatic = v)),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: grace,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'مهلة إضافية بالدقائق (0–10080)')),
                              const Text(
                                  'تُطبق مراحل الاعتماد على القرارات الجديدة فقط. التصعيد الآلي يتطلب نشر الوظيفة المجدولة وينشئ إشعارًا خاصًا داخل التطبيق؛ لا يرسل إشعارات خارجية.'),
                            ])),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                final minutes = int.tryParse(grace.text.trim());
                                if (minutes == null ||
                                    minutes < 0 ||
                                    minutes > 10080) {
                                  update(() => policyError = 'مهلة غير صالحة');
                                  return;
                                }
                                for (var i = 0; i < 20; i++) {
                                  if ((i % 5 > 0 &&
                                          matrix[i] < matrix[i - 1]) ||
                                      (i >= 5 && matrix[i] < matrix[i - 5])) {
                                    update(() => policyError =
                                        'المصفوفة يجب أن تكون غير تنازلية');
                                    return;
                                  }
                                }
                                final assigned = [
                                  for (var i = 0; i < stages; i++)
                                    {
                                      'uids': stageControllers[i]
                                          .text
                                          .split(',')
                                          .map((v) => v.trim())
                                          .where((v) => v.isNotEmpty)
                                          .toList()
                                    }
                                ];
                                if (restricted) {
                                  final ids = assigned
                                      .expand((g) => g['uids']!)
                                      .toList();
                                  if (assigned.any((g) =>
                                          g['uids']!.isEmpty ||
                                          g['uids']!.length > 10) ||
                                      ids.toSet().length != ids.length) {
                                    update(() => policyError =
                                        'تحقق من المعتمدين وعدم التكرار');
                                    return;
                                  }
                                }
                                Navigator.pop(ctx, <String, dynamic>{
                                  'revision': current['revision'],
                                  'approvalStages': stages,
                                  'riskThreshold': threshold,
                                  'autoEscalation': automatic,
                                  'graceMinutes': minutes,
                                  'riskMatrix': matrix,
                                  'approvalStageUids':
                                      restricted ? assigned : null
                                });
                              },
                              child: const Text('حفظ السياسة'))
                        ],
                      ))));
    } finally {
      grace.dispose();
      for (final controller in stageControllers) {
        controller.dispose();
      }
    }
    if (!mounted || result == null) return;
    await _run(() async {
      await _call('foundationSaveIncidentGovernance', result!);
      await _fetch(reset: true);
    });
  }

  Iterable<Map<String, dynamic>> get _filtered => _rows.where((r) =>
      (_filter == 'all' || r['status'] == _filter) &&
      (_typeFilter == 'all' || r['type'] == _typeFilter) &&
      (_severityFilter == 'all' || r['severity'] == _severityFilter));
  static const _types = {'incident': 'حادث', 'risk': 'خطر', 'decision': 'قرار'};
  static const _severity = {
    'low': 'منخفض',
    'medium': 'متوسط',
    'high': 'مرتفع',
    'critical': 'حرج'
  };
  static const _statuses = {
    'open': 'مفتوح',
    'in_review': 'قيد المراجعة',
    'resolved': 'مغلق'
  };
  @override
  void initState() {
    super.initState();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalidated = true;
          _rows.clear();
          _summary = null;
          _governance = null;
          _riskAnalytics = null;
          _cursor = null;
        });
      }
    });
    _load(reset: true);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> input) async {
    if (!_sameAccount) throw StateError('account changed');
    await ensureAcademyAppCheck();
    final result = await _functions.sessionCallable(name).call(input);
    if (!_sameAccount) throw StateError('account changed');
    return Map<String, dynamic>.from(result.data as Map);
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy || !mounted || !_sameAccount) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await task();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        setState(() => _error = 'تعذر التنفيذ: ${e.message ?? e.code}');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر تحميل السجل. راجع الاتصال والصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _fetch({required bool reset}) async {
    if (reset) {
      if (mounted) setState(() => _riskAnalytics = null);
      try {
        final reply = await _call('foundationGetIncidentGovernance', {});
        final policy = Map<String, dynamic>.from(reply['policy'] as Map);
        if (mounted && _sameAccount) {
          setState(() {
            _governance = policy;
            _riskThreshold = policy['riskThreshold'] as int;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _governance = null;
            _riskThreshold = 15;
          });
        }
      }
      try {
        final data = await _call('foundationIncidentSummary', {});
        if (mounted && _sameAccount) {
          setState(() {
            _summary = data;
            _summaryError = null;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _summary = null;
            _summaryError = 'تعذر تحميل الإحصائيات العامة';
          });
        }
      }
    }
    final response = await _call('foundationListIncidents', {
      'limit': 20,
      if (!reset && _cursor != null) 'cursor': _cursor,
      if (_filter != 'all') 'status': _filter,
      if (_typeFilter != 'all') 'type': _typeFilter,
      if (_severityFilter != 'all') 'severity': _severityFilter,
      if (_overdueOnly) 'overdueOnly': true,
      if (_priorityOnly) 'priorityOnly': true
    });
    final incoming = (response['incidents'] as List)
        .map((v) => Map<String, dynamic>.from(v as Map))
        .toList();
    if (!mounted || !_sameAccount) return;
    setState(() {
      if (reset) _rows.clear();
      for (final row in incoming) {
        if (!_rows.any((v) => v['id'] == row['id'])) _rows.add(row);
      }
      _cursor = response['nextCursor'] as String?;
      if (response['riskThreshold'] is int) {
        _riskThreshold = response['riskThreshold'] as int;
      }
    });
  }

  Future<void> _load({required bool reset}) => _run(() => _fetch(reset: reset));
  Future<void> _create() async {
    final title = TextEditingController(),
        description = TextEditingController();
    var type = 'incident', severity = 'medium';
    String? error;
    Map<String, dynamic>? input;
    try {
      input = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, description],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: const Text('إضافة سجل مؤسسي'),
                        content: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              AcademyDropdownFormField<String>(
                                  isExpanded: true,
                                  initialValue: type,
                                  decoration: const InputDecoration(
                                      labelText: 'نوع السجل'),
                                  items: _types.entries
                                      .map((e) => DropdownMenuItem(
                                          value: e.key, child: Text(e.value)))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) update(() => type = v);
                                  }),
                              const SizedBox(height: 12),
                              AcademyDropdownFormField<String>(
                                  isExpanded: true,
                                  initialValue: severity,
                                  decoration: const InputDecoration(
                                      labelText: 'الأهمية'),
                                  items: _severity.entries
                                      .map((e) => DropdownMenuItem(
                                          value: e.key, child: Text(e.value)))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) update(() => severity = v);
                                  }),
                              const SizedBox(height: 12),
                              TextField(
                                  controller: title,
                                  maxLength: 120,
                                  decoration: const InputDecoration(
                                      labelText: 'العنوان')),
                              TextField(
                                  controller: description,
                                  maxLength: 2000,
                                  maxLines: 4,
                                  decoration: const InputDecoration(
                                      labelText: 'الوصف والإجراء المقترح')),
                              const Text(
                                  'لا تسجل كلمات مرور أو مفاتيح أو بيانات شخصية غير لازمة.'),
                              if (error != null)
                                Text(error!,
                                    style: TextStyle(
                                        color:
                                            Theme.of(ctx).colorScheme.error)),
                            ])),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                if (title.text.trim().length < 3 ||
                                    description.text.trim().length < 5) {
                                  update(() =>
                                      error = 'أدخل عنوانًا ووصفًا واضحين.');
                                  return;
                                }
                                Navigator.pop(ctx, <String, dynamic>{
                                  'type': type,
                                  'severity': severity,
                                  'title': title.text.trim(),
                                  'description': description.text.trim()
                                });
                              },
                              child: const Text('إنشاء'))
                        ],
                      ))));
    } finally {
      title.dispose();
      description.dispose();
    }
    if (!mounted || input == null) return;
    await _run(() async {
      await _call('foundationCreateIncident', input!);
      await _fetch(reset: true);
    });
  }

  Future<void> _transition(Map<String, dynamic> row, String status) async {
    final controller = TextEditingController();
    String? reason;
    try {
      reason = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                title: Text('الانتقال إلى ${_statuses[status]}'),
                content: TextField(
                    controller: controller,
                    maxLength: 1000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: 'سبب القرار (5 أحرف على الأقل)')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        if (controller.text.trim().length >= 5) {
                          Navigator.pop(ctx, controller.text.trim());
                        }
                      },
                      child: const Text('اعتماد'))
                ],
              )));
    } finally {
      controller.dispose();
    }
    if (!mounted || reason == null) return;
    await _run(() async {
      await _call('foundationTransitionIncident', {
        'id': row['id'],
        'expectedRevision': row['revision'],
        'status': status,
        'reason': reason
      });
      await _fetch(reset: true);
    });
  }

  Future<void> _reviewAction(Map<String, dynamic> row, String action) async {
    final reason = TextEditingController();
    String? value;
    try {
      value = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [reason],
              child: AlertDialog(
                  title: Text(const {
                    'approve': 'اعتماد المرحلة التالية',
                    'reject': 'إرجاع القرار للمراجعة',
                    'escalate': 'تسجيل التصعيد اليدوي'
                  }[action]!),
                  content: TextField(
                      controller: reason,
                      maxLength: 1000,
                      maxLines: 3,
                      decoration: const InputDecoration(
                          labelText: 'السبب (5 أحرف على الأقل)')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          if (reason.text.trim().length >= 5) {
                            Navigator.pop(ctx, reason.text.trim());
                          }
                        },
                        child: const Text('تأكيد'))
                  ])));
    } finally {
      reason.dispose();
    }
    if (!mounted || value == null) return;
    await _run(() async {
      await _call('foundationReviewIncident', {
        'id': row['id'],
        'expectedRevision': row['revision'],
        'action': action,
        'reason': value
      });
      await _fetch(reset: true);
    });
  }

  Future<void> _reassignStages(Map<String, dynamic> row) async {
    final count = _required(row), old = row['approvalStageUids'] as List?;
    final controls = List.generate(
        count,
        (i) => TextEditingController(
            text: old != null
                ? ((old[i] as Map)['uids'] as List).join(', ')
                : ''));
    final reason = TextEditingController();
    Map<String, dynamic>? plan;
    try {
      plan = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [reason],
              child: AlertDialog(
                  title: const Text('إعادة تعيين معتمدي القرار'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'لا ينخفض عدد المراحل، وتلغى الموافقات السابقة ويعود القرار إلى مفتوح. يلزم بدء المراجعة مجددًا.'),
                    for (var i = 0; i < count; i++)
                      TextField(
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(TextLimits.short)
                          ],
                          controller: controls[i],
                          decoration: InputDecoration(
                              labelText: 'معتمدو المرحلة ${i + 1} (بفاصلة)')),
                    TextField(
                        controller: reason,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                            labelText: 'سبب إعادة التعيين'))
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          if (reason.text.trim().length < 5) return;
                          Navigator.pop(ctx, {
                            'id': row['id'],
                            'expectedRevision': row['revision'],
                            'approvalStageUids': [
                              for (final c in controls)
                                {
                                  'uids': c.text
                                      .split(',')
                                      .map((v) => v.trim())
                                      .where((v) => v.isNotEmpty)
                                      .toList()
                                }
                            ],
                            'reason': reason.text.trim()
                          });
                        },
                        child: const Text('إعادة التعيين وإلغاء الموافقات'))
                  ])));
    } finally {
      for (final c in controls) {
        c.dispose();
      }
      reason.dispose();
    }
    if (!mounted || plan == null || !_sameAccount) return;
    await _run(() async {
      await _call('foundationReassignDecisionStages', plan!);
      await _fetch(reset: true);
    });
  }

  int _approvals(Map<String, dynamic> row) =>
      (row['approvals'] as List?)?.length ?? 0;
  String _date(dynamic ms) => ms is int
      ? DateTime.fromMillisecondsSinceEpoch(ms)
          .toLocal()
          .toString()
          .substring(0, 16)
      : 'غير محدد';
  Future<void> _plan(Map<String, dynamic> row) async {
    final owner = TextEditingController(text: row['ownerUid'] as String? ?? '');
    final reason = TextEditingController();
    int? due = row['dueAtMs'] as int?, likelihood = row['likelihood'] as int?;
    Map<String, dynamic>? input;
    try {
      input = await showSettledDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [owner, reason],
              child: StatefulBuilder(
                  builder: (ctx, update) => AlertDialog(
                        title: const Text('خطة المعالجة وتقييم المخاطر'),
                        content: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              TextField(
                                  controller: owner,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'معرّف مدير المنصة المسؤول (اختياري)'),
                                  maxLength: 128),
                              Text('الموعد: ${_date(due)}'),
                              HorizonFlow(children: [
                                TextButton(
                                    onPressed: () async {
                                      final now = DateTime.now();
                                      final first = DateTime(
                                          now.year, now.month, now.day);
                                      final chosen = await showDatePicker(
                                          context: ctx,
                                          initialDate: first,
                                          firstDate: first,
                                          lastDate: first
                                              .add(const Duration(days: 365)));
                                      if (chosen != null && ctx.mounted) {
                                        update(() => due = DateTime(
                                                chosen.year,
                                                chosen.month,
                                                chosen.day,
                                                23,
                                                59,
                                                59)
                                            .millisecondsSinceEpoch);
                                      }
                                    },
                                    child:
                                        const Text('تحديد نهاية يوم المعالجة')),
                                TextButton(
                                    onPressed: () => update(() => due = null),
                                    child: const Text('إزالة الموعد'))
                              ]),
                              if (row['type'] == 'risk')
                                AcademyDropdownFormField<int>(
                                    isExpanded: true,
                                    initialValue: likelihood ?? 0,
                                    decoration: const InputDecoration(
                                        labelText: 'احتمال الخطر (1–5)'),
                                    items: [
                                      const DropdownMenuItem(
                                          value: 0, child: Text('غير محدد')),
                                      for (var i = 1; i <= 5; i++)
                                        DropdownMenuItem(
                                            value: i, child: Text('$i'))
                                    ],
                                    onChanged: (v) => update(
                                        () => likelihood = v == 0 ? null : v)),
                              TextField(
                                  controller: reason,
                                  maxLength: 1000,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'سبب تعديل الخطة (5 أحرف على الأقل)')),
                              const Text(
                                  'لا يُسند السجل إلا إلى حساب مدير منصة نشط وموثق. الإسناد لا يغيّر صلاحيات الوصول.'),
                            ])),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('إلغاء')),
                          FilledButton(
                              onPressed: () {
                                if (reason.text.trim().length < 5) return;
                                Navigator.pop(ctx, <String, dynamic>{
                                  'id': row['id'],
                                  'expectedRevision': row['revision'],
                                  'ownerUid': owner.text.trim().isEmpty
                                      ? null
                                      : owner.text.trim(),
                                  'dueAtMs': due,
                                  'likelihood': likelihood,
                                  'reason': reason.text.trim()
                                });
                              },
                              child: const Text('حفظ الخطة'))
                        ],
                      ))));
    } finally {
      owner.dispose();
      reason.dispose();
    }
    if (!mounted || input == null) return;
    await _run(() async {
      await _call('foundationUpdateIncidentPlan', input!);
      await _fetch(reset: true);
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
        appBar: AcademyAppBar(
            title: const Text('الحوادث والمخاطر والقرارات'),
            actions: [
              IconButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) =>
                                  const FoundationIncidentInboxScreen())),
                  icon: const Icon(Icons.notifications_outlined),
                  tooltip: 'إشعارات التصعيد'),
              IconButton(
                  onPressed: _busy ? null : () => _load(reset: true),
                  icon: const Icon(Icons.refresh),
                  tooltip: 'تحديث')
            ]),
        body: !_sameAccount
            ? const Center(child: Text('تغير الحساب؛ أعد فتح السجل.'))
            : ListView(padding: const EdgeInsets.all(12), children: [
                FilledButton.icon(
                    onPressed: _busy ? null : _create,
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة سجل')),
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Text(_error!,
                      style: const TextStyle(color: Colors.orangeAccent)),
                const SizedBox(height: 12),
                if (_summaryError != null) Text(_summaryError!),
                if (_summary != null) ...[
                  const Text(
                      'إجماليات السجل الكامل (استعلامات مستقلة لحظة التحديث)'),
                  HorizonFlow(spacing: 8, runSpacing: 8, children: [
                    for (final e in const {
                      'total': 'الإجمالي',
                      'open': 'مفتوحة',
                      'inReview': 'قيد المراجعة',
                      'resolved': 'مغلقة',
                      'risks': 'مخاطر',
                      'decisions': 'قرارات',
                      'incidents': 'حوادث'
                    }.entries)
                      HorizonInfoChip(
                          label: Text('${e.value}: ${_summary![e.key] ?? '—'}'))
                  ]),
                ],
                OutlinedButton.icon(
                    onPressed: _busy ? null : _loadRiskAnalytics,
                    icon: const Icon(Icons.analytics_outlined),
                    label: const Text('تحليل المخاطر والمواعيد لكامل السجل')),
                if (_riskAnalytics != null)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    'المخاطر النشطة: ${_riskAnalytics!['activeRisks']} • المقيمة: ${_riskAnalytics!['evaluated']}'),
                                Text(
                                    'الأولوية (عتبة ${_riskAnalytics!['riskThreshold']}): ${_riskAnalytics!['priority']} • المتأخرة من كل الأنواع: ${_riskAnalytics!['overdue']}'),
                                Text(
                                    'غير المقيمة أو غير الصالحة: ${_riskAnalytics!['unevaluated'] ?? 'تعذر المطابقة أثناء التحديث'}'),
                                SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: DataTable(columns: [
                                      const DataColumn(label: Text('الأهمية')),
                                      for (var i = 1; i <= 5; i++)
                                        DataColumn(label: Text('$i'))
                                    ], rows: [
                                      for (final e in _severity.entries)
                                        DataRow(cells: [
                                          DataCell(Text(e.value)),
                                          for (var i = 1; i <= 5; i++)
                                            DataCell(Text(_riskCell(e.key, i)))
                                        ])
                                    ])),
                                const Text(
                                    'استعلامات تجميع مستقلة من الخادم؛ قد تتفاوت عند تعديل السجل بالتزامن.'),
                              ]))),
                Column(children: [
                  for (final e in _statuses.entries)
                    FoundationMetric(
                        title: e.value,
                        value:
                            '${_rows.where((r) => r['status'] == e.key).length}',
                        icon: Icons.assignment_outlined)
                ]),
                const Text('الأعداد والتصفية تخص السجلات المحمّلة فقط.'),
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _filter,
                    decoration: const InputDecoration(
                        labelText: 'تصفية كامل السجل حسب الحالة'),
                    items: [
                      const DropdownMenuItem(
                          value: 'all', child: Text('الجميع')),
                      ..._statuses.entries.map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                    ],
                    onChanged: _busy
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() {
                                _filter = v;
                                _rows.clear();
                                _cursor = null;
                              });
                              _load(reset: true);
                            }
                          }),
                const SizedBox(height: 8),
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _typeFilter,
                    decoration: const InputDecoration(labelText: 'نوع السجل'),
                    items: [
                      const DropdownMenuItem(
                          value: 'all', child: Text('الجميع')),
                      ..._types.entries.map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                    ],
                    onChanged: _busy
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() {
                                _typeFilter = v;
                                _rows.clear();
                                _cursor = null;
                              });
                              _load(reset: true);
                            }
                          }),
                const SizedBox(height: 8),
                AcademyDropdownFormField<String>(
                    isExpanded: true,
                    initialValue: _severityFilter,
                    decoration: const InputDecoration(labelText: 'الأهمية'),
                    items: [
                      const DropdownMenuItem(
                          value: 'all', child: Text('الجميع')),
                      ..._severity.entries.map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                    ],
                    onChanged: _busy
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() {
                                _severityFilter = v;
                                _rows.clear();
                                _cursor = null;
                              });
                              _load(reset: true);
                            }
                          }),
                SwitchListTile(
                    title: const Text('المتأخرة فقط — بحث كامل السجل'),
                    value: _overdueOnly,
                    onChanged: _busy
                        ? null
                        : (v) {
                            setState(() {
                              _overdueOnly = v;
                              _rows.clear();
                              _cursor = null;
                            });
                            _load(reset: true);
                          }),
                FoundationMetric(
                    title: 'متأخرة ضمن المحمّل',
                    value: '${_rows.where((r) => r['overdue'] == true).length}',
                    icon: Icons.schedule,
                    warning: true),
                Text(
                    'عتبة عرض المخاطر ذات الأولوية: $_riskThreshold / 20${_governance == null ? ' (افتراضية؛ تعذر تحميل السياسة)' : ''}'),
                if (_governance != null) ...[
                  Text(
                      'مراحل القرارات الجديدة: ${_governance!['approvalStages']} • التصعيد الآلي: ${_governance!['autoEscalation'] == true ? 'مفعّل' : 'متوقف'}'),
                  OutlinedButton.icon(
                      onPressed: _busy ? null : _editGovernance,
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('تخصيص سياسة الحوكمة')),
                ],
                SwitchListTile(
                    title: const Text('المخاطر ذات الأولوية — بحث كامل السجل'),
                    value: _priorityOnly,
                    onChanged: _busy
                        ? null
                        : (v) {
                            setState(() {
                              _priorityOnly = v;
                              _rows.clear();
                              _cursor = null;
                            });
                            _load(reset: true);
                          }),
                FoundationMetric(
                    title: 'مخاطر مقيمة (درجة $_riskThreshold–20)',
                    value:
                        '${_rows.where((r) => r['status'] != 'resolved' && r['riskScore'] is int && (r['riskScore'] as int) >= _riskThreshold).length}',
                    icon: Icons.warning_amber_outlined,
                    warning: true),
                ExpansionTile(
                    title: const Text('مصفوفة المخاطر النشطة المحمّلة'),
                    subtitle: const Text('الصفوف: الأهمية • الأعمدة: الاحتمال'),
                    children: [
                      SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(columns: [
                            const DataColumn(label: Text('الأهمية')),
                            for (var i = 1; i <= 5; i++)
                              DataColumn(label: Text('$i'))
                          ], rows: [
                            for (final e in _severity.entries)
                              DataRow(cells: [
                                DataCell(Text(e.value)),
                                for (var i = 1; i <= 5; i++)
                                  DataCell(Text(
                                      '${_rows.where((r) => r['type'] == 'risk' && r['status'] != 'resolved' && r['severity'] == e.key && r['likelihood'] == i).length}'))
                              ]),
                          ])),
                      Text(
                          'غير مقيمة ضمن المحمّل: ${_rows.where((r) => r['type'] == 'risk' && r['status'] != 'resolved' && r['riskScore'] == null).length}'),
                    ]),
                if (!_busy && _error == null && _filtered.isEmpty)
                  const ListTile(
                      title: HorizonInlineEmpty(
                          'لا توجد نتائج في الدفعة الحالية؛ تابع البحث إن توفر المزيد')),
                for (final row in _filtered)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${row['title']}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                Text(
                                    '${_types[row['type']] ?? 'سجل'} • ${_severity[row['severity']] ?? '—'} • ${_statuses[row['status']] ?? '—'}'),
                                const SizedBox(height: 8),
                                Text('${row['description']}'),
                                if (row['lastReason'] != null)
                                  Text('آخر سبب: ${row['lastReason']}'),
                                Text('المراجعة: ${row['revision']}'),
                                Text(
                                    'المسؤول: ${row['ownerUid'] ?? 'غير مسند'}'),
                                Text(
                                    'الموعد: ${_date(row['dueAtMs'])}${row['overdue'] == true ? ' — متأخر' : ''}'),
                                if (row['type'] == 'risk')
                                  Text(
                                      'احتمال الخطر: ${row['likelihood'] ?? '—'} • درجة الخطر: ${row['riskScore'] ?? 'غير مقيم'} / 20'),
                                if (row['type'] == 'decision')
                                  Text(
                                      'اعتمادات دورة المراجعة: ${_approvals(row)} / ${_required(row)} — مراجعون مستقلون عن المنشئ'),
                                if (row['type'] == 'decision' &&
                                    row['approvalStageUids'] is List)
                                  Text(
                                      'المعتمدون المحددون: ${(row['approvalStageUids'] as List).map((g) => (g as Map)['uids']).join(' / ')}'),
                                if (row['type'] == 'decision')
                                  for (final approval
                                      in (row['approvals'] as List? ?? const [])
                                          .whereType<Map>())
                                    Text(
                                        'المرحلة ${approval['stage']}: ${approval['actor']} • ${_date(approval['atMs'])}'),
                                if (row['escalatedAtMs'] != null)
                                  Text(
                                      '${row['escalationSource'] == 'automatic' ? 'تصعيد آلي' : 'تصعيد يدوي'}: ${_date(row['escalatedAtMs'])} • ${row['escalatedBy'] ?? '—'}'),
                                Wrap(spacing: 8, children: [
                                  if (row['type'] == 'decision' &&
                                      row['status'] != 'resolved')
                                    TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _reassignStages(row),
                                        child: const Text(
                                            'إعادة تعيين المعتمدين')),
                                  if (row['type'] == 'decision' &&
                                      row['status'] == 'in_review' &&
                                      _approvals(row) < _required(row))
                                    TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () =>
                                                _reviewAction(row, 'approve'),
                                        child: const Text(
                                            'اعتماد المرحلة التالية')),
                                  if (row['type'] == 'decision' &&
                                      row['status'] == 'in_review')
                                    TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () =>
                                                _reviewAction(row, 'reject'),
                                        child: const Text('رفض وإرجاع')),
                                  if (row['overdue'] == true &&
                                      row['escalatedDueAtMs'] != row['dueAtMs'])
                                    TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () =>
                                                _reviewAction(row, 'escalate'),
                                        child: const Text('تسجيل تصعيد')),
                                  if (row['status'] != 'resolved')
                                    TextButton(
                                        onPressed:
                                            _busy ? null : () => _plan(row),
                                        child: const Text('خطة المعالجة')),
                                  TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      _IncidentHistoryScreen(
                                                          id: row['id']
                                                              as String))),
                                      child: const Text('تاريخ المراجعات')),
                                  if (row['status'] == 'open' ||
                                      row['status'] == 'resolved')
                                    TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () =>
                                                _transition(row, 'in_review'),
                                        child: Text(row['status'] == 'resolved'
                                            ? 'إعادة فتح للمراجعة'
                                            : 'بدء المراجعة')),
                                  if (row['status'] == 'in_review') ...[
                                    TextButton(
                                        onPressed: _busy ||
                                                (row['type'] == 'decision' &&
                                                    _approvals(row) <
                                                        _required(row))
                                            ? null
                                            : () =>
                                                _transition(row, 'resolved'),
                                        child: const Text('إغلاق')),
                                    TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => _transition(row, 'open'),
                                        child: const Text('إرجاع إلى مفتوح'))
                                  ],
                                ]),
                              ]))),
                if (_cursor != null)
                  TextButton(
                      onPressed: _busy ? null : () => _load(reset: false),
                      child: const Text('متابعة البحث وتحميل المزيد')),
              ]),
      ));
}

/// Immutable revision history captured starting with V6.152. Historical audit
/// rows before this release are not represented as new revision events.
class _IncidentHistoryScreen extends StatefulWidget {
  const _IncidentHistoryScreen({required this.id});
  final String id;
  @override
  State<_IncidentHistoryScreen> createState() => _IncidentHistoryState();
}

class _IncidentHistoryState extends State<_IncidentHistoryScreen> {
  final _events = <Map<String, dynamic>>[];
  int? _cursor, _currentRevision;
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final reply = await FirebaseFunctions.instanceFor(region: 'us-central1')
          .sessionCallable('foundationIncidentHistory')
          .call({
        'id': widget.id,
        'limit': 20,
        if (!reset && _cursor != null) 'beforeRevision': _cursor
      });
      final data = Map<String, dynamic>.from(reply.data as Map);
      final rows = (data['events'] as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        if (reset) _events.clear();
        for (final row in rows) {
          if (!_events.any((r) => r['revision'] == row['revision'])) {
            _events.add(row);
          }
        }
        _cursor = data['nextBeforeRevision'] as int?;
        _currentRevision = data['currentRevision'] as int?;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل تاريخ المراجعات');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(dynamic ms) => ms is int
      ? DateTime.fromMillisecondsSinceEpoch(ms)
          .toLocal()
          .toString()
          .substring(0, 16)
      : '—';
  String _state(dynamic value) =>
      const {
        'open': 'مفتوح',
        'in_review': 'قيد المراجعة',
        'resolved': 'مغلق'
      }[value] ??
      '—';
  String _details(dynamic value) {
    if (value is! Map) return '—';
    return '${_state(value['status'])} • المسؤول: ${value['ownerUid'] ?? 'غير مسند'} • الموعد: ${_date(value['dueAtMs'])} • الاحتمال: ${value['likelihood'] ?? '—'} • الاعتمادات: ${(value['approvals'] as List?)?.length ?? 0} • المعتمدون: ${value['approvalStageUids'] ?? 'غير محدد'} • التصعيد: ${_date(value['escalatedAtMs'])}';
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationDesign.theme(context),
      child: Scaffold(
          appBar:
              AcademyAppBar(title: const Text('تاريخ مراجعات السجل'), actions: [
            IconButton(
                tooltip: 'تحديث',
                onPressed: _busy ? null : () => _load(reset: true),
                icon: const Icon(Icons.refresh))
          ]),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            const Text(
                'تاريخ المراجعات المباشر يبدأ من V6.152. التعديلات الأقدم تبقى في سجل التدقيق العام.'),
            if (_currentRevision != null)
              Text('المراجعة الحالية: $_currentRevision'),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) Text(_error!),
            if (!_busy && _error == null && _events.isEmpty)
              const ListTile(
                  title: HorizonInlineEmpty(
                      'لا توجد أحداث محفوظة في التاريخ الجديد')),
            for (final row in _events)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                'مراجعة ${row['revision']} — ${const {
                                      'created': 'إنشاء',
                                      'transition': 'انتقال حالة',
                                      'planning': 'خطة معالجة',
                                      'approve': 'اعتماد',
                                      'reject': 'رفض',
                                      'escalate': 'تصعيد',
                                      'stages_reassigned':
                                          'إعادة تعيين المعتمدين'
                                    }[row['kind']] ?? 'تعديل'}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            Text('${_date(row['atMs'])} • ${row['actor']}'),
                            if (row['reason'] != null)
                              Text('السبب: ${row['reason']}'),
                            if (row['before'] != null)
                              Text('قبل: ${_details(row['before'])}'),
                            Text('بعد: ${_details(row['after'])}'),
                          ]))),
            if (_cursor != null)
              TextButton(
                  onPressed: _busy ? null : () => _load(reset: false),
                  child: const Text('تحميل المزيد')),
          ])));
}
