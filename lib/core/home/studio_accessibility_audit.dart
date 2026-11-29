import 'home_dynamic_cards.dart';
import 'studio_appearance_engine.dart';
import 'studio_component_canvas.dart';

/// Deterministic static accessibility checks. These are not screen-reader,
/// focus traversal, WCAG compliance certification or device tests.
class StudioAccessibilityFinding {
  const StudioAccessibilityFinding(this.code, this.cardId, this.severity);
  final String code;
  final String cardId;
  final String severity;
}

class StudioAccessibilityAudit {
  static List<StudioAccessibilityFinding> inspect(Object? cards) {
    final findings = <StudioAccessibilityFinding>[];
    for (final card in HomeDynamicCards.normalize(cards)) {
      final id = card['id'] as String;
      final bg = card['backgroundColor'] as String;
      final fg = card['foregroundColor'] as String;
      final tail = card['gradientEndColor'] as String;
      final gradient = (card['gradientStrength'] as num) > 0;
      // Actual dashboard renderer can automatically replace foreground.
      final effective = card['autoContrast'] == true
          ? StudioAppearanceEngine.bestForeground(bg,
              gradientEnd: gradient ? tail : null)
          : fg;
      final minContrast = StudioAppearanceEngine.contrast(effective, bg);
      final tailContrast = gradient
          ? StudioAppearanceEngine.contrast(effective, tail)
          : minContrast;
      if (minContrast < 4.5 || tailContrast < 4.5) {
        findings
            .add(StudioAccessibilityFinding('TEXT_CONTRAST_AA', id, 'warning'));
      }
      for (final part in HomeDynamicCards.components(card['components'])) {
        if (part['visible'] == false) continue;
        final type = part['type'];
        if ((type == 'image' || type == 'remote_media') &&
            (part['content'] as String).trim().isEmpty) {
          findings.add(StudioAccessibilityFinding(
              type == 'remote_media'
                  ? 'MISSING_MEDIA_DESCRIPTION'
                  : 'MISSING_IMAGE_DESCRIPTION',
              id,
              'warning'));
        }
        if (type == 'action' && (part['content'] as String).trim().isEmpty) {
          findings.add(StudioAccessibilityFinding(
              'MISSING_ACTION_LABEL', id, 'warning'));
        }
        if ((part['fontScale'] as num).toDouble() < 0.90) {
          findings.add(StudioAccessibilityFinding(
              'SMALL_COMPONENT_TEXT', id, 'warning'));
        }
        // A custom foreground is not automatically corrected by the card's
        // auto-contrast setting. Check both ends of a gradient explicitly.
        if (part['customAccent'] == true && part['surfaceEnabled'] != true) {
          final custom = part['accentColor'] as String;
          final headRatio = StudioAppearanceEngine.contrast(custom, bg);
          final tailRatio = gradient
              ? StudioAppearanceEngine.contrast(custom, tail)
              : headRatio;
          if (headRatio < 4.5 || tailRatio < 4.5) {
            findings.add(StudioAccessibilityFinding(
                'COMPONENT_ACCENT_CONTRAST_AA', id, 'warning'));
          }
        }
        if (part['surfaceEnabled'] == true) {
          final surface = part['surfaceColor'] as String;
          final text = part['customAccent'] == true
              ? part['accentColor'] as String
              : effective;
          if (StudioAppearanceEngine.contrast(text, surface) < 4.5) {
            findings.add(StudioAccessibilityFinding(
                'SURFACE_TEXT_CONTRAST_AA', id, 'warning'));
          }
        }
      }
      final layouts = card['componentCanvasLayouts'];
      for (final device in StudioComponentCanvas.devices) {
        if (!StudioComponentCanvas.enabled(layouts, device)) continue;
        final parts = HomeDynamicCards.components(card['components']);
        final locations =
            StudioComponentCanvas.resolved(parts.length, layouts, device);
        for (final e in locations.entries) {
          // Warning about physically tiny touch targets. The viewport scale
          // is not known here; runtime/device inspection is still required.
          if (parts[e.key]['type'] == 'action' && e.value['h']! < 150) {
            findings.add(StudioAccessibilityFinding(
                'SMALL_ACTION_REGION_$device', id, 'warning'));
          }
        }
      }
    }
    return findings;
  }
}
