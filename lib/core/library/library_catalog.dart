import 'dart:convert';
import '../catalog/section_records.dart';

/// Offline library of bibliographic records and user-provided readable text.
/// This does not download, host, or grant redistribution rights to media.
/// The local store belongs to the current device, not a multi-user ACL.
class LibraryCatalog {
  static const itemsKey = 'library_catalog_items_v1';
  static const annotationsKey = 'library_annotations_v1';
  static const types = <String, String>{
    'book': 'كتاب',
    'video': 'فيديو',
    'course': 'دورة',
    'file': 'ملف',
    'external': 'مصدر خارجي',
  };
  static const licenses = <String, String>{
    'unknown': 'غير محدد — تحقق من الحقوق',
    'personal': 'للاستخدام الشخصي',
    'open': 'محتوى مفتوح (كما أفاد المستخدم)',
    'permission': 'مرخص بإذن (كما أفاد المستخدم)',
  };
  static const maxItems = 5000;
  static const maxAnnotations = 30000;
  static const maxTextLength =
      150000; // Bound backup size and local memory use.

  static String _stamp(DateTime? time) =>
      (time ?? DateTime.now()).toUtc().toIso8601String();
  static List<String> tagsFromText(String text) =>
      _cleanTags(text.split(RegExp(r'[,،\n]')));
  static List<String> _cleanTags(Iterable<String> input) {
    final seen = <String>{};
    final output = <String>[];
    for (final raw in input) {
      final tag = raw.trim();
      if (tag.isNotEmpty && seen.add(SectionRecords.normalized(tag))) {
        output.add(tag);
      }
    }
    return output;
  }

  static Map<String, dynamic> createItem(
      {required String id,
      required String title,
      String type = 'book',
      String author = '',
      String description = '',
      String text = '',
      String sourceUrl = '',
      String license = 'unknown',
      String collection = 'عام',
      List<String> tags = const [],
      DateTime? now}) {
    final stamp = _stamp(now);
    final item = <String, dynamic>{
      'id': id,
      'schemaVersion': 1,
      'title': title.trim(),
      'type': type,
      'author': author.trim(),
      'description': description.trim(),
      'text': text,
      'sourceUrl': sourceUrl.trim(),
      'license': license,
      'collection': collection.trim(),
      'tags': _cleanTags(tags),
      'favorite': false,
      'archived': false,
      'progress': 0,
      'createdAt': stamp,
      'updatedAt': stamp,
      'lastReadAt': null,
    };
    final errors = validateItems([item]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return item;
  }

  static Map<String, dynamic> editItem(Map<String, dynamic> old,
      {required String title,
      required String type,
      required String author,
      required String description,
      required String text,
      required String sourceUrl,
      required String license,
      required String collection,
      required List<String> tags,
      DateTime? now}) {
    final updated = <String, dynamic>{
      ...old,
      'title': title.trim(),
      'type': type,
      'author': author.trim(),
      'description': description.trim(),
      'text': text,
      'sourceUrl': sourceUrl.trim(),
      'license': license,
      'collection': collection.trim(),
      'tags': _cleanTags(tags),
      'updatedAt': _stamp(now),
    };
    final errors = validateItems([updated]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return updated;
  }

  static Map<String, dynamic> setProgress(Map<String, dynamic> old, int value,
      {DateTime? now}) {
    if (value < 0 || value > 100) {
      throw const FormatException('نسبة القراءة خارج المجال');
    }
    final updated = <String, dynamic>{
      ...old,
      'progress': value,
      'lastReadAt': _stamp(now),
      'updatedAt': _stamp(now)
    };
    final errors = validateItems([updated]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return updated;
  }

  static Map<String, dynamic> toggleFlag(Map<String, dynamic> old, String flag,
      {DateTime? now}) {
    if (flag != 'favorite' && flag != 'archived') {
      throw ArgumentError.value(flag, 'flag', 'Unsupported preference');
    }
    final updated = <String, dynamic>{
      ...old,
      flag: old[flag] != true,
      'updatedAt': _stamp(now)
    };
    final errors = validateItems([updated]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return updated;
  }

  static Map<String, dynamic> createAnnotation(
      {required String id,
      required String itemId,
      required String content,
      String quote = '',
      String location = '',
      String kind = 'note',
      DateTime? now}) {
    final stamp = _stamp(now);
    final annotation = <String, dynamic>{
      'id': id,
      'schemaVersion': 1,
      'itemId': itemId,
      'kind': kind,
      'content': content.trim(),
      'quote': quote.trim(),
      'location': location.trim(),
      'archived': false,
      'createdAt': stamp,
      'updatedAt': stamp,
    };
    if (validateAnnotations([annotation]).isNotEmpty) {
      throw FormatException(validateAnnotations([annotation]).first);
    }
    return annotation;
  }

  static Map<String, dynamic> editAnnotation(Map<String, dynamic> old,
      {required String content,
      required String quote,
      required String location,
      DateTime? now}) {
    final updated = <String, dynamic>{
      ...old,
      'content': content.trim(),
      'quote': quote.trim(),
      'location': location.trim(),
      'updatedAt': _stamp(now)
    };
    final errors = validateAnnotations([updated]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return updated;
  }

  static Map<String, dynamic> archiveAnnotation(Map<String, dynamic> old,
          {DateTime? now}) =>
      <String, dynamic>{
        ...old,
        'archived': old['archived'] != true,
        'updatedAt': _stamp(now)
      };

  static bool _validTime(dynamic raw) {
    if (raw is! String) return false;
    final time = DateTime.tryParse(raw);
    return time != null && time.isUtc;
  }

  static bool _validUrl(dynamic raw) {
    if (raw is! String || raw.length > 1200) return false;
    if (raw.isEmpty) return true;
    final url = Uri.tryParse(raw);
    return url != null &&
        url.scheme == 'https' &&
        url.host.isNotEmpty &&
        url.userInfo.isEmpty &&
        !raw.contains(RegExp(r'[\r\n]'));
  }

  static List<String> validateItems(List<Map<String, dynamic>> items) {
    if (items.length > maxItems) return ['عدد المواد يتجاوز حد المكتبة'];
    final errors = <String>[];
    final ids = <String>{};
    for (final row in items) {
      final id = row['id'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          !ids.add(id)) {
        errors.add('هوية مادة مفقودة أو مكررة');
        continue;
      }
      if (row['schemaVersion'] != 1) errors.add('إصدار سجل غير مدعوم: $id');
      if (row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          (row['title'] as String).length > 200) {
        errors.add('عنوان مادة غير صالح: $id');
      }
      if (!types.containsKey(row['type'])) {
        errors.add('نوع مادة غير معروف: $id');
      }
      if (!licenses.containsKey(row['license'])) {
        errors.add('حالة ترخيص غير معروفة: $id');
      }
      for (final field in ['author', 'description', 'text', 'collection']) {
        if (row[field] is! String) errors.add('حقل غير صالح $field: $id');
      }
      if (row['author'] is String && (row['author'] as String).length > 200 ||
          row['description'] is String &&
              (row['description'] as String).length > 3000 ||
          row['text'] is String &&
              (row['text'] as String).length > maxTextLength ||
          row['collection'] is String &&
              ((row['collection'] as String).trim().isEmpty ||
                  (row['collection'] as String).length > 100)) {
        errors.add('مادة تتجاوز حدود الحقول: $id');
      }
      if (!_validUrl(row['sourceUrl'])) errors.add('رابط غير آمن: $id');
      if (row['favorite'] is! bool || row['archived'] is! bool) {
        errors.add('حالة تفضيل أو أرشفة غير صالحة: $id');
      }
      if (row['progress'] is! int ||
          row['progress'] < 0 ||
          row['progress'] > 100) {
        errors.add('نسبة قراءة غير صالحة: $id');
      }
      final tags = row['tags'];
      if (tags is! List ||
          tags.length > 30 ||
          tags.any((t) => t is! String || t.trim().isEmpty || t.length > 60) ||
          tags
                  .whereType<String>()
                  .map(SectionRecords.normalized)
                  .toSet()
                  .length !=
              tags.length) {
        errors.add('وسوم غير صالحة: $id');
      }
      if (!_validTime(row['createdAt']) ||
          !_validTime(row['updatedAt']) ||
          DateTime.tryParse(row['updatedAt']?.toString() ?? '')?.isBefore(
                  DateTime.tryParse(row['createdAt']?.toString() ?? '') ??
                      DateTime.now()) ==
              true ||
          (row['lastReadAt'] != null && !_validTime(row['lastReadAt']))) {
        errors.add('تواريخ غير صالحة: $id');
      }
    }
    return errors;
  }

  static List<String> validateAnnotations(
      List<Map<String, dynamic>> annotations,
      {List<Map<String, dynamic>>? items}) {
    if (annotations.length > maxAnnotations) {
      return ['عدد التعليقات يتجاوز الحد'];
    }
    final errors = <String>[];
    final seen = <String>{};
    final itemIds = items?.map((e) => e['id']).toSet();
    for (final row in annotations) {
      final id = row['id'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          !seen.add(id)) {
        errors.add('معرّف تعليق مفقود أو مكرر');
        continue;
      }
      if (row['schemaVersion'] != 1 ||
          row['itemId'] is! String ||
          (row['itemId'] as String).isEmpty ||
          (itemIds != null && !itemIds.contains(row['itemId']))) {
        errors.add('ارتباط تعليق غير صالح: $id');
      }
      if (!const {'note', 'highlight', 'bookmark'}.contains(row['kind'])) {
        errors.add('نوع تعليق غير صالح: $id');
      }
      if (row['content'] is! String ||
          (row['content'] as String).length > 5000 ||
          row['kind'] == 'note' && (row['content'] as String).trim().isEmpty) {
        errors.add('نص تعليق غير صالح: $id');
      }
      if (row['quote'] is! String ||
          (row['quote'] as String).length > 1500 ||
          row['location'] is! String ||
          (row['location'] as String).length > 160) {
        errors.add('موقع تعليق غير صالح: $id');
      }
      if (row['archived'] is! bool ||
          !_validTime(row['createdAt']) ||
          !_validTime(row['updatedAt']) ||
          DateTime.tryParse(row['updatedAt']?.toString() ?? '')?.isBefore(
                  DateTime.tryParse(row['createdAt']?.toString() ?? '') ??
                      DateTime.now()) ==
              true) {
        errors.add('حالة أو تاريخ تعليق غير صالح: $id');
      }
    }
    return errors;
  }

  static List<String> validateAll(List<Map<String, dynamic>> items,
          List<Map<String, dynamic>> annotations) =>
      [
        ...validateItems(items),
        ...validateAnnotations(annotations, items: items)
      ];

  static List<Map<String, dynamic>> search(List<Map<String, dynamic>> items,
      {String query = '',
      String type = '',
      String collection = '',
      String license = '',
      bool favoritesOnly = false,
      bool offlineTextOnly = false,
      bool archived = false,
      String sort = 'recent'}) {
    final needle = SectionRecords.normalized(query);
    final found = items.where((e) {
      if (e['archived'] != archived ||
          type.isNotEmpty && e['type'] != type ||
          collection.isNotEmpty && e['collection'] != collection ||
          license.isNotEmpty && e['license'] != license ||
          favoritesOnly && e['favorite'] != true ||
          offlineTextOnly && (e['text'] as String).trim().isEmpty) {
        return false;
      }
      final searchable = '${e['title']} ${e['author']} ${e['description']} '
          '${e['text']} ${e['collection']} ${(e['tags'] as List).join(' ')} ${e['sourceUrl']}';
      return SectionRecords.normalized(searchable).contains(needle);
    }).toList();
    found.sort((a, b) {
      if (sort == 'title') {
        return (a['title'] as String).compareTo(b['title'] as String);
      }
      if (sort == 'progress') {
        return (b['progress'] as int).compareTo(a['progress'] as int);
      }
      return (b['updatedAt'] as String).compareTo(a['updatedAt'] as String);
    });
    return found;
  }

  static Map<String, int> metrics(List<Map<String, dynamic>> items,
      List<Map<String, dynamic>> annotations) {
    final active = items.where((e) => e['archived'] != true).toList();
    return {
      'total': active.length,
      'favorites': active.where((e) => e['favorite'] == true).length,
      'finished': active.where((e) => e['progress'] == 100).length,
      'withText':
          active.where((e) => (e['text'] as String).trim().isNotEmpty).length,
      'notes': annotations.where((e) => e['archived'] != true).length,
      'books': active.where((e) => e['type'] == 'book').length,
      'localBytesApprox': utf8
          .encode(jsonEncode({'items': items, 'annotations': annotations}))
          .length,
    };
  }

  static String citation(Map<String, dynamic> item) {
    final author = (item['author'] as String).trim();
    final url = item['sourceUrl'] as String;
    return '${author.isEmpty ? 'مؤلف غير محدد' : author}، ${item['title']}.'
        '${url.isEmpty ? '' : ' المصدر: $url'} '
        '(بيانات فهرسة أضافها المستخدم؛ لم تُتحقق الحقوق آلياً)';
  }

  static String exportJson(List<Map<String, dynamic>> items,
      List<Map<String, dynamic>> annotations) {
    final errors = validateAll(items, annotations);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return jsonEncode({
      'format': 'smart_horizons_library_v1',
      'items': items,
      'annotations': annotations
    });
  }

  /// Strict decode, with no writes. Callers confirm before replacing data.
  static Map<String, List<Map<String, dynamic>>> decodeJson(String source) {
    if (utf8.encode(source).length > 12 * 1024 * 1024) {
      throw const FormatException('ملف المكتبة أكبر من الحد');
    }
    final json = jsonDecode(source);
    if (json is! Map ||
        json['format'] != 'smart_horizons_library_v1' ||
        json['items'] is! List ||
        json['annotations'] is! List) {
      throw const FormatException('تنسيق مكتبة غير معروف');
    }
    final items = (json['items'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final notes = (json['annotations'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final errors = validateAll(items, notes);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return {itemsKey: items, annotationsKey: notes};
  }
}
