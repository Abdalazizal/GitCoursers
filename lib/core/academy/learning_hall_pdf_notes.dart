import 'dart:typed_data';
import 'package:crypto/crypto.dart';

/// A private, offline, source-bound PDF reading journal. It stores fingerprints,
/// positions and annotations ONLY; file bytes never enter the local records.
/// This is neither official student completion nor institutional access proof.
class LearningHallPdfNotes {
  const LearningHallPdfNotes._();
  static const key = 'learning_hall_pdf_notes_v662';
  static const maxRecords = 200;
  static const maxBookmarks = 30;
  static const maxNotes = 60;
  static const maxBytes = 24 * 1024 * 1024;

  static String fingerprint(Uint8List bytes) {
    if (bytes.length < 5 ||
        bytes.length > maxBytes ||
        bytes[0] != 37 ||
        bytes[1] != 80 ||
        bytes[2] != 68 ||
        bytes[3] != 70 ||
        bytes[4] != 45) {
      throw const FormatException('الملف ليس PDF صالحًا أو يتجاوز حد 24 MiB');
    }
    return sha256.convert(bytes).toString();
  }

  static String identity(String lessonId, String digest) {
    if (lessonId.isEmpty ||
        lessonId.length > 120 ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('معرف درس أو بصمة ملف PDF غير صالح');
    }
    return sha256
        .convert(Uint8List.fromList('$lessonId|$digest'.codeUnits))
        .toString();
  }

  static Map<String, dynamic> create(
      {required String lessonId,
      required String digest,
      required String fileName,
      required String sourceVersion,
      DateTime? now}) {
    identity(lessonId, digest);
    if (fileName.trim().isEmpty ||
        fileName.length > 120 ||
        fileName.contains('/') ||
        fileName.contains('\\') ||
        DateTime.tryParse(sourceVersion) == null) {
      throw const FormatException('مصدر PDF غير صالح');
    }
    return {
      'id': identity(lessonId, digest),
      'lessonId': lessonId,
      'digest': digest,
      'fileName': fileName,
      'sourceVersion': sourceVersion,
      'pageIndex': 0,
      'pageCount': 0,
      'bookmarks': <Map<String, dynamic>>[],
      'notes': <Map<String, dynamic>>[],
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String()
    };
  }

  static List<String> validate(List<Map<String, dynamic>> records) {
    final errors = <String>[];
    if (records.length > maxRecords) {
      return ['تجاوز عدد ملفات دفتر PDF الحد المسموح'];
    }
    final ids = <String>{};
    for (final row in records) {
      final id = row['id'], lessonId = row['lessonId'], digest = row['digest'];
      if (lessonId is! String || digest is! String || id is! String) {
        errors.add('مرجع PDF غير صالح');
        continue;
      }
      try {
        if (id != identity(lessonId, digest) || !ids.add(id)) {
          errors.add('ملف PDF متكرر أو معرّفه غير صالح');
          continue;
        }
      } catch (_) {
        errors.add('بصمة مصدر غير صالحة');
        continue;
      }
      if (row['fileName'] is! String ||
          (row['fileName'] as String).length > 120 ||
          (row['fileName'] as String).trim().isEmpty ||
          DateTime.tryParse('${row['sourceVersion']}') == null ||
          DateTime.tryParse('${row['updatedAt']}') == null ||
          row['pageIndex'] is! int ||
          row['pageCount'] is! int ||
          row['pageIndex'] < 0 ||
          row['pageIndex'] > 50000 ||
          row['pageCount'] < 0 ||
          row['pageCount'] > 50000 ||
          (row['pageCount'] > 0 && row['pageIndex'] >= row['pageCount'])) {
        errors.add('موضع قراءة PDF غير صالح');
        continue;
      }
      final bookmarks = row['bookmarks'], notes = row['notes'];
      if (bookmarks is! List ||
          notes is! List ||
          bookmarks.length > maxBookmarks ||
          notes.length > maxNotes) {
        errors.add('عدد علامات PDF أو الملاحظات غير صالح');
        continue;
      }
      final marks = <int>{}, noteIds = <String>{};
      for (final raw in bookmarks) {
        if (raw is! Map ||
            raw['page'] is! int ||
            raw['page'] < 0 ||
            raw['page'] > 50000 ||
            !marks.add(raw['page'] as int)) {
          errors.add('علامة صفحة PDF مكررة أو غير صالحة');
        }
      }
      for (final raw in notes) {
        if (raw is! Map ||
            raw['id'] is! String ||
            !noteIds.add(raw['id'] as String) ||
            raw['page'] is! int ||
            raw['page'] < 0 ||
            raw['page'] > 50000 ||
            raw['text'] is! String ||
            (raw['text'] as String).trim().isEmpty ||
            (raw['text'] as String).length > 1200 ||
            raw['archived'] is! bool ||
            DateTime.tryParse('${raw['updatedAt']}') == null) {
          errors.add('تعليق PDF تالف أو مكرر');
        }
      }
    }
    return errors;
  }

  static List<Map<String, dynamic>> upsert(
      List<Map<String, dynamic>> all, Map<String, dynamic> record) {
    final incoming = [
      for (final r in all)
        if (r['id'] != record['id']) r,
      record
    ];
    final errors = validate(incoming);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return incoming;
  }

  static Map<String, dynamic> move(
      Map<String, dynamic> r, int pageIndex, int pageCount,
      {DateTime? now}) {
    if (pageCount < 1 ||
        pageCount > 50000 ||
        pageIndex < 0 ||
        pageIndex >= pageCount) {
      throw const FormatException('رقم الصفحة خارج حدود الملف');
    }
    final next = {
      ...r,
      'pageIndex': pageIndex,
      'pageCount': pageCount,
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String()
    };
    final err = validate([next]);
    if (err.isNotEmpty) throw FormatException(err.first);
    return next;
  }

  static Map<String, dynamic> mark(Map<String, dynamic> r, int page,
      {DateTime? now}) {
    final marks = (r['bookmarks'] as List)
        .whereType<Map>()
        .map((x) => Map<String, dynamic>.from(x))
        .toList();
    if (page < 0 || page >= r['pageCount']) {
      throw const FormatException('صفحة غير صالحة');
    }
    final existing = marks.any((m) => m['page'] == page);
    final next = {
      ...r,
      'bookmarks': existing
          ? marks.where((m) => m['page'] != page).toList()
          : [
              ...marks,
              {'page': page}
            ],
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String()
    };
    final err = validate([next]);
    if (err.isNotEmpty) throw FormatException(err.first);
    return next;
  }

  static Map<String, dynamic> note(Map<String, dynamic> r,
      {required int page, required String text, DateTime? now}) {
    if (page < 0 ||
        page >= r['pageCount'] ||
        text.trim().isEmpty ||
        text.length > 1200) {
      throw const FormatException('ملاحظة صفحة PDF غير صالحة');
    }
    final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final entries = [
      ...((r['notes'] as List)
          .whereType<Map>()
          .map((x) => Map<String, dynamic>.from(x))),
      {
        'id':
            'note_${DateTime.parse(stamp).microsecondsSinceEpoch}_${(r['notes'] as List).length}',
        'page': page,
        'text': text.trim(),
        'archived': false,
        'updatedAt': stamp
      }
    ];
    final next = {...r, 'notes': entries, 'updatedAt': stamp};
    final err = validate([next]);
    if (err.isNotEmpty) throw FormatException(err.first);
    return next;
  }

  static Map<String, dynamic> archiveNote(
      Map<String, dynamic> r, String id, bool archived,
      {DateTime? now}) {
    final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final entries = (r['notes'] as List).whereType<Map>().map((raw) {
      final m = Map<String, dynamic>.from(raw);
      return m['id'] == id
          ? {...m, 'archived': archived, 'updatedAt': stamp}
          : m;
    }).toList();
    if (!entries.any((m) => m['id'] == id)) {
      throw StateError('ملاحظة غير موجودة');
    }
    final next = {...r, 'notes': entries, 'updatedAt': stamp};
    final err = validate([next]);
    if (err.isNotEmpty) throw FormatException(err.first);
    return next;
  }
}
