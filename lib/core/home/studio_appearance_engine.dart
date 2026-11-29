import 'home_dynamic_cards.dart';
import 'dart:math' as math;

/// Accessible presets and bounded appearance mutations for authored cards.
/// This is a source-level contrast helper, not a full WCAG audit.
class StudioAppearanceEngine {
  static const palettes = <String, Map<String, String>>{
    'midnight': {
      'backgroundColor': '#17253F',
      'foregroundColor': '#FFFFFF',
      'gradientEndColor': '#293862'
    },
    'royal': {
      'backgroundColor': '#211A44',
      'foregroundColor': '#FFFFFF',
      'gradientEndColor': '#573D87'
    },
    'emerald': {
      'backgroundColor': '#0D4036',
      'foregroundColor': '#FFFFFF',
      'gradientEndColor': '#216859'
    },
    'paper': {
      'backgroundColor': '#F5F6FA',
      'foregroundColor': '#171A28',
      'gradientEndColor': '#EBEEF6'
    },
    'gold': {
      'backgroundColor': '#282015',
      'foregroundColor': '#FFF1C9',
      'gradientEndColor': '#534128'
    },
    'highContrastDark': {
      'backgroundColor': '#000000',
      'foregroundColor': '#FFFFFF',
      'gradientEndColor': '#090909'
    },
    'highContrastLight': {
      'backgroundColor': '#FFFFFF',
      'foregroundColor': '#000000',
      'gradientEndColor': '#F3F3F3'
    },
    'calmStudy': {
      'backgroundColor': '#0F2433',
      'foregroundColor': '#FFFFFF',
      'gradientEndColor': '#142F40'
    },
  };

  static double _luminance(String hex) {
    final r = _channel(int.parse(hex.substring(1, 3), radix: 16));
    final g = _channel(int.parse(hex.substring(3, 5), radix: 16));
    final b = _channel(int.parse(hex.substring(5, 7), radix: 16));
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  static double _channel(int part) {
    final v = part / 255.0;
    if (v <= 0.04045) return v / 12.92;
    // x^2.4 using dart:math pow in a pure library.
    return _pow24((v + 0.055) / 1.055);
  }

  static double _pow24(double value) => math.pow(value, 2.4).toDouble();

  static double contrast(String foreground, String background) {
    final a = _luminance(HomeDynamicCards.color(foreground, '#FFFFFF'));
    final b = _luminance(HomeDynamicCards.color(background, '#000000'));
    final lighter = a > b ? a : b;
    final darker = a > b ? b : a;
    return (lighter + 0.05) / (darker + 0.05);
  }

  static String bestForeground(String background, {String? gradientEnd}) {
    final bg = HomeDynamicCards.color(background, '#202C46');
    final end = HomeDynamicCards.color(gradientEnd, bg);
    final black = contrast('#000000', bg) < contrast('#000000', end)
        ? contrast('#000000', bg)
        : contrast('#000000', end);
    final white = contrast('#FFFFFF', bg) < contrast('#FFFFFF', end)
        ? contrast('#FFFFFF', bg)
        : contrast('#FFFFFF', end);
    return white >= black ? '#FFFFFF' : '#000000';
  }

  /// Static contrast preflight for the authored palette, including gradient
  /// endpoint. A green report is not a device/reader WCAG certification.
  static Map<String, double> contrastReport(String preset) {
    final colors = palettes[preset];
    if (colors == null) throw ArgumentError.value(preset, 'preset');
    final fg = colors['foregroundColor']!;
    return {
      'background': contrast(fg, colors['backgroundColor']!),
      'gradientEnd': contrast(fg, colors['gradientEndColor']!),
    };
  }

  static Map<String, dynamic> apply(Map<String, dynamic> card, String preset) {
    final colors = palettes[preset];
    if (colors == null || card['locked'] == true) return {...card};
    return {...card, ...colors, 'autoContrast': true, 'gradientStrength': 0.30};
  }

  static List<Map<String, dynamic>> applyGroup(
          Object? raw, String group, String preset) =>
      [
        for (final card in HomeDynamicCards.normalize(raw))
          if (card['group'] != group || card['locked'] == true)
            card
          else
            apply(card, preset),
      ];
}
