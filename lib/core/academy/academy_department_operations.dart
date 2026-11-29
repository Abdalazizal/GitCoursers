import '../export/safe_csv.dart';
import 'dart:convert';

/// Offline department operations. These records are plans, not authoritative
/// student outcomes, employee contracts or institutional approvals.
class AcademyDepartmentOperations {
  static const key = 'academy_department_operations_v1';
  static const revisionsKey = 'academy_department_operations_revisions_v1';
  static const maxRecords = 2000;
  static const maxRevisions = 25;
  static const types = ['staff', 'resource', 'plan', 'review', 'session'];
  static const typeNames = {
    'staff': 'الكادر والمسؤوليات',
    'resource': 'الموارد والقاعات',
    'plan': 'خطط القسم',
    'review': 'مراجعات الجودة',
    'session': 'الجلسات والجدول',
  };
  static const statuses = <String, List<String>>{
    'staff': ['active', 'inactive'],
    'resource': ['available', 'unavailable'],
    'plan': ['draft', 'in_progress', 'completed'],
    'review': ['open', 'in_progress', 'closed'],
    'session': ['planned', 'active', 'cancelled'],
  };
  static const statusNames = {
    'active': 'نشط',
    'inactive': 'غير نشط',
    'available': 'متاح',
    'unavailable': 'غير متاح',
    'draft': 'مسودة',
    'in_progress': 'قيد التنفيذ',
    'completed': 'مكتمل محليًا',
    'open': 'مفتوح',
    'closed': 'مغلق محليًا',
    'planned': 'مخطط',
    'cancelled': 'ملغي',
  };
  static const staffRoles = ['head', 'teacher', 'coordinator', 'advisor'];
  static const resourceKinds = ['classroom', 'lab', 'equipment', 'online'];
  static const currencies = ['YER', 'USD', 'SAR']; // UI suggestions only.
  static const fieldNames = <String, String>{
    'id': 'معرف السجل',
    'type': 'نوع السجل',
    'departmentId': 'معرف القسم',
    'title': 'العنوان',
    'status': 'الحالة',
    'notes': 'ملاحظات',
    'schemaVersion': 'إصدار البنية',
    'role': 'المسؤولية',
    'weeklyCapacityHours': 'الحد الأسبوعي بالساعات',
    'kind': 'نوع المورد',
    'quantity': 'إجمالي الوحدات',
    'availableUnits': 'الوحدات المتاحة',
    'capacityStudents': 'سعة الطلاب',
    'location': 'الموقع',
    'startDate': 'تاريخ البداية',
    'endDate': 'تاريخ النهاية',
    'plannedHours': 'الساعات المخططة',
    'budgetAmount': 'الميزانية التقديرية',
    'currency': 'العملة',
    'deliverables': 'المخرجات',
    'ownerStaffId': 'المسؤول',
    'reviewedOn': 'تاريخ التدقيق',
    'dueDate': 'موعد الإجراء',
    'score': 'درجة التدقيق',
    'finding': 'نتيجة الفحص',
    'correctiveAction': 'الإجراء التصحيحي',
    'weekday': 'اليوم الأسبوعي',
    'startMinute': 'بداية الجلسة',
    'endMinute': 'نهاية الجلسة',
    'staffId': 'المدرس',
    'resourceId': 'المورد',
    'specializationId': 'التخصص',
    'plannedStudents': 'المقاعد المخططة',
  };

  static const _baseFields = <String>{
    'id',
    'type',
    'departmentId',
    'title',
    'status',
    'notes',
    'createdAt',
    'updatedAt',
    'schemaVersion',
  };
  static const _typeFields = <String, Set<String>>{
    'staff': {'role', 'weeklyCapacityHours'},
    'resource': {
      'kind',
      'quantity',
      'availableUnits',
      'capacityStudents',
      'location'
    },
    'plan': {
      'startDate',
      'endDate',
      'plannedHours',
      'budgetAmount',
      'currency',
      'deliverables',
      'ownerStaffId'
    },
    'review': {
      'reviewedOn',
      'dueDate',
      'score',
      'finding',
      'correctiveAction',
      'ownerStaffId'
    },
    'session': {
      'weekday',
      'startMinute',
      'endMinute',
      'staffId',
      'resourceId',
      'specializationId',
      'plannedStudents'
    },
  };

  static Map<String, dynamic> create(
      {required String id,
      required String type,
      required String departmentId,
      required String title,
      DateTime? now}) {
    if (!types.contains(type)) throw ArgumentError.value(type, 'type');
    final date = now ?? DateTime.now();
    final stamp = date.toUtc().toIso8601String();
    final firstDay =
        DateTime.utc(date.year, 1, 1).toIso8601String().substring(0, 10);
    final lastDay =
        DateTime.utc(date.year, 12, 31).toIso8601String().substring(0, 10);
    final today = date.toUtc().toIso8601String().substring(0, 10);
    return {
      'schemaVersion': 1,
      'id': id,
      'type': type,
      'departmentId': departmentId,
      'title': title.trim(),
      'status': statuses[type]!.first,
      'notes': '',
      'createdAt': stamp,
      'updatedAt': stamp,
      if (type == 'staff') ...{'role': 'teacher', 'weeklyCapacityHours': 30},
      if (type == 'resource') ...{
        'kind': 'classroom',
        'quantity': 1,
        'availableUnits': 1,
        'capacityStudents': 30,
        'location': ''
      },
      if (type == 'plan') ...{
        'startDate': firstDay,
        'endDate': lastDay,
        'plannedHours': 1,
        'budgetAmount': 0,
        'currency': 'YER',
        'deliverables': '',
        'ownerStaffId': null
      },
      if (type == 'review') ...{
        'reviewedOn': today,
        'dueDate': lastDay,
        'score': 0,
        'finding': '',
        'correctiveAction': '',
        'ownerStaffId': null
      },
      if (type == 'session') ...{
        'weekday': 1,
        'startMinute': 480,
        'endMinute': 540,
        'staffId': '',
        'resourceId': '',
        'specializationId': '',
        'plannedStudents': 1
      },
    };
  }

  static bool _date(Object? value) {
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return false;
    }
    final parts = value.split('-').map(int.parse).toList();
    final date = DateTime.utc(parts[0], parts[1], parts[2]);
    return date.toIso8601String().startsWith(value);
  }

  static bool _int(Object? value, int min, int max) =>
      value is int && value >= min && value <= max;

  static List<String> validate(
      List<Map<String, dynamic>> rows, List<Map<String, dynamic>> nodes) {
    if (rows.length > maxRecords) {
      return ['تجاوز عدد سجلات تشغيل الأقسام الحد الأقصى'];
    }
    final errors = <String>[];
    final ids = <String>{};
    final nodeById = {for (final node in nodes) node['id']: node};
    final byId = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final id = row['id'];
      if (id is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(id) ||
          !ids.add(id)) {
        errors.add('معرّف سجل تشغيلي مفقود أو مكرر');
        continue;
      }
      byId[id] = row;
      final type = row['type'];
      if (!types.contains(type)) {
        errors.add('نوع سجل تشغيلي غير مدعوم: $id');
        continue;
      }
      final allowed = {..._baseFields, ..._typeFields[type]!};
      if (row.keys.any((key) => !allowed.contains(key))) {
        errors.add('حقل تشغيلي غير مدعوم: $id');
      }
      if (row['schemaVersion'] != 1 ||
          row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          (row['title'] as String).length > 180 ||
          row['notes'] is! String ||
          (row['notes'] as String).length > 2000 ||
          !statuses[type]!.contains(row['status']) ||
          DateTime.tryParse(row['createdAt']?.toString() ?? '') == null ||
          DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null) {
        errors.add('حقول تعريف أو حالة غير صالحة: $id');
      }
      final department = nodeById[row['departmentId']];
      if (department == null || department['type'] != 'department') {
        errors.add('قسم تعليمي غير موجود: $id');
      } else if (department['archived'] == true &&
          !const {'inactive', 'unavailable', 'completed', 'closed', 'cancelled'}
              .contains(row['status'])) {
        errors.add('لا تُفعّل سجلًا ضمن قسم مؤرشف: $id');
      }
      if (type == 'staff' &&
          (!staffRoles.contains(row['role']) ||
              !_int(row['weeklyCapacityHours'], 0, 60))) {
        errors.add('بيانات عضو الكادر غير صالحة: $id');
      }
      if (type == 'resource' &&
          (!resourceKinds.contains(row['kind']) ||
              !_int(row['quantity'], 1, 1000) ||
              !_int(row['availableUnits'], 0, 1000) ||
              (row['availableUnits'] is int &&
                  row['quantity'] is int &&
                  row['availableUnits'] > row['quantity']) ||
              !_int(row['capacityStudents'], 0, 10000) ||
              row['location'] is! String ||
              (row['location'] as String).length > 180)) {
        errors.add('المورد أو سعته غير صالحين: $id');
      }
      if (type == 'plan' &&
          (!_date(row['startDate']) ||
              !_date(row['endDate']) ||
              (row['startDate'] is String &&
                  row['endDate'] is String &&
                  (row['startDate'] as String)
                          .compareTo(row['endDate'] as String) >
                      0) ||
              !_int(row['plannedHours'], 1, 100000) ||
              !_int(row['budgetAmount'], 0, 1000000000) ||
              row['currency'] is! String ||
              !RegExp(r'^[A-Z]{3}$').hasMatch(row['currency'] as String) ||
              row['deliverables'] is! String ||
              (row['deliverables'] as String).length > 2000 ||
              (row['status'] == 'completed' &&
                  (row['deliverables'] as String).trim().isEmpty))) {
        errors.add('الخطة أو مخرجاتها غير صالحة: $id');
      }
      if (type == 'review' &&
          (!_date(row['reviewedOn']) ||
              !_date(row['dueDate']) ||
              !_int(row['score'], 0, 100) ||
              row['finding'] is! String ||
              (row['finding'] as String).length > 2000 ||
              row['correctiveAction'] is! String ||
              (row['correctiveAction'] as String).length > 2000 ||
              (row['status'] == 'closed' &&
                  (row['correctiveAction'] as String).trim().isEmpty))) {
        errors.add('مراجعة الجودة أو إغلاقها غير صالحين: $id');
      }
      if (type == 'session' &&
          (!_int(row['weekday'], 1, 7) ||
              !_int(row['startMinute'], 0, 1439) ||
              !_int(row['endMinute'], 1, 1440) ||
              (row['startMinute'] is int &&
                  row['endMinute'] is int &&
                  row['endMinute'] <= row['startMinute']) ||
              !_int(row['plannedStudents'], 1, 10000))) {
        errors.add('يوم أو وقت أو عدد الجلسة غير صالح: $id');
      }
    }
    // Resolve references and protect scheduled staff, resources and rooms.
    final workload = <String, int>{};
    final liveSessions = <Map<String, dynamic>>[];
    for (final row in rows) {
      final type = row['type'], id = row['id'], dept = row['departmentId'];
      if (type == 'plan' || type == 'review') {
        final owner = row['ownerStaffId'];
        if (owner != null &&
            (owner is! String ||
                byId[owner]?['type'] != 'staff' ||
                byId[owner]?['departmentId'] != dept)) {
          errors.add('مسؤول الخطة أو المراجعة غير صالح: $id');
        }
      }
      if (type != 'session') continue;
      final staff = byId[row['staffId']];
      final resource = byId[row['resourceId']];
      final spec = nodeById[row['specializationId']];
      if (staff?['type'] != 'staff' ||
          staff?['departmentId'] != dept ||
          resource?['type'] != 'resource' ||
          resource?['departmentId'] != dept ||
          spec?['type'] != 'discipline' ||
          spec?['departmentId'] != dept) {
        errors.add('روابط الجلسة بالقسم/الكادر/القاعة/التخصص غير صالحة: $id');
        continue;
      }
      if (row['status'] == 'cancelled') continue;
      final activeResource = resource!;
      if (staff?['status'] != 'active' ||
          !const ['teacher', 'head'].contains(staff?['role']) ||
          activeResource['status'] != 'available' ||
          activeResource['availableUnits'] is! int ||
          activeResource['availableUnits'] < 1 ||
          !const ['classroom', 'lab', 'online']
              .contains(activeResource['kind']) ||
          (activeResource['kind'] != 'online' &&
              (activeResource['capacityStudents'] is! int ||
                  (row['plannedStudents'] is int &&
                      row['plannedStudents'] >
                          activeResource['capacityStudents']))) ||
          spec?['archived'] == true) {
        errors.add('جلسة تعتمد على كادر/قاعة/تخصص غير متاح: $id');
      }
      if (row['startMinute'] is int && row['endMinute'] is int) {
        workload.update(
            staff!['id'] as String,
            (minutes) =>
                minutes +
                (row['endMinute'] as int) -
                (row['startMinute'] as int),
            ifAbsent: () =>
                (row['endMinute'] as int) - (row['startMinute'] as int));
      }
      liveSessions.add(row);
    }
    for (final entry in workload.entries) {
      final weekly = byId[entry.key]?['weeklyCapacityHours'];
      if (weekly is int && entry.value > weekly * 60) {
        errors.add('تجاوز العبء الأسبوعي المخطط للكادر: ${entry.key}');
      }
    }
    for (var i = 0; i < liveSessions.length; i++) {
      final a = liveSessions[i];
      if (a['startMinute'] is! int || a['endMinute'] is! int) continue;
      for (var j = i + 1; j < liveSessions.length; j++) {
        final b = liveSessions[j];
        if (a['weekday'] != b['weekday'] ||
            b['startMinute'] is! int ||
            b['endMinute'] is! int ||
            a['startMinute'] >= b['endMinute'] ||
            b['startMinute'] >= a['endMinute']) {
          continue;
        }
        if (a['staffId'] == b['staffId']) {
          errors.add('تعارض جلسات الكادر: ${a['id']} و${b['id']}');
        }
        if (a['resourceId'] == b['resourceId']) {
          errors.add('تعارض قاعات الجلسات: ${a['id']} و${b['id']}');
        }
      }
    }
    return errors;
  }

  static String? firstIssue(
      List<Map<String, dynamic>> records, List<Map<String, dynamic>> nodes) {
    final issues = validate(records, nodes);
    return issues.isEmpty ? null : issues.first;
  }

  static Map<String, dynamic> summary(List<Map<String, dynamic>> records,
      List<Map<String, dynamic>> nodes, String departmentId,
      {DateTime? today}) {
    final rows =
        records.where((r) => r['departmentId'] == departmentId).toList();
    final current =
        (today ?? DateTime.now()).toUtc().toIso8601String().substring(0, 10);
    int count(String type) => rows.where((r) => r['type'] == type).length;
    final sessions = rows
        .where((r) => r['type'] == 'session' && r['status'] != 'cancelled')
        .toList();
    final planBudgetByCurrency = <String, int>{};
    for (final plan in rows.where((r) => r['type'] == 'plan')) {
      if (plan['currency'] is String && plan['budgetAmount'] is int) {
        planBudgetByCurrency.update(plan['currency'] as String,
            (amount) => amount + (plan['budgetAmount'] as int),
            ifAbsent: () => plan['budgetAmount'] as int);
      }
    }
    return {
      'scope': 'local_planning_only',
      'verifiedInstitutionally': false,
      'departmentId': departmentId,
      'staff': count('staff'),
      'activeStaff': rows
          .where((r) => r['type'] == 'staff' && r['status'] == 'active')
          .length,
      'resources': count('resource'),
      'availableResources': rows
          .where((r) => r['type'] == 'resource' && r['status'] == 'available')
          .length,
      'plans': count('plan'),
      'completedPlans': rows
          .where((r) => r['type'] == 'plan' && r['status'] == 'completed')
          .length,
      'overduePlans': rows
          .where((r) =>
              r['type'] == 'plan' &&
              r['status'] != 'completed' &&
              r['endDate'] is String &&
              (r['endDate'] as String).compareTo(current) < 0)
          .length,
      'plannedBudgetByCurrency': planBudgetByCurrency,
      'reviews': count('review'),
      'openReviews': rows
          .where((r) => r['type'] == 'review' && r['status'] != 'closed')
          .length,
      'overdueReviews': rows
          .where((r) =>
              r['type'] == 'review' &&
              r['status'] != 'closed' &&
              r['dueDate'] is String &&
              (r['dueDate'] as String).compareTo(current) < 0)
          .length,
      'sessions': sessions.length,
      'plannedStudentSeats': sessions.fold<int>(
          0,
          (sum, r) =>
              sum +
              (r['plannedStudents'] is int ? r['plannedStudents'] as int : 0)),
      'weeklyScheduledMinutes': sessions.fold<int>(
          0,
          (sum, r) =>
              sum +
              ((r['endMinute'] is int && r['startMinute'] is int)
                  ? (r['endMinute'] as int) - (r['startMinute'] as int)
                  : 0)),
      'issues': validate(rows, nodes).length,
    };
  }

  static const weekdayNames = {
    1: 'الإثنين',
    2: 'الثلاثاء',
    3: 'الأربعاء',
    4: 'الخميس',
    5: 'الجمعة',
    6: 'السبت',
    7: 'الأحد',
  };

  /// Planned weekly load of each staff member of [departmentId]: scheduled
  /// (not cancelled) session minutes against `weeklyCapacityHours`.
  /// Highest utilisation first; staff without sessions are listed with 0.
  static List<Map<String, dynamic>> staffWorkload(
      List<Map<String, dynamic>> records, String departmentId) {
    final rows = records.where((r) => r['departmentId'] == departmentId);
    final staff = {
      for (final r in rows.where((r) => r['type'] == 'staff'))
        r['id'].toString(): r
    };
    final minutes = <String, int>{}, sessions = <String, int>{};
    final days = <String, Set<int>>{};
    for (final s in rows
        .where((r) => r['type'] == 'session' && r['status'] != 'cancelled')) {
      final id = s['staffId']?.toString();
      if (id == null || !staff.containsKey(id)) continue;
      final start = s['startMinute'], end = s['endMinute'];
      if (start is int && end is int && end > start) {
        minutes.update(id, (m) => m + end - start, ifAbsent: () => end - start);
      }
      sessions.update(id, (n) => n + 1, ifAbsent: () => 1);
      if (s['weekday'] is int) {
        days.putIfAbsent(id, () => <int>{}).add(s['weekday'] as int);
      }
    }
    final out = [
      for (final entry in staff.entries)
        () {
          final capacity = entry.value['weeklyCapacityHours'];
          final capacityMinutes = capacity is int ? capacity * 60 : null;
          final planned = minutes[entry.key] ?? 0;
          return <String, dynamic>{
            'staffId': entry.key,
            'title': entry.value['title']?.toString() ?? entry.key,
            'role': entry.value['role'],
            'status': entry.value['status'],
            'plannedMinutes': planned,
            'capacityMinutes': capacityMinutes,
            'sessions': sessions[entry.key] ?? 0,
            'weekdays': (days[entry.key]?.toList() ?? <int>[])..sort(),
            'utilization': capacityMinutes == null || capacityMinutes == 0
                ? null
                : (100 * planned / capacityMinutes).round(),
            'overCapacity':
                capacityMinutes != null && planned > capacityMinutes,
          };
        }()
    ];
    out.sort((a, b) {
      final ua = a['utilization'] as int? ?? -1,
          ub = b['utilization'] as int? ?? -1;
      final byUse = ub.compareTo(ua);
      return byUse != 0
          ? byUse
          : (a['title'] as String).compareTo(b['title'] as String);
    });
    return out;
  }

  static String jsonReport(List<Map<String, dynamic>> records,
          List<Map<String, dynamic>> nodes, String departmentId) =>
      const JsonEncoder.withIndent('  ').convert({
        'schema': 'shca-department-operations-report-v1',
        'summary': summary(records, nodes, departmentId),
        'records':
            records.where((r) => r['departmentId'] == departmentId).toList(),
      });

  static String csvReport(
      List<Map<String, dynamic>> records, String departmentId) {
    String safe(Object? value) => SafeCsv.cell(value);
    const columns = [
      'id',
      'type',
      'title',
      'status',
      'departmentId',
      'notes',
      'role',
      'weeklyCapacityHours',
      'kind',
      'quantity',
      'availableUnits',
      'capacityStudents',
      'location',
      'startDate',
      'endDate',
      'plannedHours',
      'budgetAmount',
      'currency',
      'deliverables',
      'reviewedOn',
      'dueDate',
      'score',
      'finding',
      'correctiveAction',
      'ownerStaffId',
      'weekday',
      'startMinute',
      'endMinute',
      'staffId',
      'resourceId',
      'specializationId',
      'plannedStudents',
      'createdAt',
      'updatedAt',
    ];
    return [
      columns.join(','),
      for (final row in records.where((r) => r['departmentId'] == departmentId))
        columns.map((c) => safe(row[c])).join(',')
    ].join('\r\n');
  }

  static Map<String, dynamic> snapshot(
      List<Map<String, dynamic>> records, String reason, String departmentId,
      {DateTime? now}) {
    final time = now ?? DateTime.now();
    return {
      'id': 'ops_revision_${time.microsecondsSinceEpoch}',
      'at': time.toUtc().toIso8601String(),
      'departmentId': departmentId,
      'reason': reason,
      // One department per revision: restoration cannot roll back other departments.
      'bundle': jsonEncode(
          records.where((r) => r['departmentId'] == departmentId).toList()),
    };
  }

  static List<Map<String, dynamic>> restoreBundle(
      Map<String, dynamic> snapshot, List<Map<String, dynamic>> nodes) {
    final parsed = jsonDecode(snapshot['bundle'] as String);
    if (parsed is! List || parsed.length > maxRecords) {
      throw const FormatException('نسخة تشغيل غير صالحة');
    }
    final records =
        parsed.map((r) => Map<String, dynamic>.from(r as Map)).toList();
    if (snapshot['departmentId'] is! String ||
        records.any((r) => r['departmentId'] != snapshot['departmentId'])) {
      throw const FormatException('نسخة المراجعة تشمل قسمًا آخر');
    }
    final issues = validate(records, nodes);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return records;
  }

  static List<Map<String, dynamic>> restoreDepartment(
      Map<String, dynamic> snapshot,
      List<Map<String, dynamic>> current,
      List<Map<String, dynamic>> nodes) {
    final restored = restoreBundle(snapshot, nodes);
    final departmentId = snapshot['departmentId'];
    final combined = [
      for (final row in current)
        if (row['departmentId'] != departmentId) row,
      ...restored
    ];
    final issues = validate(combined, nodes);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return combined;
  }

  static void validateRevisions(List<Map<String, dynamic>> rows) {
    if (rows.length > maxRevisions) {
      throw const FormatException('تجاوز سجل مراجعات التشغيل الحد');
    }
    final ids = <String>{};
    for (final row in rows) {
      if (row['id'] is! String ||
          !ids.add(row['id']) ||
          row['reason'] is! String ||
          row['bundle'] is! String ||
          row['departmentId'] is! String ||
          DateTime.tryParse(row['at']?.toString() ?? '') == null) {
        throw const FormatException('سجل مراجعات التشغيل غير صالح');
      }
      final parsed = jsonDecode(row['bundle'] as String);
      if (parsed is! List || parsed.length > maxRecords) {
        throw const FormatException('حزمة مراجعة تشغيل غير صالحة');
      }
    }
  }
}
