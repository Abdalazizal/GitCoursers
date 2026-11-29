import '../knowledge_templates.dart';
import '../../catalog/section_records.dart';
import 'template_pack.dart';
import 'template_pack_entry.dart';

class TemplateImportItem {
  const TemplateImportItem(this.index, this.entry, this.title, this.status);
  final int index;
  final TemplatePackEntry entry;
  final String title, status;
  bool get adds => status == 'add' || status == 'rename';
}

/// Add-only import. A derived ID prevents retries from resurrecting an edited
/// or archived import. Existing rows, metadata and revision histories stay intact.
class TemplateImportPlan {
  TemplateImportPlan._(this.items, this.next, this.added);
  final List<TemplateImportItem> items;
  final List<Map<String, dynamic>> next;
  final int added;
  static String _prefix(String text, int units) {
    final out = StringBuffer();
    var used = 0;
    for (final cp in text.runes) {
      final n = cp > 0xffff ? 2 : 1;
      if (used + n > units) break;
      out.writeCharCode(cp);
      used += n;
    }
    return out.toString().trimRight();
  }

  factory TemplateImportPlan.build(
      {required TemplatePack pack,
      required List<Map<String, dynamic>> local,
      required Set<int> selected,
      required DateTime now}) {
    if (KnowledgeTemplates.validate(local).isNotEmpty ||
        selected.any((i) => i < 0 || i >= pack.entries.length)) {
      throw const FormatException('بيانات محلية أو اختيار غير صالح');
    }
    final next = [...local],
        items = <TemplateImportItem>[],
        ids = {for (final row in local) row['id'] as String},
        titles = {
          for (final row in local)
            SectionRecords.normalized(row['title'] as String)
        },
        digests = {
          for (final row in local) TemplatePackEntry.fromLocal(row).digest
        };
    var added = 0;
    for (var i = 0; i < pack.entries.length; i++) {
      final e = pack.entries[i], id = 'import_${e.digest}';
      if (!selected.contains(i)) {
        items.add(TemplateImportItem(i, e, e.title, 'excluded'));
        continue;
      }
      if (digests.contains(e.digest)) {
        items.add(TemplateImportItem(i, e, e.title, 'same'));
        continue;
      }
      if (ids.contains(id)) {
        items.add(TemplateImportItem(i, e, e.title, 'previous'));
        continue;
      }
      if (next.length >= KnowledgeTemplates.maxTemplates) {
        items.add(TemplateImportItem(i, e, e.title, 'capacity'));
        continue;
      }
      var title = e.title, n = 1;
      while (titles.contains(SectionRecords.normalized(title))) {
        final suffix = ' (مستورد ${++n})';
        title = '${_prefix(e.title, 120 - suffix.length)}$suffix';
      }
      final row = KnowledgeTemplates.create(
          id: id,
          title: title,
          markdown: e.markdown,
          description: e.description,
          priority: e.priority,
          icon: e.icon,
          color: e.color,
          fieldRules: e.fieldRules,
          now: now);
      next.add(row);
      ids.add(id);
      titles.add(SectionRecords.normalized(title));
      digests.add(e.digest);
      added++;
      items.add(
          TemplateImportItem(i, e, title, title == e.title ? 'add' : 'rename'));
    }
    return TemplateImportPlan._(
        List.unmodifiable(items), List.unmodifiable(next), added);
  }
}
