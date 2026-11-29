import 'dart:convert';
import '../catalog/section_records.dart';
import 'knowledge_folders.dart';
import 'knowledge_text_match.dart';
import '../serialization/bounded_json.dart';

/// Offline, source-aware knowledge documents with bounded revision history.
/// Source references are user-supplied and are NOT automatically verified.
class KnowledgeStudio {
  static const key = 'knowledge_documents_v1';
  static const maxDocuments = 3000;
  static const maxRevisions = 20;
  static const maxEditorLength = 60;
  static bool _editorOk(Object? value) =>
      value == null || (value is String && value.length <= maxEditorLength);

  /// Lifecycle states of a summary, in the order of the specification:
  /// draft, saved locally, under review, shared. Archiving is a separate flag.
  /// A document saved before states existed has no `status` and reads as saved.
  static const statuses = ['draft', 'saved', 'review', 'shared'];
  static const statusLabels = {
    'draft': 'مسودة',
    'saved': 'محفوظة محلياً',
    'review': 'قيد المراجعة',
    'shared': 'مشاركة',
  };
  static const _nextStatuses = {
    'draft': {'saved'},
    'saved': {'draft', 'review'},
    'review': {'saved', 'shared'},
    'shared': {'saved'},
  };

  static String statusOf(Map<String, dynamic> doc) {
    final value = doc['status'];
    return value is String && statuses.contains(value) ? value : 'saved';
  }

  /// States this document may move to next; none while it is archived.
  static Set<String> allowedNext(Map<String, dynamic> doc) =>
      doc['archived'] == true
          ? const {}
          : (_nextStatuses[statusOf(doc)] ?? const {});

  /// Moves the document to [to] and touches only its status and edit time, not its
  /// content or version. Throws StateError with a message the screen can show.
  static Map<String, dynamic> transition(Map<String, dynamic> doc, String to,
      {DateTime? now}) {
    final from = statusOf(doc);
    if (doc['archived'] == true) {
      throw StateError('الملخص مؤرشف؛ استعده قبل تغيير حالته');
    }
    if (!statuses.contains(to)) throw StateError('حالة غير معروفة');
    if (from == to) {
      throw StateError('الملخص في حالة "${statusLabels[to]}" بالفعل');
    }
    if (!allowedNext(doc).contains(to)) {
      final options =
          [for (final s in allowedNext(doc)) statusLabels[s]].join('، ');
      throw StateError(
          'لا ينتقل الملخص من "${statusLabels[from]}" إلى "${statusLabels[to]}" مباشرة. '
          'الانتقالات المتاحة: $options');
    }
    return {
      ...doc,
      'status': to,
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String()
    };
  }

  static Map<String, dynamic> create(
      {required String id,
      required String title,
      required String markdown,
      String folder = 'عام',
      List<String> tags = const [],
      String sourceRef = '',
      DateTime? now}) {
    final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final document = <String, dynamic>{
      'id': id,
      'schemaVersion': 1,
      'title': title.trim(),
      'markdown': markdown,
      'folder': KnowledgeFolders.normalizePath(folder),
      'tags': cleanTags(tags),
      'sourceRef': sourceRef.trim(),
      'archived': false,
      'version': 1,
      'revisions': <Map<String, dynamic>>[],
      'status': 'draft',
      'createdAt': stamp,
      'updatedAt': stamp,
    };
    final errors = validate([document]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return document;
  }

  static List<String> cleanTags(List<String> tags) {
    final result = <String>[];
    final used = <String>{};
    for (final raw in tags) {
      final tag = raw.trim();
      if (tag.isNotEmpty && used.add(SectionRecords.normalized(tag))) {
        result.add(tag);
      }
    }
    return result;
  }

  static Map<String, dynamic> revise(Map<String, dynamic> previous,
      {required String title,
      required String markdown,
      required String folder,
      required List<String> tags,
      required String sourceRef,
      DateTime? now,
      String editor = ''}) {
    final old = Map<String, dynamic>.from(previous);
    final history = (old['revisions'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    // Save the previous text and metadata as an immutable, restorable revision.
    history.add({
      'version': old['version'],
      'title': old['title'],
      'markdown': old['markdown'],
      'folder': old['folder'],
      'tags': List<String>.from(old['tags'] as List),
      'sourceRef': old['sourceRef'],
      'updatedAt': old['updatedAt'],
      'editor': old['editor'] ?? '',
    });
    if (history.length > maxRevisions) {
      history.removeRange(0, history.length - maxRevisions);
    }
    // Editing text that was under review or shared makes that review or share stale.
    final status = statusOf(old);
    final nextStatus =
        status == 'review' || status == 'shared' ? 'saved' : status;
    final updated = {
      ...old,
      'title': title.trim(),
      'markdown': markdown,
      'folder': KnowledgeFolders.normalizePath(folder),
      'tags': cleanTags(tags),
      'sourceRef': sourceRef.trim(),
      'version': (old['version'] as int) + 1,
      'revisions': history,
      'status': nextStatus,
      'editor': editor.trim(),
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String()
    };
    final errors = validate([updated]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return updated;
  }

  static Map<String, dynamic> restore(
      Map<String, dynamic> document, int version,
      {DateTime? now, String editor = ''}) {
    final revisions = (document['revisions'] as List).cast<Map>();
    final snapshot =
        revisions.where((e) => e['version'] == version).firstOrNull;
    if (snapshot == null) throw StateError('الإصدار المطلوب غير موجود');
    return revise(document,
        title: snapshot['title'] as String,
        markdown: snapshot['markdown'] as String,
        folder: snapshot['folder'] as String,
        tags: List<String>.from(snapshot['tags'] as List),
        sourceRef: snapshot['sourceRef'] as String,
        now: now,
        editor: editor);
  }

  static List<String> validate(List<Map<String, dynamic>> documents) {
    if (documents.length > maxDocuments) {
      return ['تجاوز الحد المسموح من الملخصات'];
    }
    final issues = <String>[];
    final ids = <String>{};
    for (final doc in documents) {
      final id = doc['id'];
      if (id is! String || id.isEmpty || id.length > 120 || !ids.add(id)) {
        issues.add('معرّف ملخص مفقود أو مكرر');
        continue;
      }
      if (doc['schemaVersion'] != 1) issues.add('إصدار بنية غير مدعوم: $id');
      if (doc['title'] is! String ||
          (doc['title'] as String).trim().isEmpty ||
          (doc['title'] as String).length > 180) {
        issues.add('عنوان غير صالح: $id');
      }
      if (doc['markdown'] is! String ||
          (doc['markdown'] as String).length > 100000) {
        issues.add('محتوى طويل أو غير صالح: $id');
      }
      if (doc['folder'] is! String ||
          KnowledgeFolders.validatePath(doc['folder'] as String) != null) {
        issues.add('مجلد غير صالح: $id');
      }
      if (doc['sourceRef'] is! String ||
          (doc['sourceRef'] as String).length > 1000) {
        issues.add('مرجع مصدر غير صالح: $id');
      }
      if (doc['archived'] is! bool) issues.add('حالة الأرشفة غير صالحة: $id');
      if (doc['status'] != null && !statuses.contains(doc['status'])) {
        issues.add('حالة الملخص غير صالحة: $id');
      }
      final tags = doc['tags'];
      if (tags is! List ||
          tags.length > 20 ||
          tags.any((t) => t is! String || t.isEmpty || t.length > 48) ||
          (tags
                  .whereType<String>()
                  .map(SectionRecords.normalized)
                  .toSet()
                  .length !=
              tags.length)) {
        issues.add('وسوم غير صالحة: $id');
      }
      final version = doc['version'];
      final revisions = doc['revisions'];
      if (version is! int ||
          version < 1 ||
          revisions is! List ||
          revisions.length > maxRevisions) {
        issues.add('سجل إصدارات غير صالح: $id');
      } else {
        final knownVersions = <int>{};
        for (final rev in revisions) {
          if (rev is! Map ||
              rev['version'] is! int ||
              rev['version'] < 1 ||
              rev['version'] >= version ||
              !knownVersions.add(rev['version'] as int) ||
              rev['title'] is! String ||
              rev['markdown'] is! String ||
              (rev['markdown'] as String).length > 100000 ||
              rev['folder'] is! String ||
              rev['tags'] is! List ||
              (rev['tags'] as List).any((t) => t is! String) ||
              rev['sourceRef'] is! String ||
              DateTime.tryParse(rev['updatedAt']?.toString() ?? '') == null ||
              !_editorOk(rev['editor'])) {
            issues.add('نسخة تاريخية غير صالحة: $id');
            break;
          }
        }
      }
      if (!_editorOk(doc['editor'])) issues.add('اسم المحرر غير صالح: $id');
      final created = DateTime.tryParse(doc['createdAt']?.toString() ?? '');
      final updated = DateTime.tryParse(doc['updatedAt']?.toString() ?? '');
      if (created == null || updated == null || updated.isBefore(created)) {
        issues.add('تواريخ غير صالحة: $id');
      }
    }
    return issues;
  }

  /// Documents whose last edit is at or after [updatedSince] (inclusive) when given.
  /// Tags match after the same normalisation used to remove duplicate tags.
  static List<Map<String, dynamic>> search(List<Map<String, dynamic>> documents,
      {String query = '',
      String folder = '',
      String tag = '',
      List<String> tags = const [],
      bool archived = false,
      DateTime? updatedSince,
      String status = ''}) {
    // Every wanted tag must be present (AND). The single [tag] argument is kept for callers.
    final wantedTags = {
      for (final t in [tag, ...tags]) SectionRecords.normalized(t),
    }..remove('');
    final since = updatedSince?.toUtc();
    return documents.where((d) {
      if (d['archived'] != archived) return false;
      if (folder.isNotEmpty &&
          !KnowledgeFolders.isWithin('${d['folder']}', folder)) {
        return false;
      }
      if (status.isNotEmpty && statusOf(d) != status) return false;
      if (wantedTags.isNotEmpty) {
        final own = {
          for (final t in d['tags'] as List)
            SectionRecords.normalized(t.toString())
        };
        if (!own.containsAll(wantedTags)) return false;
      }
      if (since != null) {
        final edited = DateTime.tryParse(d['updatedAt']?.toString() ?? '');
        if (edited == null || edited.toUtc().isBefore(since)) return false;
      }
      return TextMatch.matches(
          '${d['title']} ${d['markdown']} ${d['sourceRef']} ${d['folder']} ${(d['tags'] as List).join(' ')}',
          query);
    }).toList()
      ..sort((a, b) =>
          (b['updatedAt'] as String).compareTo(a['updatedAt'] as String));
  }

  static String exportDocument(Map<String, dynamic> doc) {
    final sources = (doc['sourceRef'] as String).trim();
    return '# ${doc['title']}\n\n${doc['markdown']}\n\n'
        '${sources.isEmpty ? '' : '---\nالمصدر (أضافه المستخدم؛ غير محقق آلياً): $sources\n'}'
        'المجلد: ${doc['folder']} | الوسوم: ${(doc['tags'] as List).join('، ')}\n';
  }

  static String exportJson(List<Map<String, dynamic>> records) {
    final issues = validate(records);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return jsonEncode(
        {'format': 'smart_horizons_knowledge_v1', 'documents': records});
  }

  /// Accept only this application's documented portable export format.
  /// Malformed input never reaches storage, and there is no implicit overwrite.
  static List<Map<String, dynamic>> readJson(String source) {
    // Measured in UTF-8 bytes, the unit the 4 MB limit refers to; a character count would under-count Arabic text.
    if (utf8.encode(source).length > 4 * 1024 * 1024) {
      throw const FormatException('حجم الاستيراد كبير جداً (4 MB كحد أقصى)');
    }
    final decoded =
        BoundedJson.decode(source, maxBytes: 4 * 1024 * 1024, maxNodes: 300000);
    if (decoded is! Map ||
        decoded['format'] != 'smart_horizons_knowledge_v1' ||
        decoded['documents'] is! List) {
      throw const FormatException('صيغة استيراد الملخصات غير مدعومة');
    }
    final imported = <Map<String, dynamic>>[];
    for (final item in decoded['documents'] as List) {
      if (item is! Map) throw const FormatException('مستند مستورد غير صالح');
      imported.add(Map<String, dynamic>.from(item));
    }
    final issues = validate(imported);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return imported;
  }

  /// Conflict-aware merge. Original local IDs and revisions always win;
  /// consumers MUST preview conflicting IDs and explicitly approve adding only
  /// new IDs. This is not a server synchronization algorithm.
  static KnowledgeMergePreview previewImport(
      List<Map<String, dynamic>> local, List<Map<String, dynamic>> imported) {
    for (final set in [local, imported]) {
      final issues = validate(set);
      if (issues.isNotEmpty) throw FormatException(issues.first);
    }
    final existing = {for (final item in local) item['id']: item};
    final next = local.map((item) => Map<String, dynamic>.from(item)).toList();
    final conflicts = <String>[];
    var skippedIdentical = 0;
    var added = 0;
    for (final item in imported) {
      final id = item['id'] as String;
      final old = existing[id];
      if (old == null) {
        next.add(Map<String, dynamic>.from(item));
        added++;
      } else {
        final fields = [
          'title',
          'markdown',
          'sourceRef',
          'folder',
          'archived',
          'version',
          'updatedAt',
          'revisions',
          'tags'
        ];
        final same = fields
            .every((key) => jsonEncode(old[key]) == jsonEncode(item[key]));
        final sameStatus = statusOf(old) == statusOf(item);
        if (!(same && sameStatus)) {
          conflicts.add(id);
        } else {
          skippedIdentical++;
        }
      }
    }
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return KnowledgeMergePreview(
        merged: next,
        added: added,
        identical: skippedIdentical,
        conflictIds: List.unmodifiable(conflicts));
  }
}

class KnowledgeMergePreview {
  const KnowledgeMergePreview(
      {required this.merged,
      required this.added,
      required this.identical,
      required this.conflictIds});
  final List<Map<String, dynamic>> merged;
  final int added;
  final int identical;
  final List<String> conflictIds;
}
