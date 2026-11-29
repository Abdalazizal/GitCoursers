import 'dart:convert';
import 'home_dynamic_cards.dart';
import 'studio_card_media.dart';

/// Reuse safely validated components across cards in the SAME local editor.
/// No HTML, network links, executable scripts or global clipboard data.
class StudioComponentTransfer {
  static List<Map<String, dynamic>> copy(Map<String, dynamic> card) {
    final raw = card['components'];
    final normalized = HomeDynamicCards.components(raw);
    if (raw is! List || raw.length != normalized.length) {
      throw const FormatException('مكونات المصدر غير صالحة للنسخ.');
    }
    return (jsonDecode(jsonEncode(normalized)) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// All or nothing. Never paste into locked cards or exceed image budgets.
  static List<Map<String, dynamic>> append(
      Object? rawCards, String targetId, Object? rawParts) {
    final cards = HomeDynamicCards.normalize(rawCards);
    final index = cards.indexWhere((e) => e['id'] == targetId);
    if (index < 0) throw const FormatException('البطاقة المستهدفة غير موجودة.');
    if (cards[index]['locked'] == true) {
      throw const FormatException('افتح قفل البطاقة قبل لصق مكونات جديدة.');
    }
    if (rawParts is! List || rawParts.isEmpty) {
      throw const FormatException('لا توجد مكونات منسوخة.');
    }
    final parts = HomeDynamicCards.components(rawParts);
    if (parts.length != rawParts.length) {
      throw const FormatException(
          'بعض المكونات غير مدعومة؛ لم يتم لصق أي مكوّن.');
    }
    final existing = HomeDynamicCards.components(cards[index]['components']);
    if (existing.length + parts.length > 24) {
      throw const FormatException('عدد مكونات البطاقة سيتجاوز الحد المسموح.');
    }
    final imageCount =
        [...existing, ...parts].where((p) => p['type'] == 'image').length;
    if (imageCount > StudioCardMedia.maxCardImages) {
      throw const FormatException('صورة واحدة كحد أقصى داخل البطاقة.');
    }
    cards[index] = {
      ...cards[index],
      'components': [...existing, ...parts]
    };
    if (!StudioCardMedia.withinBudget(cards)) {
      throw const FormatException('إجمالي الصور سيجاوز السعة المحلية الآمنة.');
    }
    return cards;
  }
}
