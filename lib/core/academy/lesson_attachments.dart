import 'dart:convert';
import 'dart:typed_data';

/// An intentionally bounded, offline attachment store for published lessons.
/// No user-supplied code is executed, and these are not shared with other
/// accounts or uploaded to a server. A local backup can include the bytes.
class LessonAttachments {
  const LessonAttachments._();
  static const key = 'academy_lesson_attachments_v1';
  static const maxSingleBytes = 2 * 1024 * 1024;
  static const maxTotalBytes = 20 * 1024 * 1024;
  static const maxRecords = 100;
  static const supportedExtensions = <String>{
    'pdf',
    'txt',
    'md',
    'png',
    'jpg',
    'jpeg',
  };

  static String safeName(String value) {
    final name = value.replaceAll('\\', '/').split('/').last.trim();
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.length > 120 ||
        name.contains(RegExp(r'[\x00-\x1f]'))) {
      throw const FormatException('اسم المرفق غير صالح');
    }
    return name;
  }

  static String extension(String name) {
    final lastDot = name.lastIndexOf('.');
    final ext = lastDot < 0 ? '' : name.substring(lastDot + 1).toLowerCase();
    if (!supportedExtensions.contains(ext)) {
      throw const FormatException('نوع المرفق غير مدعوم');
    }
    return ext;
  }

  static bool matchingContent(String ext, Uint8List bytes) {
    if (bytes.isEmpty) return false;
    if (ext == 'pdf') {
      return bytes.length >= 5 && utf8.decode(bytes.sublist(0, 5)) == '%PDF-';
    }
    if (ext == 'png') {
      const signature = [137, 80, 78, 71, 13, 10, 26, 10];
      return bytes.length >= signature.length &&
          List.generate(signature.length, (i) => bytes[i] == signature[i])
              .every((value) => value);
    }
    if (ext == 'jpg' || ext == 'jpeg') {
      return bytes.length >= 3 &&
          bytes[0] == 0xff &&
          bytes[1] == 0xd8 &&
          bytes[2] == 0xff;
    }
    try {
      final text = utf8.decode(bytes, allowMalformed: false);
      return !text.contains('\u0000');
    } catch (_) {
      return false;
    }
  }

  static Map<String, dynamic> create({
    required String id,
    required Map<String, dynamic> lesson,
    required String fileName,
    required Uint8List data,
    DateTime? now,
    String description = '',
    String license = 'unknown',
    String licenseNote = '',
    bool allowDownload = true,
  }) {
    if (lesson['type'] != 'lesson' ||
        lesson['status'] != 'published' ||
        lesson['archived'] == true) {
      throw StateError('لا يمكن إضافة مرفق إلا لدرس منشور ومتواجد');
    }
    final name = safeName(fileName);
    final ext = extension(name);
    if (data.isEmpty ||
        data.length > maxSingleBytes ||
        !matchingContent(ext, data)) {
      throw const FormatException(
          'المرفق تالف أو أكبر من 2 ميجابايت أو امتداده لا يطابق محتواه');
    }
    final at = (now ?? DateTime.now()).toUtc().toIso8601String();
    final record = <String, dynamic>{
      'id': id,
      'lessonId': lesson['id'].toString(),
      'fileName': name,
      'extension': ext,
      'encoded': base64Encode(data),
      'bytes': data.length,
      'sourceVersion': lesson['updatedAt'],
      'archived': false,
      'createdAt': at,
      'updatedAt': at,
      'version': 1,
      'blocked': false,
    };
    _checkDetails(description, license, licenseNote);
    record
      ..['description'] = description.trim()
      ..['license'] = license
      ..['licenseNote'] = licenseNote.trim()
      ..['allowDownload'] = allowDownload;
    final issues = validate([record]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return record;
  }

  // -------------------------------------------------------------------------
  // Description, licence, blocking and versions (section_03_item_05).
  //
  // A learner never opens an archived, blocked or unlicensed attachment, and
  // never exports one whose author allowed preview only. «Preview only» hides
  // the export inside this app; it is not copy protection, since a shown file
  // can still be photographed or captured from the screen.

  static const licenses = <String, String>{
    'owned': 'من إعداد المؤسسة أو المؤلف',
    'cc_by': 'المشاع الإبداعي CC BY',
    'cc_by_sa': 'المشاع الإبداعي CC BY-SA',
    'cc_by_nc': 'المشاع الإبداعي CC BY-NC',
    'public_domain': 'ملكية عامة',
    'permission': 'بإذن مكتوب من صاحب الحق',
    'unknown': 'لم يُحدد بعد',
  };
  static const maxDescription = 500, maxLicenseNote = 300, maxHistory = 50;
  static const preview = 'preview', download = 'download';

  /// The declared licence; a record without one (older data) is 'unknown'.
  static String licenseOf(Map<String, dynamic> row) =>
      licenses.containsKey(row['license'])
          ? row['license'] as String
          : 'unknown';
  static bool isBlocked(Map<String, dynamic> row) => row['blocked'] == true;
  static bool allowsDownload(Map<String, dynamic> row) =>
      row['allowDownload'] != false;
  static int versionOf(Map<String, dynamic> row) =>
      row['version'] is int ? row['version'] as int : 1;
  static bool isSuperseded(Map<String, dynamic> row) =>
      row['supersededBy'] is String;

  static void _checkDetails(
      String description, String license, String licenseNote) {
    if (!licenses.containsKey(license)) {
      throw const FormatException('ترخيص غير معروف');
    }
    if (description.trim().length > maxDescription) {
      throw const FormatException('وصف المرفق أطول من 500 حرف');
    }
    if (licenseNote.trim().length > maxLicenseNote) {
      throw const FormatException('ملاحظة الترخيص أطول من 300 حرف');
    }
    if (license == 'permission' && licenseNote.trim().isEmpty) {
      throw const FormatException('اذكر صاحب الإذن ومرجعه');
    }
  }

  static String? _detailsIssue(Map<String, dynamic> row) {
    bool optionalText(String key, int max) =>
        row[key] == null ||
        (row[key] is String && (row[key] as String).length <= max);
    if (!optionalText('description', maxDescription) ||
        !optionalText('licenseNote', maxLicenseNote) ||
        (row['license'] != null && !licenses.containsKey(row['license'])) ||
        (row['allowDownload'] != null && row['allowDownload'] is! bool) ||
        (row['blocked'] != null && row['blocked'] is! bool) ||
        (row['version'] != null &&
            (row['version'] is! int || (row['version'] as int) < 1)) ||
        (row['history'] != null &&
            (row['history'] is! List ||
                (row['history'] as List).length > maxHistory))) {
      return 'بيانات وصف المرفق أو ترخيصه غير صالحة';
    }
    for (final key in const ['previousId', 'supersededBy']) {
      final v = row[key];
      if (v != null && (v is! String || v.trim().isEmpty || v.length > 120)) {
        return 'مرجع نسخة المرفق غير صالح';
      }
    }
    if (row['blocked'] == true) {
      final reason = row['blockReason'];
      if (reason is! String || reason.trim().isEmpty || reason.length > 300) {
        return 'المرفق المحجوب يحتاج سببًا مكتوبًا';
      }
    }
    return null;
  }

  static List<Map<String, dynamic>> _log(
      Map<String, dynamic> row, Map<String, dynamic> entry) {
    final list = [
      for (final h in (row['history'] as List? ?? const []))
        if (h is Map) Map<String, dynamic>.from(h),
      entry,
    ];
    return list.length > maxHistory
        ? list.sublist(list.length - maxHistory)
        : list;
  }

  /// Why [row] may not be opened for [action] (preview or download), or null.
  /// Editors may preview anything, so they can review a blocked file, but a
  /// blocked file is not exported by anyone.
  static String? accessIssue(Map<String, dynamic> row,
      {required bool editor, required String action}) {
    if (action != preview && action != download) return 'إجراء غير معروف';
    if (editor) {
      return action == download && isBlocked(row)
          ? 'المرفق محجوب؛ ارفع الحجب قبل تصديره'
          : null;
    }
    if (row['archived'] == true) {
      return isSuperseded(row)
          ? 'هذه نسخة سابقة استُبدلت، ولا تُفتح للطلاب'
          : 'المرفق مؤرشف ولا يُفتح للطلاب';
    }
    if (isBlocked(row)) return 'المرفق محجوب عن الطلاب: ${row['blockReason']}';
    if (licenseOf(row) == 'unknown') {
      return 'لم يُحدد ترخيص هذا المرفق بعد، فلا يُفتح للطلاب حتى يحدده المؤلف';
    }
    if (action == download && !allowsDownload(row)) {
      return 'سمح المؤلف بمعاينة هذا المرفق داخل التطبيق دون تصديره';
    }
    return null;
  }

  /// The bytes of [row] once [accessIssue] allows them. Every reader of
  /// attachment bytes for a person goes through here, not only the buttons.
  static Uint8List open(Map<String, dynamic> row,
      {required bool editor, required String action}) {
    final issue = accessIssue(row, editor: editor, action: action);
    if (issue != null) throw StateError(issue);
    return contents(row);
  }

  /// Description, licence and export permission, written by an editor.
  static Map<String, dynamic> withDetails(Map<String, dynamic> row,
      {required String description,
      required String license,
      String licenseNote = '',
      required bool allowDownload,
      DateTime? now}) {
    if (row['archived'] == true) {
      throw StateError('استعد المرفق قبل تعديل بياناته');
    }
    _checkDetails(description, license, licenseNote);
    final at = (now ?? DateTime.now()).toUtc().toIso8601String();
    final next = <String, dynamic>{
      ...row,
      'description': description.trim(),
      'license': license,
      'licenseNote': licenseNote.trim(),
      'allowDownload': allowDownload,
      'updatedAt': at,
      'history': _log(row, {'action': 'details', 'at': at, 'license': license}),
    };
    final issues = validate([next]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  /// Hides the attachment from learners until a person lifts the block.
  static Map<String, dynamic> block(Map<String, dynamic> row,
      {required String reason, String by = '', DateTime? now}) {
    final why = reason.trim();
    if (why.isEmpty || why.length > 300) {
      throw const FormatException('اكتب سبب الحجب (حتى 300 حرف)');
    }
    if (isBlocked(row)) throw StateError('المرفق محجوب بالفعل');
    final at = (now ?? DateTime.now()).toUtc().toIso8601String();
    return {
      ...row,
      'blocked': true,
      'blockReason': why,
      'updatedAt': at,
      'history': _log(row, {
        'action': 'blocked',
        'at': at,
        'reason': why,
        if (by.trim().isNotEmpty) 'by': by.trim(),
      }),
    };
  }

  static Map<String, dynamic> unblock(Map<String, dynamic> row,
      {String by = '', DateTime? now}) {
    if (!isBlocked(row)) throw StateError('المرفق غير محجوب');
    final at = (now ?? DateTime.now()).toUtc().toIso8601String();
    final next = <String, dynamic>{
      ...row,
      'blocked': false,
      'updatedAt': at,
      'history': _log(row, {
        'action': 'unblocked',
        'at': at,
        if (by.trim().isNotEmpty) 'by': by.trim(),
      }),
    }..remove('blockReason');
    return next;
  }

  /// A new version of [old] with new bytes. The old row is archived and
  /// points at its successor, so the earlier file is kept and can be
  /// exported by an editor. Description, licence, export permission and any
  /// block carry over; a block is lifted only by a person.
  static ({Map<String, dynamic> archived, Map<String, dynamic> current})
      replace(Map<String, dynamic> old,
          {required String id,
          required Map<String, dynamic> lesson,
          required String fileName,
          required Uint8List data,
          DateTime? now}) {
    if (old['archived'] == true) {
      throw StateError('لا يُستبدل مرفق مؤرشف؛ استعده أولًا');
    }
    if (old['lessonId'] != lesson['id']?.toString()) {
      throw StateError('المرفق ليس من هذا الدرس');
    }
    final fresh = create(
        id: id,
        lesson: lesson,
        fileName: fileName,
        data: data,
        now: now,
        description: old['description']?.toString() ?? '',
        license: licenseOf(old),
        licenseNote: old['licenseNote']?.toString() ?? '',
        allowDownload: allowsDownload(old));
    final at = fresh['createdAt'] as String;
    final current = <String, dynamic>{
      ...fresh,
      'version': versionOf(old) + 1,
      'previousId': old['id'],
      if (isBlocked(old)) 'blocked': true,
      if (isBlocked(old)) 'blockReason': old['blockReason'],
      'history': _log(old, {'action': 'replaced', 'at': at, 'from': old['id']}),
    };
    final archived = <String, dynamic>{
      ...old,
      'archived': true,
      'supersededBy': id,
      'updatedAt': at,
    };
    final issues = validate([archived, current]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return (archived: archived, current: current);
  }

  /// Archives or restores one attachment. An earlier version that was
  /// replaced is not restored beside its successor.
  static Map<String, dynamic> setArchived(
      Map<String, dynamic> row, bool archived,
      {DateTime? now}) {
    if (!archived && isSuperseded(row)) {
      throw StateError(
          'هذه نسخة سابقة استُبدلت؛ صدّرها ثم ارفعها بديلًا للنسخة الحالية إن أردت الرجوع إليها');
    }
    return {
      ...row,
      'archived': archived,
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    };
  }

  static List<String> validate(List<Map<String, dynamic>> records) {
    if (records.length > maxRecords) {
      return ['عدد المرفقات أكبر من الحد المسموح'];
    }
    final ids = <String>{};
    var total = 0;
    final errors = <String>[];
    for (final row in records) {
      final id = row['id'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          !ids.add(id)) {
        errors.add('معرف مرفق ناقص أو مكرر');
        continue;
      }
      if (row['lessonId'] is! String ||
          (row['lessonId'] as String).trim().isEmpty ||
          row['archived'] is! bool ||
          DateTime.tryParse(row['createdAt']?.toString() ?? '') == null ||
          DateTime.tryParse(row['updatedAt']?.toString() ?? '') == null ||
          DateTime.tryParse(row['sourceVersion']?.toString() ?? '') == null) {
        errors.add('بيانات مرجع أو تاريخ المرفق غير صالحة: $id');
        continue;
      }
      final details = _detailsIssue(row);
      if (details != null) {
        errors.add('$details: $id');
        continue;
      }
      try {
        final name = safeName(row['fileName'] as String);
        final ext = extension(name);
        if (row['extension'] != ext) {
          throw const FormatException('امتداد غير متطابق');
        }
        final b64 = row['encoded'];
        final length = row['bytes'];
        if (b64 is! String ||
            b64.length > ((maxSingleBytes + 2) ~/ 3) * 4 ||
            length is! int ||
            length < 1 ||
            length > maxSingleBytes) {
          throw const FormatException('حجم المرفق غير صالح');
        }
        final data = base64Decode(b64);
        if (data.length != length ||
            !matchingContent(ext, Uint8List.fromList(data))) {
          throw const FormatException('محتوى المرفق غير متطابق');
        }
        total += length;
      } catch (_) {
        errors.add('محتوى مرفق غير صالح: $id');
      }
    }
    if (total > maxTotalBytes) {
      errors.add('سعة المرفقات المحلية تجاوزت 20 ميجابايت');
    }
    return errors;
  }

  /// One lesson's attachments in the requested archive state. Live attachments by default.
  static List<Map<String, dynamic>> forLesson(
          List<Map<String, dynamic>> records, String lessonId,
          {bool archived = false}) =>
      [
        for (final r in records)
          if (r['lessonId'] == lessonId && (r['archived'] == true) == archived)
            r
      ];

  static Uint8List contents(Map<String, dynamic> row) {
    final errors = validate([row]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return base64Decode(row['encoded'] as String);
  }
}
