import 'home_dynamic_cards.dart';
import 'studio_appearance_engine.dart';

/// Curated offline multi-card workspaces. Batch insertion is all-or-nothing;
/// no layout, locked card, lesson data, or existing user card is overwritten.
class StudioTemplateCollections {
  static const collections = <String, Map<String, dynamic>>{
    'study_day': {
      'title': 'يوم دراسي متكامل',
      'group': 'يومي الدراسي',
      'palette': 'midnight',
      'cards': [
        ['خطة اليوم', 'study'],
        ['إنجاز اليوم', 'performance'],
        ['ملاحظات الحصة', 'notes'],
        ['تقدم المهام', 'live_chart']
      ]
    },
    'exams': {
      'title': 'الاستعداد للاختبارات',
      'group': 'اختباراتي',
      'palette': 'royal',
      'cards': [
        ['محاور المراجعة', 'study'],
        ['مؤشرات الاستعداد', 'performance'],
        ['نتائج المراجعة', 'chart'],
        ['ملاحظات قبل الاختبار', 'notes']
      ]
    },
    'progress': {
      'title': 'لوحة قياس الأداء',
      'group': 'مؤشرات الأداء',
      'palette': 'emerald',
      'cards': [
        ['ملخص النتائج', 'performance'],
        ['نشاط التعلم', 'live_chart'],
        ['مقارنة الأهداف', 'chart']
      ]
    },
    'projects': {
      'title': 'متابعة المشاريع والتكليفات',
      'group': 'مشاريعي',
      'palette': 'gold',
      'cards': [
        ['مشروع هذا الأسبوع', 'study'],
        ['نسبة التنفيذ', 'performance'],
        ['مخاطر وملاحظات', 'notes'],
        ['تقدم المراحل', 'chart']
      ]
    },
    'research': {
      'title': 'مساحة البحث والملخصات',
      'group': 'بحث وملخصات',
      'palette': 'paper',
      'cards': [
        ['مسودة البحث', 'notes'],
        ['مصادر ومهام', 'study'],
        ['أفكار أساسية', 'notes']
      ]
    },
    'weekly': {
      'title': 'مراجعة الأسبوع',
      'group': 'مراجعتي الأسبوعية',
      'palette': 'royal',
      'cards': [
        ['تقدم هذا الأسبوع', 'live_chart'],
        ['مهام متأخرة', 'study'],
        ['نقاط التحسين', 'notes'],
        ['خطة الأسبوع التالي', 'study']
      ]
    },
  };

  static int count(String id) =>
      (collections[id]?['cards'] as List?)?.length ?? 0;

  /// All cards are normalized through the existing guardrails and ID policy.
  static List<Map<String, dynamic>> install(Object? raw, String id) {
    final current = HomeDynamicCards.normalize(raw);
    final collection = collections[id];
    if (collection == null) throw const FormatException('مجموعة غير معروفة.');
    final specs = collection['cards'] as List;
    if (current.length + specs.length > HomeDynamicCards.maxCards) {
      throw const FormatException('لا توجد مساحة كافية لجميع بطاقات المجموعة.');
    }
    var group = collection['group'] as String;
    final existing = HomeDynamicCards.groups(current).toSet();
    if (existing.contains(group)) {
      var index = 2;
      while (existing.contains('$group ($index)')) {
        index++;
      }
      final suffix = ' ($index)';
      if (group.length + suffix.length > 32) {
        group = group.substring(0, 32 - suffix.length);
      }
      group += suffix;
    }
    final next = [...current];
    for (final spec in specs) {
      final values = spec as List;
      final card = HomeDynamicCards.normalizeCard({
        'id': HomeDynamicCards.nextId(next),
        'title': values[0],
        'body': '',
        'kind': 'note',
        'group': group,
        'components': HomeDynamicCards.starterComponents(values[1] as String),
        'visible': true,
        'locked': false,
        'favorite': false,
      });
      final styled =
          StudioAppearanceEngine.apply(card, collection['palette'] as String);
      next.add(styled);
    }
    return HomeDynamicCards.normalize(next);
  }
}
