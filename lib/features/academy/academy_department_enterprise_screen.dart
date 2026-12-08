import '../../app/widgets/horizon_info_chip.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'widgets/academy_snow_scope.dart';
import '../../core/security/session_bound_callable.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'academy_attendance_screen.dart';

import '../../core/errors/academy_error_text.dart';

/// Institutional department controls. The local offline operations are never
/// treated as approved HR, SIS, assessment or enrollment evidence.
class AcademyDepartmentEnterpriseScreen extends StatelessWidget {
  const AcademyDepartmentEnterpriseScreen(
      {super.key, required this.institutionId, required this.role});

  final String institutionId;
  final String role;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'إدارة الأقسام التعليمية المؤسسية',
      builder: (_) => _AcademyDepartmentEnterpriseScreenBody(
          institutionId: institutionId, role: role));
}

class _AcademyDepartmentEnterpriseScreenBody extends StatefulWidget {
  const _AcademyDepartmentEnterpriseScreenBody(
      {required this.institutionId, required this.role});

  final String institutionId;
  final String role;

  @override
  State<_AcademyDepartmentEnterpriseScreenBody> createState() =>
      _AcademyDepartmentEnterpriseScreenState();
}

class _AcademyDepartmentEnterpriseScreenState
    extends State<_AcademyDepartmentEnterpriseScreenBody> {
  static const labels = <String, String>{
    'staff': 'الكادر التعليمي',
    'resource': 'المرافق والموارد',
    'plan': 'الخطط التشغيلية',
    'review': 'الرقابة ومتابعة الجودة',
    'term': 'الفصول الدراسية',
    'holiday': 'العطلات',
    'cohort': 'الشعب الدراسية',
    'enrollment': 'تسجيلات الطلاب',
    'session': 'الجدول الأسبوعي',
    'exception': 'استثناءات الجدول',
  };
  static const fields = <String, List<String>>{
    'staff': ['title', 'userUid', 'role', 'weeklyCapacityHours'],
    'resource': ['title', 'kind', 'capacityStudents', 'units', 'location'],
    'plan': [
      'title',
      'startDate',
      'endDate',
      'termId',
      'cohortId',
      'plannedHours',
      'budgetAmount',
      'currency',
      'deliverables',
      'ownerStaffId',
      'progress'
    ],
    'review': [
      'title',
      'planId',
      'reviewedOn',
      'dueDate',
      'score',
      'finding',
      'correctiveAction',
      'ownerStaffId',
      'progress'
    ],
    'term': ['title', 'startDate', 'endDate', 'timeZone'],
    'holiday': ['title', 'termId', 'date', 'reason'],
    'cohort': [
      'title',
      'termId',
      'specializationId',
      'trackId',
      'capacityStudents'
    ],
    'enrollment': ['studentUid', 'cohortId', 'enrolledOn', 'sourceReference'],
    'session': [
      'title',
      'termId',
      'cohortId',
      'trackId',
      'staffId',
      'resourceId',
      'weekday',
      'startMinute',
      'endMinute'
    ],
    'exception': [
      'sessionId',
      'date',
      'newDate',
      'action',
      'reason',
      'startMinute',
      'endMinute',
      'resourceId'
    ],
  };
  static const fieldNames = <String, String>{
    'title': 'العنوان',
    'userUid': 'معرّف مستخدم الكادر (Auth UID)',
    'role': 'دور الكادر',
    'weeklyCapacityHours': 'الساعات الأسبوعية القصوى',
    'kind': 'نوع المورد',
    'capacityStudents': 'السعة الطلابية',
    'units': 'عدد الوحدات',
    'location': 'الموقع',
    'startDate': 'تاريخ البداية YYYY-MM-DD',
    'endDate': 'تاريخ النهاية YYYY-MM-DD',
    'plannedHours': 'الساعات المخططة',
    'budgetAmount': 'الميزانية (عدد صحيح)',
    'planId': 'معرّف الخطة التشغيلية المعتمدة (اختياري)',
    'currency': 'العملة ISO',
    'deliverables': 'المخرجات',
    'ownerStaffId': 'معرّف المسؤول (اختياري)',
    'progress': 'حالة التنفيذ',
    'reviewedOn': 'تاريخ المراجعة YYYY-MM-DD',
    'dueDate': 'تاريخ المعالجة YYYY-MM-DD',
    'score': 'تقييم الجودة 0–100',
    'finding': 'الملاحظة',
    'correctiveAction': 'الإجراء التصحيحي',
    'timeZone': 'المنطقة الزمنية مثل Asia/Aden',
    'termId': 'معرّف الفصل المعتمد',
    'date': 'تاريخ الحصة الأصلية YYYY-MM-DD',
    'newDate': 'تاريخ بديل (اختياري) YYYY-MM-DD',
    'reason': 'السبب',
    'specializationId': 'معرّف التخصص المنشور',
    'trackId': 'معرّف المقرر / المسار المنشور (اختياري)',
    'studentUid': 'معرّف الطالب من Firebase Auth',
    'cohortId': 'معرّف الشعبة المعتمدة',
    'enrolledOn': 'تاريخ التسجيل YYYY-MM-DD',
    'sourceReference': 'مرجع القبول الإداري (ليس إثبات SIS خارجيًا)',
    'staffId': 'معرّف سجل الكادر المعتمد',
    'resourceId': 'معرّف سجل المورد المعتمد',
    'weekday': 'يوم الأسبوع (1 الاثنين إلى 7 الأحد)',
    'startMinute': 'وقت البدء بالدقائق من منتصف الليل',
    'endMinute': 'وقت النهاية بالدقائق',
    'sessionId': 'معرّف الحصة المعتمدة',
    'action': 'الإجراء',
  };
  static const numericFields = <String>{
    'weeklyCapacityHours',
    'capacityStudents',
    'units',
    'plannedHours',
    'budgetAmount',
    'score',
    'weekday',
    'startMinute',
    'endMinute'
  };
  static const choices = <String, List<String>>{
    'role': ['head', 'teacher', 'coordinator', 'advisor'],
    'kind': ['classroom', 'lab', 'online', 'equipment'],
    'progress': ['planned', 'in_progress', 'completed', 'open', 'closed'],
    'action': ['cancel', 'move'],
  };
  final _department = TextEditingController();
  final _recordId = TextEditingController();
  final _retireReason = TextEditingController();
  final _grantUid = TextEditingController();
  final _signedEnvelope = TextEditingController();
  final _sourceReason = TextEditingController();
  final _identityUid = TextEditingController();
  final _identityExternal = TextEditingController();
  final _identityEvidence = TextEditingController();
  final _identityReason = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _bulkJson = TextEditingController();
  final Map<String, TextEditingController> _form = {};
  final List<Map<String, dynamic>> _batchQueue = [];
  final _grantRights = <String>{'view'};
  List<Map<String, dynamic>> _records = [];
  List<Map<String, dynamic>> _grants = [];
  List<Map<String, dynamic>> _events = [];
  List<Map<String, dynamic>> _holidays = [];
  List<Map<String, dynamic>> _auditEvents = [];
  List<Map<String, dynamic>> _roster = [];
  List<Map<String, dynamic>> _sourceRecords = [];
  List<Map<String, dynamic>> _sourcePolicies = [];
  List<Map<String, dynamic>> _sourceAuditEvents = [];
  List<Map<String, dynamic>> _identityLinks = [];
  List<Map<String, dynamic>> _identityAuditEvents = [];
  List<Map<String, dynamic>> _externalSyncSources = [];
  Map<String, dynamic> _sourceSummary = {};
  Map<String, dynamic> _reconciliation = {};
  Map<String, dynamic> _backupStatus = {};
  Map<String, dynamic> _batchPreview = {};
  bool _externalProvisioned = false;
  bool _externalSyncEnabled = false;
  Set<String> _rights = {};
  String _type = 'staff', _tab = 'records';
  String? _auditRecord, _auditIntegrity;
  String? _sourceAuditKey;
  int? _sourceAuditCursor;
  String? _identityAuditKey;
  int? _identityAuditCursor;
  Map<String, dynamic>? _selectedIdentitySource;
  int _identityRevision = 0;
  String? _rosterCohort;
  int? _nextAuditRevision;
  String? _message, _cursor;
  int _revision = 0, _grantRevision = 0;
  bool _busy = false, _grantActive = true, _hasApprovedCurrent = false;
  bool get _admin => widget.role == 'admin';
  String get _dept => _department.text.trim();
  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    _from.text = today.toIso8601String().substring(0, 10);
    _to.text =
        today.add(const Duration(days: 14)).toIso8601String().substring(0, 10);
    _blankForm();
  }

  @override
  void dispose() {
    _department.dispose();
    _recordId.dispose();
    _retireReason.dispose();
    _grantUid.dispose();
    _signedEnvelope.dispose();
    _sourceReason.dispose();
    _identityUid.dispose();
    _identityExternal.dispose();
    _identityEvidence.dispose();
    _identityReason.dispose();
    _from.dispose();
    _to.dispose();
    _bulkJson.dispose();
    for (final controller in _form.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _blankForm() {
    _revision = 0;
    _hasApprovedCurrent = false;
    _recordId.clear();
    _retireReason.clear();
    for (final c in _form.values) {
      c.clear();
    }
    for (final entry in <String, String>{
      'role': 'teacher',
      'kind': 'classroom',
      'progress': 'planned',
      'action': 'cancel',
      'weekday': '1',
      'timeZone': 'Asia/Aden',
      'currency': 'YER',
      'units': '1',
      'capacityStudents': '1',
      'budgetAmount': '0',
      'weeklyCapacityHours': '10'
    }.entries) {
      _field(entry.key).text = entry.value;
    }
  }

  TextEditingController _field(String name) =>
      _form.putIfAbsent(name, () => TextEditingController());
  Map<String, dynamic> _map(dynamic value) =>
      Map<String, dynamic>.from(value as Map);
  List<Map<String, dynamic>> _maps(dynamic list) =>
      (list as List? ?? []).map((item) => _map(item)).toList();
  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> body) async {
    final result = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name)
        .call(<String, dynamic>{
      'institutionId': widget.institutionId,
      'departmentId': _dept,
      ...body
    });
    return _map(result.data);
  }

  Future<void> _execute(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (!RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(_dept)) {
        throw StateError('اختر معرّف قسم منشور وصحيح أولًا.');
      }
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'رفض الخادم/التحقق: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool next = false}) => _execute(() async {
        final access = await _call('academyDepartmentAccess', {});
        _rights = Set<String>.from(access['rights'] as List? ?? []);
        final rows = await _call('academyDepartmentList',
            {if (next && _cursor != null) 'afterId': _cursor});
        if (!mounted) return;
        setState(() {
          if (!next) _records = [];
          _records.addAll(_maps(rows['records']));
          _cursor = rows['nextCursor']?.toString();
          _message = 'تم تحميل سجلات القسم من الخادم (${_records.length}).';
        });
      });
  Future<void> _loadGrants() => _execute(() async {
        if (!_admin) throw StateError('إدارة الصلاحيات مخصصة لمدير المؤسسة.');
        final data = await _call('academyDepartmentGrantList', {});
        if (mounted) {
          setState(() {
            _grants = _maps(data['grants']);
            _message = 'تم تحميل منح الصلاحيات.';
          });
        }
      });
  void _edit(Map<String, dynamic> row) {
    setState(() {
      _blankForm();
      _type = row['type']?.toString() ?? 'staff';
      _recordId.text = row['recordId']?.toString() ?? '';
      _revision = (row['revision'] as num?)?.toInt() ?? 0;
      _hasApprovedCurrent =
          row['current'] is Map && (row['current'] as Map)['active'] == true;
      final source = _map(
          row['pending'] is Map && (row['pending'] as Map)['mode'] == 'upsert'
              ? (row['pending'] as Map)['payload'] ?? {}
              : row['current'] ?? {});
      for (final entry in source.entries) {
        if (fields[_type]?.contains(entry.key) ?? false) {
          _field(entry.key).text = entry.value?.toString() ?? '';
        }
      }
      _message =
          'تحرير ${row['recordId']}، المراجعة $_revision. الحفظ ينشئ مسودة جديدة.';
    });
  }

  Map<String, dynamic> _payload() {
    final data = <String, dynamic>{};
    final cancel = _type == 'exception' && _field('action').text == 'cancel';
    for (final name in fields[_type] ?? const <String>[]) {
      if (cancel &&
          const ['startMinute', 'endMinute', 'resourceId', 'newDate']
              .contains(name)) {
        continue;
      }
      final raw = _field(name).text.trim();
      if (raw.isEmpty) {
        if (const ['ownerStaffId', 'trackId', 'planId'].contains(name) ||
            ((name == 'termId' || name == 'cohortId') && _type == 'plan') ||
            ((name == 'resourceId' || name == 'newDate') &&
                _type == 'exception')) {
          continue;
        }
        throw StateError('أدخل ${fieldNames[name] ?? name}');
      }
      if (numericFields.contains(name)) {
        final parsed = int.tryParse(raw);
        if (parsed == null) {
          throw StateError('${fieldNames[name]} يجب أن يكون عددًا صحيحًا');
        }
        data[name] = parsed;
      } else {
        data[name] = raw;
      }
    }
    return data;
  }

  String get _writeRight => _type == 'enrollment'
      ? 'enroll'
      : const ['term', 'holiday', 'session', 'exception'].contains(_type)
          ? 'schedule'
          : 'edit';
  Future<void> _save({bool retire = false}) => _execute(() async {
        if (!_rights.contains(_writeRight)) {
          throw StateError('لا تملك صلاحية $_writeRight في هذا القسم.');
        }
        final id = _recordId.text.trim();
        if (!RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(id)) {
          throw StateError('معرّف السجل يجب أن يكون لاتينيًا فريدًا.');
        }
        final result = await _call('academyDepartmentSave', {
          'recordId': id,
          'type': _type,
          'mode': retire ? 'retire' : 'upsert',
          'payload': retire ? null : _payload(),
          if (retire) 'reason': _retireReason.text.trim(),
          'expectedRevision': _revision,
        });
        if (mounted) {
          setState(() {
            _revision = (result['revision'] as num).toInt();
            _message =
                'حُفظت المسودة الخادمية، المراجعة $_revision. قدمها للاعتماد المنفصل.';
          });
        }
      });
  void _stageDraft() {
    try {
      if (!_rights.contains(_writeRight)) {
        throw StateError('ليس لديك حق التعديل لهذا النوع.');
      }
      final id = _recordId.text.trim();
      if (!RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(id)) {
        throw StateError('أدخل معرّف سجل صحيحًا قبل إضافته إلى الدفعة.');
      }
      final item = <String, dynamic>{
        'recordId': id,
        'type': _type,
        'mode': 'upsert',
        'payload': _payload(),
        'expectedRevision': _revision
      };
      setState(() {
        _batchQueue.removeWhere((row) => row['recordId'] == id);
        if (_batchQueue.length >= 12) {
          throw StateError('الدفعة الواحدة لا تتجاوز 12 سجلًا.');
        }
        _batchQueue.add(item);
        _batchPreview = {};
        _message = 'أُضيفت مسودة $id إلى قائمة الدفعة دون كتابة على الخادم.';
      });
    } catch (error) {
      setState(() => _message = 'خطأ تجهيز الدفعة: ${describeError(error)}');
    }
  }

  List<Map<String, dynamic>> _batchItems() {
    if (_bulkJson.text.trim().isEmpty) {
      return _batchQueue
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    final parsed = jsonDecode(_bulkJson.text.trim());
    if (parsed is! List) throw StateError('أدخل مصفوفة JSON من سجلات التعديل.');
    return parsed.map((item) => _map(item)).toList();
  }

  Future<void> _batch({required bool preview}) => _execute(() async {
        final items = _batchItems();
        if (items.isEmpty || items.length > 12) {
          throw StateError('الدفعة تتطلب 1 إلى 12 سجلًا.');
        }
        final result = await _call(
            'academyDepartmentBatchSave', {'items': items, 'preview': preview});
        if (mounted) {
          setState(() {
            _batchPreview = result;
            if (!preview) {
              _batchQueue.clear();
              _bulkJson.clear();
            }
            _message = preview
                ? 'تحقق الخادم من ${items.length} تعديلًا بلا حفظ. '
                    'ما زال لكل سجل مسار اعتماد مستقل.'
                : 'حُفظت ${items.length} مسودة معًا، رقم الدفعة ${result['batchId']}. '
                    'تحتاج كل واحدة تقديمًا واعتمادًا منفصلًا.';
          });
        }
      });
  Future<void> _reconcileDepartment() => _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError('المصالحة الأكاديمية لمسؤول اعتماد القسم فقط.');
        }
        final report = await _call('academyDepartmentReconciliation', {});
        if (mounted) {
          setState(() {
            _reconciliation = report;
            _message = 'انتهى فحص العلاقات من الخادم: '
                '${(_map(report['counts']))['criticalIssues']} ملاحظات حرجة. '
                'النتائج المحتسبة داخلية معتمدة ومدققة فقط، وليست إثبات SIS/LMS خارجيًا.';
          });
        }
      });
  Future<void> _loadBackupStatus() => _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError('مراقبة النسخ الاحتياطي لمسؤول اعتماد القسم فقط.');
        }
        final status = await _call('academyDepartmentBackupStatus', {});
        if (mounted) {
          setState(() {
            _backupStatus = status;
            _message = 'فحص حالة النسخة المؤسسية المستقلة. '
                'لا تعتبر قابلة للاستعادة حتى يجتاز ملفها اختبار السلامة.';
          });
        }
      });
  Future<void> _decide(Map<String, dynamic> row, String action) =>
      _execute(() async {
        final result = await _call('academyDepartmentDecision', {
          'recordId': row['recordId'],
          'action': action,
          'expectedRevision': row['revision']
        });
        if (mounted) {
          setState(() => _message =
              'قرار $action: ${result['status']} — حدث السجلات للمتابعة.');
        }
      });
  Future<void> _saveGrant() => _execute(() async {
        if (!_admin) {
          throw StateError('تعيين الصلاحيات حق حصري للإدارة المؤسسية.');
        }
        final rights = _grantRights.toList()..sort();
        final result = await _call('academyDepartmentGrant', {
          'userUid': _grantUid.text.trim(),
          'rights': rights,
          'active': _grantActive,
          'expectedRevision': _grantRevision,
        });
        final updated = await _call('academyDepartmentGrantList', {});
        if (mounted) {
          setState(() {
            _grantRevision = (result['revision'] as num).toInt();
            _grants = _maps(updated['grants']);
            _message =
                'أُرسل طلب منح/تغيير الصلاحيات بالمراجعة $_grantRevision. لا ينفذ قبل اعتماد مدير آخر.';
          });
        }
      });
  Future<void> _grantDecision(Map<String, dynamic> grant, String action) =>
      _execute(() async {
        if (!_admin) throw StateError('صلاحية المدير مطلوبة');
        final result = await _call('academyDepartmentGrantDecision', {
          'userUid': grant['userUid'],
          'expectedRevision': grant['revision'],
          'action': action
        });
        final updated = await _call('academyDepartmentGrantList', {});
        if (mounted) {
          setState(() {
            _grants = _maps(updated['grants']);
            _message = 'قرار منح الصلاحيات: ${result['status']}.';
          });
        }
      });
  void _editGrant(Map<String, dynamic> grant) {
    setState(() {
      _grantUid.text = grant['userUid']?.toString() ?? '';
      _grantRevision = (grant['revision'] as num?)?.toInt() ?? 0;
      final proposed = grant['pending'] is Map ? _map(grant['pending']) : grant;
      _grantActive = proposed['active'] == true;
      _grantRights
        ..clear()
        ..addAll(List<String>.from(proposed['rights'] as List? ?? []));
    });
  }

  Future<void> _calendar() => _execute(() async {
        final result = await _call('academyDepartmentCalendar',
            {'from': _from.text.trim(), 'to': _to.text.trim()});
        if (mounted) {
          setState(() {
            _events = _maps(result['events']);
            _holidays = _maps(result['holidays']);
            _message =
                'تقويم معتمد داخل المنصة: ${_events.length} حصة. الربط مع SIS خارجي غير مثبت.';
          });
        }
      });
  Future<void> _audit(String recordId, {bool next = false}) =>
      _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError('تدقيق السجل يحتاج صلاحية الاعتماد في القسم.');
        }
        final result = await _call('academyDepartmentAudit', {
          'recordId': recordId,
          if (next && _nextAuditRevision != null)
            'afterRevision': _nextAuditRevision
        });
        if (mounted) {
          setState(() {
            if (!next) _auditEvents = [];
            _auditEvents.addAll((result['history'] as List? ?? [])
                .whereType<Map>()
                .map((row) => _map(row)));
            _auditRecord = recordId;
            _nextAuditRevision = (result['nextRevision'] as num?)?.toInt();
            _auditIntegrity = result['latestIntegrity']?.toString();
            _tab = 'audit';
            _message =
                'سجل تدقيق خادمي؛ أحداث مفقودة في الصفحة: ${result['missingEvents']}.';
          });
        }
      });
  Future<void> _openRoster(String cohortId) => _execute(() async {
        if (!_admin || !_rights.contains('view')) {
          throw StateError(
              'لا تعرض هويات الطلاب إلا لمسؤول المؤسسة المصرح له.');
        }
        final data =
            await _call('academyDepartmentRoster', {'cohortId': cohortId});
        if (mounted) {
          setState(() {
            _roster = _maps(data['students']);
            _rosterCohort = cohortId;
            _tab = 'roster';
            _message =
                'عدد المسجلين داخليًا: ${data['enrolledCount']} / ${data['capacityStudents']}. '
                'المطابقون لمصدر SIS موقّع: ${data['externalSISVerifiedCount'] ?? 0}.';
          });
        }
      });
  static const sourceStates = <String, String>{
    'corroborated': 'مطابق داخليًا وخارجيًا بتوقيع معتمد',
    'internal_only': 'اعتماد داخلي فقط — لا يوجد توثيق خارجي',
    'conflict': 'تعارض مع بيانات المصدر الخارجي — يلزم تصحيح معتمد',
    'external_revoked': 'سحب المصدر الخارجي السجل',
    'integrity_failed': 'فشل سلامة التوقيع أو انتهاء صلاحية ثقة المصدر',
    'internal_inactive': 'السجل الداخلي غير نشط',
  };
  Future<void> _loadSources() => _execute(() async {
        if (!_admin || !_rights.contains('view')) {
          throw StateError(
              'تدقيق المصادر يتطلب مديرًا مخولًا بالاطلاع على القسم.');
        }
        final responses = await Future.wait([
          _call('academyDepartmentExternalStatus', {}),
          _call('academyDepartmentExternalSourceList', {}),
          _call('academyDepartmentExternalSyncStatus', {}),
        ]);
        final data = responses[0],
            governance = responses[1],
            sync = responses[2];
        final identity = _rights.contains('approve')
            ? await _call('academyDepartmentExternalIdentityList', {})
            : <String, dynamic>{'links': []};
        if (mounted) {
          setState(() {
            _sourceRecords = _maps(data['records']);
            _sourcePolicies = _maps(governance['sources']);
            _identityLinks = _maps(identity['links']);
            _externalSyncSources = _maps(sync['sources']);
            _externalSyncEnabled = sync['schedulerEnabled'] == true;
            _sourceSummary = _map(data['summary']);
            _externalProvisioned = data['externalSourceProvisioned'] == true;
            _message = 'فحص المطابقة مع الأدلة الموقعة محفوظة الخادم مكتمل. '
                'هذا الفحص لا يصدر درجات أو شهادات.';
          });
        }
      });
  void _selectIdentitySource(Map<String, dynamic> source) {
    setState(() {
      _selectedIdentitySource = source;
      _identityUid.clear();
      _identityExternal.clear();
      _identityEvidence.clear();
      _identityRevision = 0;
      _message = 'مصدر المطابقة المحدد: ${source['sourceId']}. '
          'أدخل معرّف الحساب ومعرّف الشخص الخارجي ومرجع مراجعة الهوية.';
    });
  }

  void _editIdentity(Map<String, dynamic> link) {
    setState(() {
      _selectedIdentitySource = _sourcePolicies.firstWhere(
          (p) =>
              p['sourceId'] == link['sourceId'] &&
              p['keyId'] == link['keyId'] &&
              p['kind'] == link['kind'],
          orElse: () => link);
      _identityUid.text = link['subjectUid']?.toString() ?? '';
      _identityExternal.text = link['externalPersonId']?.toString() ?? '';
      _identityEvidence.text = (link['pending'] is Map
                  ? (link['pending'] as Map)['evidenceReference']
                  : link['evidenceReference'])
              ?.toString() ??
          '';
      _identityRevision = (link['revision'] as num?)?.toInt() ?? 0;
    });
  }

  Future<void> _proposeIdentity(String action) => _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError('مطابقة الهوية تتطلب صلاحية اعتماد القسم.');
        }
        final source = _selectedIdentitySource;
        if (source == null || source['active'] != true) {
          throw StateError('اختر مصدر SIS/HR مفعّلًا بقرار مستقل أولًا.');
        }
        final result = await _call('academyDepartmentExternalIdentityPropose', {
          'sourceId': source['sourceId'],
          'keyId': source['keyId'],
          'kind': source['kind'],
          'subjectUid': _identityUid.text.trim(),
          'externalPersonId': _identityExternal.text.trim(),
          'evidenceReference': _identityEvidence.text.trim(),
          'reason': _identityReason.text.trim(),
          'action': action,
          'expectedRevision': _identityRevision
        });
        final data = await _call('academyDepartmentExternalIdentityList', {});
        if (mounted) {
          setState(() {
            _identityLinks = _maps(data['links']);
            _identityRevision = (result['revision'] as num).toInt();
            _message = 'سُجل طلب هوية $action، المراجعة $_identityRevision. '
                'لا يعتمد الربط حتى يراجعه مسؤول آخر.';
          });
        }
      });
  Future<void> _decideIdentity(Map<String, dynamic> link, String action) =>
      _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError('مراجعة مطابقة الهوية تحتاج مسؤول اعتماد مستقلًا.');
        }
        final result =
            await _call('academyDepartmentExternalIdentityDecision', {
          'sourceId': link['sourceId'],
          'keyId': link['keyId'],
          'kind': link['kind'],
          'subjectUid': link['subjectUid'],
          'externalPersonId': link['externalPersonId'],
          'action': action,
          'expectedRevision': link['revision']
        });
        final data = await _call('academyDepartmentExternalIdentityList', {});
        if (mounted) {
          setState(() {
            _identityLinks = _maps(data['links']);
            _message = 'قرار مطابقة الهوية $action: ${result['status']}. '
                'أعد تحميل المصادر لتحديث المطابقة الخارجية.';
          });
        }
      });
  Future<void> _loadIdentityAudit(Map<String, dynamic> link,
          {bool next = false}) =>
      _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError('سجل مطابقة الهويات مخصص لمدير مخول.');
        }
        final key =
            '${link['sourceId']}/${link['keyId']}/${link['kind']}/${link['subjectUid']}';
        final result = await _call('academyDepartmentExternalIdentityAudit', {
          'sourceId': link['sourceId'],
          'keyId': link['keyId'],
          'kind': link['kind'],
          'subjectUid': link['subjectUid'],
          'externalPersonId': link['externalPersonId'],
          if (next && _identityAuditCursor != null)
            'afterRevision': _identityAuditCursor
        });
        if (mounted) {
          setState(() {
            if (!next || key != _identityAuditKey) _identityAuditEvents = [];
            _identityAuditEvents.addAll(_maps(result['history']));
            _identityAuditCursor = (result['nextRevision'] as num?)?.toInt();
            _identityAuditKey = key;
            _message = 'تحقق سجل مطابقة الهوية: ${result['integrity']}، '
                'المراجعات: ${result['totalRevisions']}.';
          });
        }
      });
  Future<void> _proposeSource(Map<String, dynamic> source, String action) =>
      _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError('تغيير حالة المصدر يحتاج حق اعتماد القسم.');
        }
        final result = await _call('academyDepartmentExternalSourcePropose', {
          'sourceId': source['sourceId'],
          'keyId': source['keyId'],
          'kind': source['kind'],
          'action': action,
          'reason': _sourceReason.text.trim(),
          'expectedRevision': source['revision']
        });
        final updated = await _call('academyDepartmentExternalSourceList', {});
        if (mounted) {
          setState(() {
            _sourcePolicies = _maps(updated['sources']);
            _message = 'سُجل طلب $action بالمراجعة ${result['revision']}. '
                'يحتاج قرارًا من مدير آخر قبل سريان التغيير.';
          });
        }
      });
  Future<void> _decideSource(Map<String, dynamic> source, String action) =>
      _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError(
              'المراجعة تحتاج حق اعتماد القسم، وتمنع مراجعة صاحب الطلب.');
        }
        final result = await _call('academyDepartmentExternalSourceDecision', {
          'sourceId': source['sourceId'],
          'keyId': source['keyId'],
          'kind': source['kind'],
          'action': action,
          'expectedRevision': source['revision']
        });
        final updated = await _call('academyDepartmentExternalSourceList', {});
        if (mounted) {
          setState(() {
            _sourcePolicies = _maps(updated['sources']);
            _message = 'قرار $action للمصدر: ${result['status']}. '
                'أعد تحميل المطابقة لتحديث حالة الإفادات.';
          });
        }
      });
  Future<void> _loadSourceAudit(Map<String, dynamic> source,
          {bool next = false}) =>
      _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError(
              'سجل قرارات المصادر متاح للمسؤول المخوّل بالاعتماد فقط.');
        }
        final key =
            '${source['sourceId']}/${source['keyId']}/${source['kind']}';
        final response = await _call('academyDepartmentExternalSourceAudit', {
          'sourceId': source['sourceId'],
          'keyId': source['keyId'],
          'kind': source['kind'],
          if (next && _sourceAuditCursor != null)
            'afterRevision': _sourceAuditCursor,
        });
        if (mounted) {
          setState(() {
            if (!next || _sourceAuditKey != key) _sourceAuditEvents = [];
            _sourceAuditEvents.addAll(_maps(response['history']));
            _sourceAuditCursor = (response['nextRevision'] as num?)?.toInt();
            _sourceAuditKey = key;
            _message =
                'تم التحقق من سلسلة قرارات المصدر: ${response['integrity']}. '
                'مراجعات: ${response['totalRevisions']}.';
          });
        }
      });
  Future<void> _importSignedSource() => _execute(() async {
        if (!_admin || !_rights.contains('approve')) {
          throw StateError(
              'استقبال الشهادة الموقعة يتطلب صلاحية اعتماد مستقل للقسم.');
        }
        dynamic decoded;
        try {
          decoded = jsonDecode(_signedEnvelope.text.trim());
        } catch (_) {
          throw StateError('محتوى JSON الموقّع غير صحيح.');
        }
        if (decoded is! Map) {
          throw StateError('أدخل مظروفًا رسميًا يحوي statement وsignature.');
        }
        final result = await _call('academyDepartmentExternalImport',
            {'envelope': Map<String, dynamic>.from(decoded)});
        if (mounted) {
          setState(() => _message =
              'تمت مراجعة توقيع المصدر: ${result['status']} — التسلسل: ${result['sequence']}. '
                  'أعد تحميل حالة المطابقة لعرض النتيجة.');
        }
      });
  Widget _fieldWidget(String name) {
    final cancel = _type == 'exception' && _field('action').text == 'cancel';
    if (cancel &&
        const ['startMinute', 'endMinute', 'resourceId', 'newDate']
            .contains(name)) {
      return const SizedBox.shrink();
    }
    final options = choices[name]
        ?.where((choice) =>
            name != 'progress' ||
            (_type == 'plan'
                ? !const ['open', 'closed'].contains(choice)
                : _type == 'review'
                    ? !const ['planned', 'completed'].contains(choice)
                    : true))
        .toList();
    if (options != null) {
      final selected = _field(name).text;
      return AcademyDropdownFormField<String>(
          isExpanded: true,
          key: ValueKey('$_type$name'),
          initialValue: options.contains(selected) ? selected : options.first,
          decoration: InputDecoration(labelText: fieldNames[name] ?? name),
          items: [
            for (final option in options)
              DropdownMenuItem(value: option, child: Text(option))
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() => _field(name).text = value ?? ''));
    }
    return TextField(
        inputFormatters: [LengthLimitingTextInputFormatter(TextLimits.short)],
        controller: _field(name),
        maxLines:
            const ['deliverables', 'finding', 'correctiveAction'].contains(name)
                ? 3
                : 1,
        keyboardType: numericFields.contains(name)
            ? TextInputType.number
            : TextInputType.text,
        decoration: InputDecoration(labelText: fieldNames[name] ?? name),
        onChanged: name == 'action' ? (_) => setState(() {}) : null);
  }

  String _formatMinute(dynamic value) {
    final minute = (value as num?)?.toInt() ?? 0;
    return '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) =>
      AcademySnowScope(builder: _buildContent);

  Widget _buildContent(BuildContext context) {
    return Scaffold(
        appBar: AcademyAppBar(
            title: const Text('إدارة الأقسام التعليمية المؤسسية')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(
              'المؤسسة: ${widget.institutionId} — صلاحياتك: ${_rights.join('، ')}'),
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                      'السجلات المعروضة خادمية ومعتمدة إداريًا بعد مراجعة منفصلة. '
                      'لا تثبت اتصالًا تلقائيًا بنظام SIS أو HR خارجي، ولا تُعد نتائج رسمية للطلاب.'))),
          TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.short)
              ],
              controller: _department,
              decoration: const InputDecoration(
                  labelText: 'معرّف القسم التعليمي المنشور على الخادم')),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('institutions')
                  .doc(widget.institutionId)
                  .collection('academy_catalog')
                  .where('type', isEqualTo: 'department')
                  .limit(150)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const SizedBox.shrink();
                final departments = snapshot.data!.docs
                    .where((d) => d.data()['status'] == 'published');
                return Wrap(spacing: 6, children: [
                  for (final doc in departments.take(20))
                    ActionChip(
                        label: Text(
                            '${doc.data()['title'] ?? doc.id} (${doc.id})'),
                        onPressed: () =>
                            setState(() => _department.text = doc.id))
                ]);
              }),
          Wrap(spacing: 8, children: [
            for (final tab in const [
              'records',
              'batch',
              'calendar',
              'reconcile',
              'operations',
              'rights',
              'audit',
              'roster',
              'sources'
            ])
              if (!const [
                    'reconcile',
                    'operations',
                    'rights',
                    'audit',
                    'roster',
                    'sources'
                  ].contains(tab) ||
                  _admin)
                ChoiceChip(
                    label: Text(switch (tab) {
                      'calendar' => 'التقويم الأكاديمي',
                      'rights' => 'صلاحيات الكادر',
                      'audit' => 'سجل القرارات',
                      'roster' => 'تسجيلات الشعب',
                      'sources' => 'مطابقة SIS / HR',
                      'batch' => 'تعديلات جماعية',
                      'reconcile' => 'تكامل أكاديمي',
                      'operations' => 'التشغيل والنسخ',
                      _ => 'السجلات والمحررات'
                    }),
                    selected: _tab == tab,
                    onSelected: (_) => setState(() => _tab = tab)),
          ]),
          if (_message != null)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: SelectableText(_message!)),
          if (_tab == 'records') ...[
            FilledButton.icon(
                onPressed: _busy ? null : () => _load(),
                icon: const Icon(Icons.cloud_download),
                label: const Text('قراءة السجلات والصلاحيات من الخادم')),
            if (const ['edit', 'schedule', 'enroll'].any(_rights.contains)) ...[
              AcademyDropdownFormField<String>(
                  isExpanded: true,
                  initialValue: _type,
                  decoration:
                      const InputDecoration(labelText: 'نوع السجل / المحرر'),
                  items: [
                    for (final entry in labels.entries)
                      DropdownMenuItem(
                          value: entry.key, child: Text(entry.value))
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                            _type = value ?? 'staff';
                            _blankForm();
                            if (_type == 'review') {
                              _field('progress').text = 'open';
                            }
                          })),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.short)
                  ],
                  controller: _recordId,
                  decoration: const InputDecoration(
                      labelText: 'معرّف السجل الفريد بالإنجليزية')),
              for (final field in fields[_type] ?? const <String>[])
                _fieldWidget(field),
              HorizonFlow(spacing: 8, runSpacing: 8, children: [
                FilledButton(
                    onPressed: _busy || !_rights.contains(_writeRight)
                        ? null
                        : () => _save(),
                    child: Text(_revision == 0
                        ? 'إنشاء مسودة خادمية'
                        : 'حفظ تعديل بانتظار الاعتماد')),
                OutlinedButton(
                    onPressed: _busy ? null : () => setState(_blankForm),
                    child: const Text('إفراغ المحرر')),
                OutlinedButton(
                    onPressed: _busy ? null : _stageDraft,
                    child: const Text('إضافة المحرر إلى دفعة تعديلات')),
              ]),
              if (_revision > 0 && _hasApprovedCurrent) ...[
                TextField(
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(TextLimits.short)
                    ],
                    controller: _retireReason,
                    decoration: const InputDecoration(
                        labelText: 'سبب إيقاف سجل معتمد (10 أحرف على الأقل)')),
                OutlinedButton(
                    onPressed: _busy || !_rights.contains(_writeRight)
                        ? null
                        : () => _save(retire: true),
                    child: const Text('اقتراح إيقاف السجل عبر اعتماد مستقل')),
              ],
            ],
            const Divider(),
            for (final row in _records)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                '${labels[row['type']] ?? row['type']} • ${row['recordId']}',
                                style: Theme.of(context).textTheme.titleSmall),
                            Text(
                                'الحالة: ${row['workflowStatus']} • المراجعة: ${row['revision']}'),
                            Text(
                                'النسخة المعتمدة: ${row['current'] is Map ? (row['current'] as Map)['title'] ?? 'سجل مرتبط' : 'لا يوجد'}'),
                            Wrap(spacing: 8, children: [
                              TextButton(
                                  onPressed: _busy ? null : () => _edit(row),
                                  child: const Text('فتح المحرر')),
                              if (_admin && _rights.contains('approve'))
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () =>
                                            _audit(row['recordId'].toString()),
                                    child: const Text('تدقيق القرارات')),
                              if (_admin &&
                                  row['type'] == 'cohort' &&
                                  row['current'] is Map &&
                                  (row['current'] as Map)['active'] == true)
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _openRoster(
                                            row['recordId'].toString()),
                                    child: const Text('قائمة المسجلين')),
                              if (row['workflowStatus'] == 'draft' &&
                                  _rights.isNotEmpty)
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _decide(row, 'submit'),
                                    child: const Text('تقديم للمراجعة')),
                              if (row['workflowStatus'] == 'submitted' &&
                                  _rights.contains('approve')) ...[
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _decide(row, 'approve'),
                                    child: const Text('اعتماد مستقل')),
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _decide(row, 'reject'),
                                    child: const Text('إعادة للتعديل')),
                              ],
                            ]),
                          ]))),
            if (_cursor != null)
              TextButton(
                  onPressed: _busy ? null : () => _load(next: true),
                  child: const Text('تحميل صفحة سجلات إضافية')),
          ],
          if (_tab == 'batch') ...[
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        'إعداد دفعات الكادر والخطط والشعب والموارد والجداول. كل دفعة تحفظ 1–12 مسودة '
                        'بمعاملة ذرّية؛ اعتماد أي تعديل يبقى قرارًا مستقلًا من مسؤول آخر. '
                        'يمكن إضافة السجل من محرره أو إدخال مصفوفة JSON تستبدل قائمة الانتظار.'))),
            Text('قائمة التعديلات المجهزة: ${_batchQueue.length} من 12'),
            for (final entry in _batchQueue)
              ListTile(
                title: Text(
                    '${labels[entry['type']] ?? entry['type']} • ${entry['recordId']}'),
                subtitle:
                    Text('المراجعة المتوقعة: ${entry['expectedRevision']}'),
                trailing: IconButton(
                    tooltip: 'إزالة من الدفعة',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: _busy
                        ? null
                        : () => setState(() => _batchQueue.remove(entry))),
              ),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.bulk)
                ],
                controller: _bulkJson,
                maxLines: 6,
                minLines: 2,
                decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText:
                        'اختياري: JSON array للدفعة (يتجاوز قائمة الانتظار)')),
            HorizonFlow(spacing: 8, children: [
              OutlinedButton(
                  onPressed: _busy ? null : () => _batch(preview: true),
                  child: const Text('معاينة والتحقق الخادمي بلا حفظ')),
              FilledButton(
                  onPressed: _busy ? null : () => _batch(preview: false),
                  child: const Text('حفظ جميع المسودات ذرّيًا')),
            ]),
            if (_batchPreview.isNotEmpty) ...[
              Text('الدفعة: ${_batchPreview['batchId']} — '
                  '${_batchPreview['preview'] == true ? 'معاينة فقط' : 'تم الحفظ'}'),
              for (final row in _maps(_batchPreview['items']))
                ListTile(
                    title: Text('${row['recordId']} • ${row['type']}'),
                    subtitle:
                        Text('المراجعة ${row['revision']} • ${row['status']}')),
            ],
          ],
          if (_tab == 'reconcile' && _admin) ...[
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        'تدقيق العلاقات بين الشعب والمقررات المنشورة والتسجيلات والسعات والكادر '
                        'والجداول ونتائج التقييم الداخلية المعتمدة ذات بصمة تدقيق صحيحة. '
                        'النتائج المرتبطة بمقرر وشعبة تُطابق التسجيل المعتمد بدقة، '
                        'والنتائج القديمة غير المربوطة تُعلَّم كفجوة تخصيص. '
                        'لا تدخل أنشطة الهاتف أو نتائج LMS غير موثقة في هذا التقرير.'))),
            FilledButton(
                onPressed: _busy ? null : _reconcileDepartment,
                child: const Text('تشغيل المصالحة الأكاديمية المتكاملة')),
            if (_reconciliation.isNotEmpty) ...[
              Text('وقت الفحص: ${_reconciliation['asOf']}'),
              for (final entry in _map(_reconciliation['counts']).entries)
                ListTile(
                    title: Text(entry.key), trailing: Text('${entry.value}')),
              const Divider(),
              Text(
                  'نتائج الشعب بالمقرر — لا تُعرض الدرجات المجمعة لأقل من 5 طلاب ذوي أدلة صالحة',
                  style: Theme.of(context).textTheme.titleMedium),
              for (final outcome in _maps(_reconciliation['courseOutcomes']))
                ListTile(
                  title: Text(
                      'الشعبة: ${outcome['cohortId']} • المقرر: ${outcome['trackId'] ?? 'غير مربوط'}'),
                  subtitle: Text(outcome['status'] == 'available'
                      ? 'النتائج: ${_map(outcome['metrics'])['assessments']} • '
                          'الناجحون: ${_map(outcome['metrics'])['passedAssessments']} • '
                          'المتوسط: ${_map(outcome['metrics'])['averageScore']}'
                      : outcome['status'] == 'suppressed'
                          ? 'محجوبة لحماية الخصوصية (أقل من 5 طلاب)'
                          : 'لا توجد أدلة مقررات مؤهلة'),
                ),
              const Divider(),
              for (final issue in _maps(_reconciliation['issues']))
                ListTile(
                    leading: Icon(issue['severity'] == 'critical'
                        ? Icons.error_outline
                        : Icons.info_outline),
                    title: Text('${issue['code']}'),
                    subtitle: Text('${issue['entityId']}')),
            ],
          ],
          if (_tab == 'operations' && _admin) ...[
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        'النسخ إلى مخزن مستقل يتطلب تهيئة جهة التشغيل لوعاء Storage خاص '
                        'وصلاحيات IAM وسياسة الاحتفاظ والتنبيهات. لا تُنسخ مفاتيح المصادر '
                        'السرية إلى الملفات. الاستعادة لا تحدث تلقائيًا وتخضع لمراجعة.'))),
            FilledButton(
                onPressed: _busy ? null : _loadBackupStatus,
                child: const Text('فحص النسخ الاحتياطي المؤسسي')),
            if (_backupStatus.isNotEmpty) ...[
              Text(
                  'جدولة النسخ: ${_backupStatus['enabled'] == true ? 'مفعلة' : 'غير مفعلة'}'),
              Text('آخر حالة: ${_backupStatus['status']}'),
              Text(
                  'صحة النسخ: ${(_backupStatus['health'] as Map?)?['code'] ?? 'غير متاحة'}'),
              Text(
                  'آخر نجاح: ${_backupStatus['lastSuccessfulAt'] ?? 'لا توجد نسخة مؤكدة'}'),
              Text(
                  'آخر محاولة: ${_backupStatus['lastAttemptAt'] ?? 'لم تُجرَ'}'),
              Text('خطأ: ${_backupStatus['lastErrorCode'] ?? 'لا يوجد'}'),
              SelectableText(
                  'بصمة آخر نسخة: ${_backupStatus['sha256'] ?? 'غير متاحة'}'),
            ],
          ],
          if (_tab == 'calendar') ...[
            Card(
                child: ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: const Text('دورة الحصة والحضور المؤسسي'),
              subtitle: const Text(
                  'تحضير الطلاب من التسجيلات، حضور دفعي، اعتماد مستقل، '
                  'تصحيح وسحب، تنبيهات انتظام وتدقيق محفوظ.'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => AcademyAttendanceScreen(
                      institutionId: widget.institutionId,
                      departmentId: _dept,
                      role: widget.role))),
            )),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _from,
                decoration: const InputDecoration(labelText: 'من YYYY-MM-DD')),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _to,
                decoration: const InputDecoration(
                    labelText: 'إلى YYYY-MM-DD (بحد 31 يومًا)')),
            FilledButton(
                onPressed: _busy ? null : _calendar,
                child: const Text('عرض التقويم المعتمد')),
            for (final holiday in _holidays)
              ListTile(
                  leading: const Icon(Icons.event_busy),
                  title: Text('عطلة: ${holiday['title']}'),
                  subtitle: Text('${holiday['date']}')),
            for (final event in _events)
              ListTile(
                  leading: Icon(event['rescheduled'] == true
                      ? Icons.update
                      : Icons.event_available),
                  title: Text(
                      '${event['date']} • ${_formatMinute(event['startMinute'])} – ${_formatMinute(event['endMinute'])}'),
                  subtitle: Text(
                      'الشعبة: ${event['cohortId']} • المسجلون: ${event['enrolledCount']} '
                      '• الكادر: ${event['staffId']} • القاعة: ${event['resourceId']}'),
                  trailing: _admin
                      ? TextButton(
                          onPressed: _busy
                              ? null
                              : () => _openRoster(event['cohortId'].toString()),
                          child: const Text('الطلاب'))
                      : null),
          ],
          if (_tab == 'rights' && _admin) ...[
            FilledButton(
                onPressed: _busy ? null : _loadGrants,
                child: const Text('قراءة منح الصلاحيات من الخادم')),
            OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _grantUid.clear();
                          _grantRevision = 0;
                          _grantActive = true;
                          _grantRights
                            ..clear()
                            ..add('view');
                        }),
                child: const Text('منح صلاحيات لمستخدم جديد')),
            TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: _grantUid,
                decoration: const InputDecoration(
                    labelText: 'Firebase Auth UID للمسؤول أو المعلم')),
            Text('مراجعة المنح: $_grantRevision (0 لمنح جديد)'),
            SwitchListTile(
                title: const Text('المنح نشطة'),
                value: _grantActive,
                onChanged: (v) => setState(() => _grantActive = v)),
            for (final right in const [
              'view',
              'edit',
              'schedule',
              'enroll',
              'approve',
              'export'
            ])
              CheckboxListTile(
                  title: Text(right),
                  value: _grantRights.contains(right),
                  onChanged: (selected) => setState(() {
                        if (selected == true) {
                          _grantRights.add(right);
                          _grantRights.add('view');
                        } else if (right == 'view') {
                          _grantRights.clear();
                        } else {
                          _grantRights.remove(right);
                        }
                      })),
            FilledButton(
                onPressed: _busy ? null : _saveGrant,
                child: const Text('طلب تعديل الصلاحيات لاعتماد مدير آخر')),
            for (final grant in _grants)
              Card(
                  child: Column(children: [
                ListTile(
                    title: Text(
                        '${grant['userUid']} • ${grant['active'] == true ? 'نشط' : 'معطل'}'),
                    subtitle: Text(
                        'النافذ: ${(grant['rights'] as List? ?? []).join('، ')}\n'
                        'حالة الطلب: ${grant['workflowStatus']} • المراجعة: ${grant['revision']}'),
                    trailing: TextButton(
                        onPressed: () => _editGrant(grant),
                        child: const Text('عرض/تعديل'))),
                if (grant['workflowStatus'] == 'submitted') ...[
                  Text(
                      'المقترح: ${grant['pending'] is Map ? ((_map(grant['pending'])['rights'] as List? ?? []).join('، ')) : 'لا يوجد'}'),
                  HorizonFlow(spacing: 8, children: [
                    TextButton(
                        onPressed: _busy
                            ? null
                            : () => _grantDecision(grant, 'approve'),
                        child: const Text('اعتماد مستقل للمنح')),
                    TextButton(
                        onPressed: _busy
                            ? null
                            : () => _grantDecision(grant, 'reject'),
                        child: const Text('رفض طلب المنح')),
                  ]),
                ],
              ])),
          ],
          if (_tab == 'audit' && _admin) ...[
            Text('سجل: ${_auditRecord ?? 'اختر سجلًا من تبويب المحررات'}'),
            Text('تحقق البصمة الأحدث: ${_auditIntegrity ?? 'غير محمل'}'),
            for (final event in _auditEvents)
              ListTile(
                  title:
                      Text('مراجعة ${event['revision']} • ${event['action']}'),
                  subtitle: Text(
                      'الحساب: ${event['actorUid']} • من ${event['previousStatus']} إلى ${event['newStatus']}\n'
                      'البصمة: ${event['digest']}'),
                  isThreeLine: true),
            if (_nextAuditRevision != null && _auditRecord != null)
              TextButton(
                  onPressed:
                      _busy ? null : () => _audit(_auditRecord!, next: true),
                  child: const Text('تحميل صفحة تدقيق إضافية')),
          ],
          if (_tab == 'roster' && _admin) ...[
            Text(
                'التسجيلات الداخلية المعتمدة للشعبة: ${_rosterCohort ?? 'اختر شعبة'}'),
            const Text(
                'هذه قائمة إدارية مقيدة. التوثيق الخارجي يظهر لكل طالب على حدة؛ '
                'لا يعني وجود توقيع خارجي إثبات التحصيل أو نجاح الطالب.'),
            for (final student in _roster)
              ListTile(
                  title: Text('الطالب: ${student['studentUid']}'),
                  subtitle: Text(
                      'تسجيل: ${student['enrolledOn']} • المرجع: ${student['sourceReference']} '
                      '• السجل: ${student['enrollmentId']}\n'
                      '${sourceStates[(student['provenance'] as Map?)?['status']] ?? 'غير متحقق'}')),
          ],
          if (_tab == 'sources' && _admin) ...[
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        'المطابقة تجمع الاعتماد الإداري الداخلي المستقل مع شهادة خارجية موقعة '
                        'من مفتاح SIS/HR مُثبت في إعدادات الخادم ومفعّل بقرار مديرين مستقلين. '
                        'مجرد إدخال مرجع إداري '
                        'أو نشاط الطالب المحلي لا يصنع إثباتًا خارجيًا أو شهادة إنجاز.'))),
            FilledButton.icon(
                onPressed: _busy ? null : _loadSources,
                icon: const Icon(Icons.verified_user),
                label: const Text('فحص سجلات الكادر والطلاب ومصادرها')),
            Text(_externalProvisioned
                ? 'توجد سياسة ثقة مصادر مضبوطة على الخادم.'
                : 'لم يتم تأكيد وجود مفاتيح وموافقات SIS/HR على الخادم.'),
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        'تُسحب تحديثات SIS/HR تلقائيًا فقط عندما يهيّئ مشغّل الخدمة '
                        'موصل HTTPS ومفتاح المصدر والتفويض وحساب الخدمة، ويشغّل الجدولة. '
                        'لا تُمكّن هذه الشاشة تنزيل درجات أو إثبات إنجاز الطلاب.'))),
            Text(
                'مزامنة المصادر الخارجية: ${_externalSyncEnabled ? 'جدولة مفعّلة' : 'غير مفعّلة'}'),
            if (_externalSyncSources.isEmpty)
              const Text('لا توجد وصلات SIS/HR مهيّأة لهذا القسم. '
                  'يتطلب الربط الحي إعدادًا آمنًا لدى مشغّل الخدمة.'),
            for (final item in _externalSyncSources)
              Card(
                  child: ListTile(
                      leading: Icon(item['status'] == 'success'
                          ? Icons.cloud_done
                          : item['status'] == 'error'
                              ? Icons.cloud_off
                              : Icons.cloud_queue),
                      title: Text(
                          '${item['kind'] == 'enrollment' ? 'SIS' : 'HR'} • ${item['sourceId']}'),
                      subtitle: Text('الحالة: ${item['status']} • '
                          'وقت آخر تشغيل: ${item['lastRunAt'] ?? 'لم تُشغّل'}\n'
                          'مستوردة: ${item['lastApplied'] ?? 0} • مكررة آمنًا: '
                          '${item['lastReplayed'] ?? 0} • رقم التدقيق: ${item['receiptRevision'] ?? 0}\n'
                          'رمز الخطأ: ${item['lastErrorCode'] ?? '—'}'),
                      isThreeLine: true)),
            const Divider(),
            const Text(
                'حوكمة المصادر الرسمية المثبتة على الخادم؛ لا يمكن إنشاء مفتاح '
                'SIS/HR من هذه الواجهة. يلزم مدير لإرسال الطلب ومدير آخر لاعتماده. '
                'تعطيل المصدر يسقط حالة المطابقة تلقائيًا دون حذف الأدلة الأصلية.'),
            TextField(
              inputFormatters: [
                LengthLimitingTextInputFormatter(TextLimits.long)
              ],
              controller: _sourceReason,
              maxLines: 2,
              decoration: const InputDecoration(
                  labelText: 'سبب طلب التفعيل أو التعطيل (10 أحرف على الأقل)'),
            ),
            for (final source in _sourcePolicies)
              Card(
                  child: Column(children: [
                ListTile(
                    title: Text(
                        '${source['kind'] == 'enrollment' ? 'SIS — الطلاب' : 'HR — الكادر'} '
                        '• ${source['sourceId']}'),
                    subtitle: Text('معرّف المفتاح: ${source['keyId']} • '
                        'التفويض: ${source['authorizationRef']}\n'
                        'الحالة: ${source['active'] == true ? 'معتمد وفعال' : 'غير فعال'} • '
                        'المسار: ${source['workflowStatus']} • المراجعة: ${source['revision']}\n'
                        'انتهاء التفويض: ${source['validUntil']} • '
                        'المفتاح التشغيلي: ${source['environmentEnabled'] == true ? 'نشط' : 'مُعطل'}'),
                    isThreeLine: true),
                if (source['pending'] is Map)
                  Text(
                      'طلب معلق: ${(_map(source['pending']))['active'] == true ? 'تفعيل' : 'تعطيل'} '
                      '• السبب: ${(_map(source['pending']))['reason']} '
                      '• صاحب الطلب: ${source['lastEditorUid']}'),
                if (_rights.contains('approve') &&
                    source['environmentEnabled'] == true) ...[
                  if (source['workflowStatus'] == 'submitted')
                    HorizonFlow(spacing: 8, children: [
                      TextButton(
                          onPressed: _busy
                              ? null
                              : () => _decideSource(source, 'approve'),
                          child: const Text('اعتماد مدير مستقل')),
                      TextButton(
                          onPressed: _busy
                              ? null
                              : () => _decideSource(source, 'reject'),
                          child: const Text('رفض الطلب')),
                    ])
                  else
                    HorizonFlow(spacing: 8, children: [
                      if (source['active'] != true)
                        TextButton(
                            onPressed: _busy
                                ? null
                                : () => _proposeSource(source, 'enable'),
                            child: const Text('طلب تفعيل المصدر')),
                      if (source['active'] == true)
                        TextButton(
                            onPressed: _busy
                                ? null
                                : () => _proposeSource(source, 'disable'),
                            child: const Text('طلب تعطيل المصدر')),
                    ]),
                ],
                if (_rights.contains('approve'))
                  TextButton.icon(
                      onPressed: _busy ? null : () => _loadSourceAudit(source),
                      icon: const Icon(Icons.history),
                      label: const Text('عرض سجل تفعيل المصدر وسلسلة البصمات')),
                if (_rights.contains('approve') && source['active'] == true)
                  TextButton.icon(
                      onPressed:
                          _busy ? null : () => _selectIdentitySource(source),
                      icon: const Icon(Icons.manage_accounts),
                      label: const Text('إدارة مطابقة هويات هذا المصدر')),
              ])),
            if (_sourceAuditKey != null) ...[
              const Divider(),
              Text('تدقيق قرارات المصدر: $_sourceAuditKey'),
              for (final event in _sourceAuditEvents)
                ListTile(
                    title: Text(
                        'المراجعة ${event['revision']} • ${event['action']} '
                        '• ${event['active'] == true ? 'فعال' : 'غير فعال'}'),
                    subtitle:
                        Text('المنفذ: ${event['actorUid']} • ${event['at']}\n'
                            'السبب: ${event['reason'] ?? '—'}\n'
                            'البصمة: ${event['digest']}'),
                    isThreeLine: true),
              if (_sourceAuditCursor != null)
                TextButton(
                    onPressed: _busy
                        ? null
                        : () {
                            final parts = _sourceAuditKey!.split('/');
                            final source = _sourcePolicies.firstWhere((p) =>
                                p['sourceId'] == parts[0] &&
                                p['keyId'] == parts[1] &&
                                p['kind'] == parts[2]);
                            _loadSourceAudit(source, next: true);
                          },
                    child: const Text('تحميل المزيد من قرارات المصدر')),
            ],
            if (_sourcePolicies.isEmpty)
              const Text('لا توجد مصادر SIS/HR مثبتة لهذا القسم؛ '
                  'تحتاج المؤسسة إلى تهيئة المفتاح العام والتفويض خارج التطبيق.'),
            if (_rights.contains('approve')) ...[
              const Divider(),
              const Text(
                  'مطابقة الهوية المؤسسية: ربط معرّف حساب الأكاديمية بالمعرّف '
                  'الصادر عن SIS/HR. يقدّم مدير الطلب ويعتمده مدير آخر. '
                  'مرجع مراجعة الهوية وحده لا يثبت ملكية النظام الخارجي للمعرّف.'),
              if (_selectedIdentitySource != null)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  'المصدر: ${_selectedIdentitySource!['sourceId']} '
                                  '• ${_selectedIdentitySource!['kind']} '
                                  '• المفتاح ${_selectedIdentitySource!['keyId']}'),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: _identityUid,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'معرّف حساب الطالب/الموظف (UID)')),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: _identityExternal,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'المعرّف الرسمي للشخص لدى SIS/HR')),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.short)
                                  ],
                                  controller: _identityEvidence,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'مرجع إثبات مطابقة الهوية المعتمد')),
                              TextField(
                                  inputFormatters: [
                                    LengthLimitingTextInputFormatter(
                                        TextLimits.long)
                                  ],
                                  controller: _identityReason,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                      labelText:
                                          'مبرر القرار (15 حرفًا على الأقل)')),
                              Text('المراجعة الحالية: $_identityRevision'),
                              HorizonFlow(spacing: 8, children: [
                                FilledButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _proposeIdentity('link'),
                                    child: const Text('تقديم طلب ربط الهوية')),
                                if (_identityRevision > 0)
                                  OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _proposeIdentity('unlink'),
                                      child:
                                          const Text('تقديم طلب سحب المطابقة')),
                              ]),
                            ]))),
              for (final link in _identityLinks)
                Card(
                    child: Column(children: [
                  ListTile(
                      title: Text(
                          '${link['kind'] == 'enrollment' ? 'طالب' : 'موظف'}: '
                          '${link['subjectUid']} ↔ ${link['externalPersonId']}'),
                      subtitle: Text(
                          'المصدر: ${link['sourceId']} • المفتاح: ${link['keyId']}\n'
                          'الربط: ${link['active'] == true ? 'فعال' : 'غير فعال'} • '
                          'القرار: ${link['workflowStatus']} • المراجعة: ${link['revision']}\n'
                          'مرجع الهوية: ${link['evidenceReference'] ?? '—'}'),
                      isThreeLine: true),
                  Wrap(spacing: 8, children: [
                    TextButton(
                        onPressed: _busy ? null : () => _editIdentity(link),
                        child: const Text('تعديل طلب الربط/السحب')),
                    if (link['workflowStatus'] == 'submitted') ...[
                      TextButton(
                          onPressed: _busy
                              ? null
                              : () => _decideIdentity(link, 'approve'),
                          child: const Text('اعتماد مدير مستقل')),
                      TextButton(
                          onPressed: _busy
                              ? null
                              : () => _decideIdentity(link, 'reject'),
                          child: const Text('رفض المطابقة')),
                    ],
                    TextButton(
                        onPressed:
                            _busy ? null : () => _loadIdentityAudit(link),
                        child: const Text('سجل المراجعات وسلامة البصمات')),
                  ]),
                ])),
              if (_identityAuditKey != null) ...[
                Text('سجل تدقيق الهوية: $_identityAuditKey'),
                for (final event in _identityAuditEvents)
                  ListTile(
                      title: Text(
                          'المراجعة ${event['revision']} • ${event['action']}'),
                      subtitle:
                          Text('المنفذ: ${event['actorUid']} • ${event['at']}\n'
                              'البصمة: ${event['digest']}'),
                      isThreeLine: true),
                if (_identityAuditCursor != null)
                  TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              final parts = _identityAuditKey!.split('/');
                              final link = _identityLinks.firstWhere((row) =>
                                  row['sourceId'] == parts[0] &&
                                  row['keyId'] == parts[1] &&
                                  row['kind'] == parts[2] &&
                                  row['subjectUid'] == parts[3]);
                              _loadIdentityAudit(link, next: true);
                            },
                      child: const Text('تحميل صفحات تدقيق الهوية التالية')),
              ],
            ],
            const Divider(),
            if (_sourceSummary.isNotEmpty)
              HorizonFlow(spacing: 10, children: [
                for (final entry in _sourceSummary.entries)
                  HorizonInfoChip(
                      label: Text(
                          '${sourceStates[entry.key] ?? entry.key}: ${entry.value}')),
              ]),
            for (final row in _sourceRecords)
              Card(
                  child: ListTile(
                      title: Text(
                          '${row['kind'] == 'enrollment' ? 'تسجيل الطالب' : 'كادر'}: ${row['recordId']}'),
                      subtitle: Text(
                          '${sourceStates[(row['provenance'] as Map?)?['status']] ?? 'غير متحقق'}\n'
                          'الاعتماد الداخلي: ${row['internalStatus']} • المراجعة: ${row['internalRevision'] ?? '—'}\n'
                          'المصادر: ${((row['provenance'] as Map?)?['sources'] as List? ?? []).map((s) => '${(s as Map)['sourceId']} (${s['status']})').join('، ')}'),
                      isThreeLine: true)),
            if (_rights.contains('approve')) ...[
              const Divider(),
              const Text('استيراد إفادة خارجية موقعة (JSON). '
                  'الاستيراد مرفوض ما لم تجهّز المؤسسة مفتاح المصدر وتفويضه على الخادم.'),
              TextField(
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(TextLimits.long)
                  ],
                  controller: _signedEnvelope,
                  maxLines: 7,
                  decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'المظروف: statement وsignature')),
              FilledButton(
                  onPressed: _busy ? null : _importSignedSource,
                  child:
                      const Text('التحقق من توقيع SIS/HR وربط الإفادة بالسجل')),
            ],
          ],
        ]));
  }
}
