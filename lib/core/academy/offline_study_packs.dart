import 'dart:convert';
import 'dart:typed_data';

import 'academy_curriculum.dart';
import 'curriculum_learning_path.dart';
import 'lesson_attachments.dart';

/// Portable, *read-only* snapshots of already published local lessons.
/// Imported packs never publish to the curriculum or grant an entitlement.
/// Personal notes, progress, quiz attempts and credentials are not exported.
class OfflineStudyPacks {
  const OfflineStudyPacks._();

  static const key = 'academy_offline_study_packs_v1';
  static const kind = 'smart_horizons_read_only_study_pack';
  static const schema = 1;
  static const maxLessons = 24;

  /// What this device can do without a connection and what needs one
  /// (section_03_item_08). Shown as-is on the offline screen.
  static const worksOffline = <String>[
    'قراءة الدروس المنشورة المحفوظة على هذا الجهاز',
    'مرفقات الدروس المحلية المرخّصة وغير المحجوبة',
    'حزم الدراسة المستوردة (قراءة فقط)',
    'التمارين والاختبارات المحلية وملاحظاتك',
  ];
  static const needsConnection = <String>[
    'الفيديوهات والملفات المؤسسية المخزنة سحابيًا (لا تُنزّل تلقائيًا)',
    'الاختبارات الرسمية للمؤسسة وتسليمها',
    'المزامنة والنسخ الاحتياطي السحابي',
    'التسجيل في البرامج وطلبات القبول',
  ];

  /// Live attachments of [lessonIds] that a pack leaves out because a
  /// learner may not export them (blocked, no licence, or preview only).
  static int excludedAttachments(
          Set<String> lessonIds, List<Map<String, dynamic>> attachments) =>
      attachments
          .where((row) =>
              lessonIds.contains(row['lessonId']) &&
              row['archived'] != true &&
              LessonAttachments.accessIssue(row,
                      editor: false, action: LessonAttachments.download) !=
                  null)
          .length;

  /// The fields an attachment carries inside a pack.
  static const packAttachmentKeys = <String>{
    'id',
    'lessonId',
    'fileName',
    'extension',
    'encoded',
    'bytes',
    'sourceVersion',
    'archived',
    'createdAt',
    'updatedAt'
  };
  static const maxPacks = 12;
  static const maxPackBytes = 8 * 1024 * 1024;
  static const maxLibraryBytes = 28 * 1024 * 1024;

  static bool _validStamp(Object? value) =>
      value is String && DateTime.tryParse(value) != null;

  /// Build an explicitly selected export; attachments must already be local.
  /// Do not export anything private from a student's reading history.
  static Map<String, dynamic> create({
    required String id,
    required String title,
    required Set<String> lessonIds,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required List<Map<String, dynamic>> progress,
    List<Map<String, dynamic>> questions = const [],
    List<Map<String, dynamic>> attempts = const [],
    required List<Map<String, dynamic>> attachments,
    DateTime? now,
  }) {
    final reachable = CurriculumLearningPath.build(
        nodes: nodes,
        links: links,
        progress: progress,
        questions: questions,
        attempts: attempts);
    final readable = <String>{
      for (final lesson in reachable)
        if (lesson.status != CurriculumLearningPath.blocked) lesson.id
    };
    final attachmentProblems = LessonAttachments.validate(attachments);
    if (attachmentProblems.isNotEmpty) {
      throw FormatException(attachmentProblems.first);
    }
    if (lessonIds.isEmpty || lessonIds.length > maxLessons) {
      throw const FormatException('اختر من درس واحد إلى 24 درسًا');
    }
    final byId = {for (final n in nodes) n['id'].toString(): n};
    final lessons = <Map<String, dynamic>>[];
    for (final lessonId in lessonIds) {
      if (!readable.contains(lessonId)) {
        throw StateError('يلزم استيفاء المتطلبات قبل تصدير الدرس: $lessonId');
      }
      final node = byId[lessonId];
      if (node == null ||
          node['type'] != 'lesson' ||
          !AcademyCurriculum.isVisible(lessonId, nodes)) {
        throw StateError('لا يمكن تصدير درس غير منشور أو غير متاح: $lessonId');
      }
      if ((node['body']?.toString().trim() ?? '').isEmpty ||
          (node['sourceRef']?.toString().trim() ?? '').isEmpty) {
        throw StateError('يحتاج الدرس إلى محتوى ومرجع مصدر: $lessonId');
      }
      lessons.add(<String, dynamic>{
        'id': lessonId,
        'title': node['title'],
        'body': node['body'],
        'outcome': node['outcome'] ?? '',
        'description': node['description'] ?? '',
        'sourceRef': node['sourceRef'],
        'sourceVersion': node['updatedAt'],
      });
    }
    // Do not copy archived files, user annotations or unrelated lesson bytes.
    // A pack is a portable export, so only attachments a learner may export
    // are included: not blocked, licence declared, export allowed. Each row
    // keeps only the pack's own fields.
    final files = <Map<String, dynamic>>[
      for (final row in attachments)
        if (lessonIds.contains(row['lessonId']) &&
            LessonAttachments.accessIssue(row,
                    editor: false, action: LessonAttachments.download) ==
                null)
          {
            for (final key in packAttachmentKeys)
              if (row.containsKey(key)) key: row[key]
          },
    ];
    final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final result = <String, dynamic>{
      'kind': kind,
      'schemaVersion': schema,
      'id': id,
      'title': title.trim(),
      'createdAt': stamp,
      'archived': false,
      'lessons': lessons,
      'attachments': files,
    };
    validatePack(result);
    return result;
  }

  static String encode(Map<String, dynamic> pack) {
    validatePack(pack);
    return jsonEncode(pack);
  }

  static Map<String, dynamic> decode(String source) {
    if (utf8.encode(source).length > maxPackBytes) {
      throw const FormatException('حزمة الدراسة تتجاوز 8 ميجابايت');
    }
    final raw = jsonDecode(source);
    if (raw is! Map) throw const FormatException('حزمة غير صالحة');
    final pack = Map<String, dynamic>.from(raw);
    validatePack(pack);
    return pack;
  }

  /// Reads an imported file's bytes. Oversize input and bytes that are not
  /// valid UTF-8 are refused before any JSON is parsed.
  static Map<String, dynamic> decodeBytes(Uint8List bytes) {
    if (bytes.length > maxPackBytes) {
      throw const FormatException('الحزمة كبيرة جدًا أو تعذر قراءة محتواها');
    }
    final String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      throw const FormatException('تعذر قراءة محتوى الحزمة كنص UTF-8');
    }
    return decode(text);
  }

  /// Export file name; the timestamp is the UTC millisecond value.
  static String exportFileName(DateTime now) =>
      'smart_horizons_study_${now.toUtc().millisecondsSinceEpoch}.json';

  static void validatePack(Map<String, dynamic> pack) {
    if (pack['kind'] != kind ||
        pack['schemaVersion'] != schema ||
        pack['id'] is! String ||
        (pack['id'] as String).trim().isEmpty ||
        (pack['id'] as String).length > 120 ||
        pack['title'] is! String ||
        (pack['title'] as String).trim().isEmpty ||
        (pack['title'] as String).length > 160 ||
        !_validStamp(pack['createdAt']) ||
        pack['archived'] is! bool) {
      throw const FormatException('بيانات تعريف الحزمة غير صالحة');
    }
    const allowedPackKeys = {
      'kind',
      'schemaVersion',
      'id',
      'title',
      'createdAt',
      'archived',
      'lessons',
      'attachments'
    };
    if (pack.keys.any((key) => !allowedPackKeys.contains(key))) {
      throw const FormatException('حقل غير معروف في الحزمة');
    }
    final lessons = pack['lessons'];
    final attachments = pack['attachments'];
    if (lessons is! List ||
        lessons.isEmpty ||
        lessons.length > maxLessons ||
        attachments is! List ||
        attachments.length > LessonAttachments.maxRecords) {
      throw const FormatException('عدد الدروس أو المرفقات غير صالح');
    }
    final ids = <String>{};
    const lessonKeys = {
      'id',
      'title',
      'body',
      'outcome',
      'description',
      'sourceRef',
      'sourceVersion'
    };
    for (final row in lessons) {
      if (row is Map && row.keys.any((key) => !lessonKeys.contains(key))) {
        throw const FormatException('بيانات إضافية غير مسموحة في الدرس');
      }
      if (row is! Map ||
          row['id'] is! String ||
          (row['id'] as String).trim().isEmpty ||
          (row['id'] as String).length > 120 ||
          !ids.add(row['id'] as String) ||
          row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          (row['title'] as String).length > 180 ||
          row['body'] is! String ||
          (row['body'] as String).trim().isEmpty ||
          (row['body'] as String).length > 20000 ||
          row['outcome'] is! String ||
          (row['outcome'] as String).length > 20000 ||
          row['description'] is! String ||
          (row['description'] as String).length > 20000 ||
          row['sourceRef'] is! String ||
          (row['sourceRef'] as String).trim().isEmpty ||
          (row['sourceRef'] as String).length > 20000 ||
          !_validStamp(row['sourceVersion'])) {
        throw const FormatException('درس غير صالح داخل الحزمة');
      }
    }
    final files = <Map<String, dynamic>>[];
    for (final raw in attachments) {
      if (raw is! Map) throw const FormatException('مرفق غير صالح داخل الحزمة');
      final row = Map<String, dynamic>.from(raw);
      if (row.keys.any((key) => !packAttachmentKeys.contains(key))) {
        throw const FormatException('معلومات إضافية غير مسموحة في المرفق');
      }
      if (!ids.contains(row['lessonId']) || row['archived'] != false) {
        throw const FormatException('مرفق لا ينتمي إلى درس مختار');
      }
      files.add(row);
    }
    final fileErrors = LessonAttachments.validate(files);
    if (fileErrors.isNotEmpty) throw FormatException(fileErrors.first);
    if (utf8.encode(jsonEncode(pack)).length > maxPackBytes) {
      throw const FormatException('حزمة الدراسة تتجاوز 8 ميجابايت');
    }
  }

  /// Stored packages are bounded. Conflicting IDs never overwrite a pack.
  static List<Map<String, dynamic>> add(
      List<Map<String, dynamic>> existing, Map<String, dynamic> candidate) {
    validateLibrary(existing);
    validatePack(candidate);
    if (existing.any((row) => row['id'] == candidate['id'])) {
      throw StateError('معرّف الحزمة موجود مسبقًا؛ لا يمكن استبدال بياناتها');
    }
    final next = [...existing, candidate];
    validateLibrary(next);
    return next;
  }

  static List<Map<String, dynamic>> setArchived(
      List<Map<String, dynamic>> packs, String id, bool archived) {
    validateLibrary(packs);
    if (!packs.any((row) => row['id'] == id)) {
      throw StateError('الحزمة غير موجودة');
    }
    final next = <Map<String, dynamic>>[
      for (final row in packs)
        if (row['id'] == id) {...row, 'archived': archived} else row,
    ];
    validateLibrary(next);
    return next;
  }

  /// Explicit deletion only. Never deletes the source curriculum or attachments
  /// stored elsewhere on the device; callers must obtain user confirmation.
  static List<Map<String, dynamic>> remove(
      List<Map<String, dynamic>> packs, String id) {
    validateLibrary(packs);
    if (!packs.any((row) => row['id'] == id)) {
      throw StateError('الحزمة غير موجودة');
    }
    final next = packs.where((row) => row['id'] != id).toList();
    validateLibrary(next);
    return next;
  }

  static void validateLibrary(List<Map<String, dynamic>> records) {
    if (records.length > maxPacks) {
      throw const FormatException('الحد الأقصى 12 حزمة محفوظة');
    }
    final ids = <String>{};
    var bytes = 0;
    for (final row in records) {
      validatePack(row);
      if (!ids.add(row['id'] as String)) {
        throw const FormatException('حزم دراسة بمعرفات مكررة');
      }
      bytes += utf8.encode(jsonEncode(row)).length;
      if (bytes > maxLibraryBytes) {
        throw const FormatException(
            'مساحة الحزم تتجاوز الحد المحلي 28 ميجابايت');
      }
    }
  }

  static Uint8List attachmentBytes(Map<String, dynamic> attachment) =>
      LessonAttachments.contents(attachment);
}
