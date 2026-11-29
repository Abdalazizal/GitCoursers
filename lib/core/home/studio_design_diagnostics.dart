import 'studio_accessibility_audit.dart';
import 'home_dynamic_cards.dart';
import 'studio_appearance_engine.dart';
import 'studio_card_media.dart';
import 'studio_free_canvas.dart';

/// Read-only, offline-first inspection of the *current* authored design.
/// Findings are recommendations, not proof that the Flutter UI has been tested.
/// Never includes card body, image bytes, or other private content in output.
class StudioDesignIssue {
  const StudioDesignIssue(this.code, this.title, this.advice,
      {this.cardId = '', this.level = 'warning'});
  final String code;
  final String title;
  final String advice;
  final String cardId;
  final String level;

  Map<String, String> toJson() => {
        'code': code,
        'title': title,
        'advice': advice,
        'cardId': cardId,
        'level': level,
      };
}

class StudioDesignDiagnostics {
  static const maxFindings = 96;

  /// Inspects normalized card content, but also checks the incoming media
  /// budget to detect invalid content that normalization would quietly drop.
  static List<StudioDesignIssue> inspect(Object? rawCards, Object? rawCanvas) {
    final issues = <StudioDesignIssue>[];
    void add(String code, String title, String advice,
        {String cardId = '', String level = 'warning'}) {
      if (issues.length < maxFindings) {
        issues.add(StudioDesignIssue(code, title, advice,
            cardId: cardId, level: level));
      }
    }

    final cards = HomeDynamicCards.normalize(rawCards);
    if (rawCards is List && rawCards.length != cards.length) {
      add('INVALID_CARD', 'بطاقات لم تُقبل',
          'راجع تنسيق البيانات والمعرّفات المكررة؛ بعض العناصر غير صالحة.',
          level: 'error');
    }
    if (!StudioCardMedia.withinBudget(rawCards)) {
      add('MEDIA_BUDGET', 'وسائط غير صالحة أو زائدة',
          'استخدم PNG/JPEG صالحًا، صورة واحدة لكل بطاقة، ولا تتجاوز سقف التخزين.',
          level: 'error');
    }
    for (final card in cards) {
      final id = card['id'] as String;
      final background = card['backgroundColor'] as String;
      final foreground = card['foregroundColor'] as String;
      final strength = card['gradientStrength'] as num;
      final end = card['gradientEndColor'] as String;
      final startRatio =
          StudioAppearanceEngine.contrast(foreground, background);
      final endRatio = strength > 0
          ? StudioAppearanceEngine.contrast(foreground, end)
          : startRatio;
      if (card['autoContrast'] == false &&
          (startRatio < 4.5 || endRatio < 4.5)) {
        add('CARD_CONTRAST', 'تباين نص البطاقة منخفض',
            'فعّل تصحيح التباين أو اختر لون نص مناسبًا للخلفية والتدرج.',
            cardId: id);
      }
      if (card['weekdays'] is List && (card['weekdays'] as List).isEmpty) {
        add('NO_WEEKDAYS', 'البطاقة لن تظهر في أي يوم',
            'حدد يوم ظهور واحدًا على الأقل.',
            cardId: id);
      }
      final components = HomeDynamicCards.components(card['components']);
      if (components.isNotEmpty &&
          components.every((part) => part['visible'] == false)) {
        add('ALL_COMPONENTS_HIDDEN', 'كل مكونات البطاقة مخفية',
            'أظهر مكونًا واحدًا أو استخدم نص البطاقة عند الحاجة.',
            cardId: id);
      }
      for (final component in components) {
        if (component['type'] == 'image' &&
            (component['content'] as String).isEmpty) {
          add('IMAGE_ALT', 'صورة بلا وصف نصي',
              'أضف وصفًا واضحًا للصورة لتسهيل استخدام قارئ الشاشة.',
              cardId: id);
        }
        if (component['surfaceEnabled'] == true) {
          final componentForeground = component['customAccent'] == true
              ? component['accentColor'] as String
              : foreground;
          if (StudioAppearanceEngine.contrast(
                  componentForeground, component['surfaceColor'] as String) <
              4.5) {
            add('COMPONENT_CONTRAST', 'تباين مكوّن منخفض',
                'غيّر لون نص المكوّن أو خلفيته قبل الاعتماد.',
                cardId: id);
          }
        }
      }
    }

    // Supplemental deterministic WCAG-oriented preflight, not certification.
    for (final finding in StudioAccessibilityAudit.inspect(rawCards)) {
      if (!issues.any((existing) =>
              existing.cardId == finding.cardId &&
              existing.code == finding.code) &&
          issues.length < maxFindings) {
        issues.add(StudioDesignIssue(
            finding.code,
            'تنبيه إضافي لإمكانية الوصول',
            'راجع حجم النصوص ومناطق اللمس والتباين والأوصاف النصية. '
                'يجب اختبار قارئ الشاشة والأجهزة فعليًا.',
            cardId: finding.cardId,
            level: finding.severity));
      }
    }

    final normalizedCanvas = StudioFreeCanvas.normalize(rawCanvas);
    for (final device in StudioFreeCanvas.devices.keys) {
      final view = normalizedCanvas[device] as Map;
      if (view['enabled'] != true) continue;
      final positions =
          StudioFreeCanvas.resolved(cards, normalizedCanvas, device);
      final stored = view['tiles'] as Map;
      for (final card in cards) {
        final id = card['id'] as String;
        if (!stored.containsKey(id)) continue; // Auto-placement is intentional.
        final requested = stored[id];
        final actual = positions[id];
        if (actual != null &&
            requested is Map &&
            (requested['x'] != actual['x'] ||
                requested['y'] != actual['y'] ||
                requested['w'] != actual['w'] ||
                requested['h'] != actual['h'])) {
          add('CANVAS_REPAIRED', 'موضع قديم متعارض — $device',
              'أعد توزيع تخطيط هذا الجهاز لحفظ المواضع الصحيحة.',
              cardId: id);
        }
      }
    }
    return issues;
  }

  /// Explicit opt-in, reversible, local fix. Never unlocks or silently alters
  /// protected cards. Does not touch lesson content, tests, or school records.
  static List<Map<String, dynamic>> repairContrast(Object? rawCards) => [
        for (final card in HomeDynamicCards.normalize(rawCards))
          if (card['locked'] == true) card else _repairCard(card),
      ];

  static Map<String, dynamic> _repairCard(Map<String, dynamic> card) {
    final background = card['backgroundColor'] as String;
    final strength = card['gradientStrength'] as num;
    final foreground = StudioAppearanceEngine.bestForeground(background,
        gradientEnd: strength > 0 ? card['gradientEndColor'] as String : null);
    final parts = HomeDynamicCards.components(card['components']);
    return {
      ...card,
      'autoContrast': true,
      'foregroundColor': foreground,
      'components': [
        for (final part in parts)
          if (part['surfaceEnabled'] == true &&
              StudioAppearanceEngine.contrast(
                      part['customAccent'] == true
                          ? part['accentColor'] as String
                          : foreground,
                      part['surfaceColor'] as String) <
                  4.5)
            {
              ...part,
              'customAccent': true,
              'accentColor': StudioAppearanceEngine.bestForeground(
                  part['surfaceColor'] as String)
            }
          else
            part,
      ],
    };
  }

  static Map<String, dynamic> summary(Object? cards, Object? canvas) {
    final issues = inspect(cards, canvas);
    return {
      'format': 'smart-horizons-design-check',
      'version': 1,
      'scope': 'local-card-design-only',
      'productionApproved': false,
      'cardsInspected': HomeDynamicCards.normalize(cards).length,
      'findingCount': issues.length,
      'errors': issues.where((issue) => issue.level == 'error').length,
      'warnings': issues.where((issue) => issue.level == 'warning').length,
      'truncated': issues.length >= maxFindings,
      'issues': [for (final issue in issues) issue.toJson()],
    };
  }
}
