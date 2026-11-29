import 'dart:convert';
import '../catalog/section_records.dart';
import 'editor/template_field_rules.dart';

/// User-authored, local Markdown templates. A template is not a public or
/// approved curriculum: it only provides starter text for a new private note.
class KnowledgeTemplates {
  static const key = 'knowledge_templates_v1';
  static const maxTemplates = 300;

  /// Starter templates named by the specification: lecture, subject, comparison, research.
  /// Text in {{double braces}} is a placeholder the user fills in before the template is used.
  static const builtIns = <String, String>{
    'محاضرة':
        '# {{عنوان المحاضرة}}\n\n## الأهداف\n\n## المحتوى\n\n## أسئلة للمراجعة\n',
    'مادة':
        '# {{اسم المادة}}\n\n## الوحدات\n\n## المفاهيم الأساسية\n\n## المراجع\n',
    'مقارنة':
        '# مقارنة: {{الأول}} و{{الثاني}}\n\n| المعيار | {{الأول}} | {{الثاني}} |\n| --- | --- | --- |\n| | | |\n\n## الخلاصة\n',
    'بحث':
        '# {{عنوان البحث}}\n\n## السؤال\n\n## المنهج\n\n## النتائج\n\n## المصادر\n',
    'كود': '## المهمة\n\n```\n// أدخل الكود هنا\n```\n\n## التفسير\n',
  };

  static const maxPlaceholderValue = 200;
  static final _placeholder = RegExp(r'\{\{([^{}\n]{1,60})\}\}');

  /// Distinct placeholder names in the order they first appear.
  static List<String> placeholders(String markdown) =>
      TemplateFieldRules.names(markdown);

  /// Replaces each placeholder that has a value. Values lose braces and line breaks,
  /// and are cut to [maxPlaceholderValue] characters. Placeholders with no value stay
  /// as written and are listed in [missing]. The replacement is a single pass.
  static ({String text, List<String> missing}) fill(
      String markdown, Map<String, String> values,
      {Set<String> hidden = const {}}) {
    final missing = <String>{};
    final text = markdown.replaceAllMapped(_placeholder, (m) {
      final name = m.group(1)!.trim();
      if (name.isEmpty) return m.group(0)!;
      if (hidden.contains(name)) return '';
      final value = _clean(values[name] ?? '');
      if (value.isEmpty) {
        missing.add(name);
        return m.group(0)!;
      }
      return value;
    });
    return (text: text, missing: missing.toList());
  }

  /// Conditional rendering removes hidden placeholders (not surrounding text).
  static ({String text, List<String> missing}) fillForm(String markdown,
          Map<String, String> values, Iterable<TemplateFieldRule> rules) =>
      fill(markdown, values, hidden: TemplateFieldRules.hidden(rules, values));

  static String _clean(String raw) {
    final value = raw
        .replaceAll('{{', '')
        .replaceAll('}}', '')
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .trim();
    if (value.length <= maxPlaceholderValue) return value;
    // A UTF-16 boundary must never split an emoji surrogate pair.
    var end = maxPlaceholderValue;
    final last = value.codeUnitAt(end - 1);
    if (last >= 0xd800 && last <= 0xdbff) end--;
    return value.substring(0, end);
  }

  /// Applies a template to an existing summary. The template sets the layout; the
  /// existing text is kept whole below it, so applying a template never removes content.
  static String applyTo(String existing, String template) {
    if (existing.trim().isEmpty) return template;
    return '$template\n\n---\n\n## المحتوى السابق\n\n$existing';
  }

  static const priorities = ['low', 'normal', 'high'];
  static const priorityLabels = <String, String>{
    'low': 'منخفضة',
    'normal': 'عادية',
    'high': 'عالية'
  };
  static const layouts = ['list', 'cards'];
  static const densities = ['comfortable', 'compact'];
  static const fieldKeys = ['description', 'priority', 'version'];
  static const fieldLabels = <String, String>{
    'description': 'الوصف',
    'priority': 'الأولوية',
    'version': 'الإصدار'
  };
  static const icons = [
    'dashboard',
    'book',
    'science',
    'code',
    'compare',
    'star'
  ];
  static const iconLabels = <String, String>{
    'dashboard': 'عام',
    'book': 'كتاب',
    'science': 'تجربة',
    'code': 'كود',
    'compare': 'مقارنة',
    'star': 'نجمة'
  };
  static const colors = ['default', 'teal', 'indigo', 'amber', 'rose', 'green'];
  static const colorLabels = <String, String>{
    'default': 'افتراضي',
    'teal': 'أزرق مخضر',
    'indigo': 'نيلي',
    'amber': 'كهرماني',
    'rose': 'وردي',
    'green': 'أخضر'
  };
  static const maxChangeLog = 20;
  static const maxReason = 200;

  /// Editor recorded in the change log. Templates have no account owner: they live on this device.
  static const localEditor = 'هذا الجهاز';
  static const viewKey = 'knowledge_templates_view_v1';

  static Map<String, dynamic> create(
      {required String id,
      required String title,
      required String markdown,
      String description = '',
      String priority = 'normal',
      String icon = 'dashboard',
      String color = 'default',
      List<TemplateFieldRule> fieldRules = const [],
      DateTime? now}) {
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    final row = <String, dynamic>{
      'id': id,
      'title': title.trim(),
      'markdown': markdown,
      'description': description.trim(),
      'version': 1,
      'archived': false,
      'priority': priority,
      'icon': icon,
      'color': color,
      'createdAt': time,
      'updatedAt': time,
      'changeLog': [_entry(time, 'create', '')],
      if (fieldRules.isNotEmpty)
        'fieldRules': TemplateFieldRules.encode(fieldRules)
    };
    final issues = validate([row]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return row;
  }

  static Map<String, dynamic> update(Map<String, dynamic> old,
      {required String title,
      required String markdown,
      required String description,
      String? priority,
      String reason = '',
      String? icon,
      String? color,
      List<TemplateFieldRule>? fieldRules,
      DateTime? now}) {
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = <String, dynamic>{
      ...old,
      'title': title.trim(),
      'markdown': markdown,
      'description': description.trim(),
      'priority': priority ?? old['priority'] ?? 'normal',
      'icon': icon ?? old['icon'] ?? 'dashboard',
      'color': color ?? old['color'] ?? 'default',
      'version': (old['version'] as int) + 1,
      'updatedAt': time,
      'changeLog': _withLog(old, _entry(time, 'edit', reason))
    };
    if (fieldRules != null) {
      if (fieldRules.isEmpty) {
        updated.remove('fieldRules');
      } else {
        updated['fieldRules'] = TemplateFieldRules.encode(fieldRules);
      }
    }
    final issues = validate([updated]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return updated;
  }

  /// Archives or restores a template. The version does not change, as before.
  static Map<String, dynamic> setArchived(
      Map<String, dynamic> old, bool archived,
      {String reason = '', DateTime? now}) {
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = <String, dynamic>{
      ...old,
      'archived': archived,
      'updatedAt': time,
      'changeLog':
          _withLog(old, _entry(time, archived ? 'archive' : 'restore', reason))
    };
    final issues = validate([updated]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return updated;
  }

  static Map<String, dynamic> setPriority(
      Map<String, dynamic> old, String priority,
      {DateTime? now}) {
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    final updated = <String, dynamic>{
      ...old,
      'priority': priority,
      'updatedAt': time,
      'changeLog': _withLog(old, _entry(time, 'priority', ''))
    };
    final issues = validate([updated]);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return updated;
  }

  static Map<String, dynamic> _entry(String at, String action, String reason) =>
      {
        'at': at,
        'action': action,
        'reason': _cleanReason(reason),
        'by': localEditor
      };

  static String _cleanReason(String raw) {
    final value = raw.trim();
    return value.length > maxReason ? value.substring(0, maxReason) : value;
  }

  /// The old log plus one entry, keeping only the newest [maxChangeLog] entries.
  static List<Map<String, dynamic>> _withLog(
      Map<String, dynamic> old, Map<String, dynamic> entry) {
    final previous = old['changeLog'] is List
        ? (old['changeLog'] as List).cast<Map<String, dynamic>>()
        : <Map<String, dynamic>>[];
    final all = [...previous, entry];
    return all.length > maxChangeLog
        ? all.sublist(all.length - maxChangeLog)
        : all;
  }

  static bool _validEntry(Object? entry) =>
      entry is Map &&
      entry['at'] is String &&
      entry['action'] is String &&
      entry['by'] is String &&
      entry['reason'] is String &&
      (entry['reason'] as String).length <= maxReason;

  static Map<String, dynamic> _defaultView() => {
        'layout': 'list',
        'density': 'comfortable',
        'fields': [...fieldKeys]
      };

  /// Reads the saved display preference (layout, density, visible fields in order).
  /// A missing or damaged value falls back to the default. This is only a display setting,
  /// so nothing is lost. An older value with only "showDetails" is still read.
  static Map<String, dynamic> readView(String? raw) {
    if (raw == null || raw.isEmpty) return _defaultView();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return _defaultView();
      final layout = layouts.contains(decoded['layout'])
          ? decoded['layout'] as String
          : 'list';
      final density = densities.contains(decoded['density'])
          ? decoded['density'] as String
          : 'comfortable';
      final saved = decoded['fields'];
      final fields = <String>[];
      if (saved is List) {
        for (final f in saved) {
          if (f is String && fieldKeys.contains(f) && !fields.contains(f)) {
            fields.add(f);
          }
        }
      } else if (decoded['showDetails'] == false) {
        fields.addAll(['priority', 'version']);
      } else {
        fields.addAll(fieldKeys);
      }
      return <String, dynamic>{
        'layout': layout,
        'density': density,
        'fields': fields
      };
    } on FormatException {
      return _defaultView();
    }
  }

  static String encodeView(
          String layout, String density, List<String> fields) =>
      jsonEncode({
        'layout': layout,
        'density': density,
        'fields': [
          for (final f in fields)
            if (fieldKeys.contains(f)) f
        ]
      });

  /// Copies a template as a new active template. The copy's title starts with "نسخة من".
  static Map<String, dynamic> duplicate(Map<String, dynamic> old,
      {required String id, DateTime? now}) {
    final prefixed = 'نسخة من ${old['title']}';
    final title =
        prefixed.length > 120 ? prefixed.substring(0, 120).trim() : prefixed;
    return create(
        id: id,
        title: title,
        markdown: old['markdown'].toString(),
        description: old['description'].toString(),
        priority: old['priority']?.toString() ?? 'normal',
        icon: old['icon']?.toString() ?? 'dashboard',
        color: old['color']?.toString() ?? 'default',
        fieldRules: TemplateFieldRules.read(
            old['fieldRules'], old['markdown'].toString()),
        now: now);
  }

  /// Returns a message when another template already has the same name (after the same
  /// Arabic normalisation used by search), or null when the name is free.
  static String? titleConflict(List<Map<String, dynamic>> rows, String title,
      {String? exceptId}) {
    final wanted = SectionRecords.normalized(title.trim());
    if (wanted.isEmpty) return null;
    for (final row in rows) {
      if (exceptId != null && row['id']?.toString() == exceptId) continue;
      if (SectionRecords.normalized(row['title'].toString()) == wanted) {
        return 'يوجد قالب باسم مشابه: ${row['title']}';
      }
    }
    return null;
  }

  static List<String> validate(List<Map<String, dynamic>> rows) {
    if (rows.length > maxTemplates) {
      return ['العدد الأقصى للقوالب هو $maxTemplates'];
    }
    final errors = <String>[];
    final ids = <String>{};
    for (final row in rows) {
      final id = row['id'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          !ids.add(id)) {
        errors.add('معرّف قالب مكرر أو غير صالح');
        continue;
      }
      final title = row['title'];
      final markdown = row['markdown'];
      final description = row['description'];
      if (row.containsKey('fieldRules')) {
        try {
          if (row['fieldRules'] == null || markdown is! String) {
            throw const FormatException('قواعد الحقول غير صالحة');
          }
          TemplateFieldRules.read(row['fieldRules'], markdown);
        } on FormatException {
          errors.add('قواعد حقول قالب غير صالحة: $id');
        }
      }
      if (title is! String || title.trim().isEmpty || title.length > 120) {
        errors.add('عنوان قالب غير صالح: $id');
      }
      if (markdown is! String ||
          markdown.trim().isEmpty ||
          markdown.length > 20000) {
        errors.add('محتوى قالب غير صالح: $id');
      }
      if (description is! String || description.length > 350) {
        errors.add('وصف قالب غير صالح: $id');
      }
      if (row['version'] is! int ||
          (row['version'] as int) < 1 ||
          row['archived'] is! bool) {
        errors.add('حالة قالب غير صالحة: $id');
      }
      final priority = row['priority'];
      if (priority != null && !priorities.contains(priority)) {
        errors.add('أولوية قالب غير صالحة: $id');
      }
      final icon = row['icon'];
      if (icon != null && !icons.contains(icon)) {
        errors.add('أيقونة قالب غير صالحة: $id');
      }
      final color = row['color'];
      if (color != null && !colors.contains(color)) {
        errors.add('لون قالب غير صالح: $id');
      }
      final log = row['changeLog'];
      if (log != null &&
          (log is! List ||
              log.length > maxChangeLog ||
              !log.every(_validEntry))) {
        errors.add('سجل تغييرات قالب غير صالح: $id');
      }
      final created = DateTime.tryParse(row['createdAt']?.toString() ?? '');
      final updated = DateTime.tryParse(row['updatedAt']?.toString() ?? '');
      if (created == null || updated == null || updated.isBefore(created)) {
        errors.add('تواريخ قالب غير صالحة: $id');
      }
    }
    return errors;
  }

  static List<Map<String, dynamic>> filter(List<Map<String, dynamic>> rows,
      {String query = '', bool archived = false}) {
    final wanted = SectionRecords.normalized(query.trim());
    return rows
        .where((row) =>
            row['archived'] == archived &&
            SectionRecords.normalized(
                    '${row['title']} ${row['description']} ${row['markdown']}')
                .contains(wanted))
        .toList()
      ..sort((a, b) {
        final byPriority = _rank(b).compareTo(_rank(a));
        return byPriority != 0
            ? byPriority
            : b['updatedAt'].toString().compareTo(a['updatedAt'].toString());
      });
  }

  /// Higher number shows first. A template without a priority counts as normal.
  static int _rank(Map<String, dynamic> row) => switch (row['priority']) {
        'high' => 3,
        'low' => 1,
        _ => 2,
      };
}
