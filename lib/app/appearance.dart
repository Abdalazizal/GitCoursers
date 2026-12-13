import 'widgets/horizon_flow.dart';
import 'widgets/academy_app_bar.dart';
import 'widgets/component_studio.dart';
import 'component_style.dart';
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import '../core/storage/local_store.dart';
import '../core/home/home_theme_backup.dart';
import 'horizon_theme_extension.dart';
import 'institution_visual_theme.dart';
import 'institution_visual_options.dart';
import 'institution_visual_profile.dart';
import 'widgets/institution_visual_sync_card.dart';
import 'widgets/institution_visual_options_card.dart';
import 'motion_prefs.dart';
import 'performance_profile.dart';
import 'widgets/performance_diagnostics_screen.dart';
import 'widgets/horizon_motion_list.dart';
import 'widgets/horizon_color_picker.dart';
import 'widgets/horizon_surfaces.dart';
import 'widgets/premium_stat_grid.dart';
import 'widgets/reference_design_shell.dart';
import 'widgets/reference_analytics.dart';
import 'widgets/academy_premium_menu.dart';

import '../core/errors/academy_error_text.dart';

class Appearance extends ChangeNotifier {
  /// The app's bundled Arabic typeface (pubspec `fonts`), V6.207.
  static const fontFamily = 'IBMPlexSansArabic';

  Appearance(this.store) {
    _restore();
  }
  final LocalStore store;
  static const palettes = <String, int>{
    'ملكي': 0xFF3155D9,
    'مستقبلي': 0xFF7952E8,
    'أكاديمي': 0xFF0878BE,
    'زمردي': 0xFF008E78,
    'ليلي فاخر': 0xFF4F86F7,
    'وردي ليلي': 0xFFD4537E,
  };

  /// New installations use the approved royal-blue reference; saved user
  /// preferences still override these defaults through _restore().
  /// _restore() still retains every previously saved user preference.
  int seed = 0xFF345B75;
  int? accent = 0xFF236781;
  int? background = 0xFFF0F7FC;
  int? surface = 0xFFFFFFFF;
  int? textColor;
  int? headingColor;
  int? buttonColor;
  int? borderColor;
  int? iconColor;
  int? progressColor;
  int? navigationColor = 0xFFE1EDF6;
  int? navigationTextColor = 0xFF173A56;
  int? headerColor = 0xFFF0F7FC;
  int? headerTextColor = 0xFF173A56;
  static const designs = <String, Map<String, int>>{
    'الآفاق الثلجي الشامل': {
      'seed': 0xFF345B75,
      'accent': 0xFF236781,
      'background': 0xFFF0F7FC,
      'surface': 0xFFFFFFFF,
      'navigation': 0xFFE1EDF6,
      'navigationText': 0xFF173A56,
      'header': 0xFFF0F7FC,
      'headerText': 0xFF173A56
    },
    'المرجع الزمردي الذهبي': {
      'seed': 0xFF00A991,
      'accent': 0xFFEAC678,
      'background': 0xFF061B1E,
      'surface': 0xFF0E292C
    },
    'المرجع الفحمي الذهبي': {
      'seed': 0xFFD4AF60,
      'accent': 0xFF73E1D3,
      'background': 0xFF101519,
      'surface': 0xFF1C2629
    },
    'المرجع البنفسجي الليلي': {
      'seed': 0xFF9876FF,
      'accent': 0xFF29D9E7,
      'background': 0xFF0A1025,
      'surface': 0xFF17203C
    },
    'شفق تفاعلي': {
      'seed': 0xFF8875F7,
      'accent': 0xFF4CE4DE,
      'background': 0xFF0B0D24,
      'surface': 0xFF1D2342
    },
    'المرجع الأزرق الملكي الداكن': {
      'seed': 0xFF45C9EF,
      'accent': 0xFFB7A6FF,
      'background': 0xFF071526,
      'surface': 0xFF11233C
    },

    // Nine alternate identities mapped to the nine supplied reference screens.
    // Their names are user-facing; all remain selectable throughout the app.
    'مرجع الاختبارات الملكي': {
      'seed': 0xFF00B8A4,
      'accent': 0xFFF6CB73,
      'background': 0xFF05191E,
      'surface': 0xFF10343A
    },
    'مرجع المختبرات التقني': {
      'seed': 0xFF32CEBE,
      'accent': 0xFFE7C66D,
      'background': 0xFF071824,
      'surface': 0xFF102C39
    },
    'مرجع الملخصات المعرفي': {
      'seed': 0xFF20B9A9,
      'accent': 0xFFE9C477,
      'background': 0xFF061923,
      'surface': 0xFF142D38
    },
    'مرجع الإدارة المؤسسية': {
      'seed': 0xFF00A68F,
      'accent': 0xFFDCC277,
      'background': 0xFF071C20,
      'surface': 0xFF122D32
    },
    'مرجع الرئيسية الذهبي': {
      'seed': 0xFF0CC8AB,
      'accent': 0xFFF7CE7E,
      'background': 0xFF041C22,
      'surface': 0xFF0E353B
    },
    'مرجع المساعد الذكي': {
      'seed': 0xFF36D7C7,
      'accent': 0xFFEACD82,
      'background': 0xFF061923,
      'surface': 0xFF0F3039
    },
    'مرجع متابعة التقدم': {
      'seed': 0xFF00C8BA,
      'accent': 0xFFFFD77E,
      'background': 0xFF071C25,
      'surface': 0xFF11333E
    },
    'مرجع قاعة التعلم': {
      'seed': 0xFF2DC8BA,
      'accent': 0xFFF4D38C,
      'background': 0xFF071C25,
      'surface': 0xFF14323E
    },
    'مرجع المكتبة الرقمية': {
      'seed': 0xFF18D2B7,
      'accent': 0xFFEAC16C,
      'background': 0xFF061A23,
      'surface': 0xFF0F3039
    },

    'نيون أكاديمي': {
      'seed': 0xFF7C3AED,
      'accent': 0xFF22D3EE,
      'background': 0xFF0A0E1F,
      'surface': 0xFF141A33
    },
    'زمردي ذهبي': {
      'seed': 0xFF14B8A6,
      'accent': 0xFFE8C170,
      'background': 0xFF071A19,
      'surface': 0xFF0E2A28
    },
    'أفق أزرق سماوي': {
      'seed': 0xFF087BEF,
      'accent': 0xFF20DCCF,
      'background': 0xFFF1F6FF,
      'surface': 0xFFFFFFFF
    },
    'المرجع الأزرق الملكي': {
      'seed': 0xFF0875E8,
      'accent': 0xFF11D4E8,
      'background': 0xFFEFF6FF,
      'surface': 0xFFFFFFFF,
      'navigation': 0xFF081F4C,
      'navigationText': 0xFFF3F8FF,
      'header': 0xFFEFF6FF,
      'headerText': 0xFF0A2865
    },
    'Horizon Signature': {
      'seed': 0xFF0D9488,
      'accent': 0xFFF59E0B,
      'background': 0xFFF4F8F7,
      'surface': 0xFFFFFFFF
    },
    'Premium Academy': {
      'seed': 0xFF5149BD,
      'accent': 0xFFEEA93B,
      'background': 0xFFF6F4FF,
      'surface': 0xFFFFFFFF
    },
    'Modern Dark': {
      'seed': 0xFF7D9AFF,
      'accent': 0xFF53D5C7,
      'background': 0xFF101526,
      'surface': 0xFF202A42
    },
    'Calm Learning': {
      'seed': 0xFF297E70,
      'accent': 0xFF7DAF91,
      'background': 0xFFF0F7F5,
      'surface': 0xFFFFFFFF
    },
    'Dynamic Learning': {
      'seed': 0xFF7554EB,
      'accent': 0xFFFB657E,
      'background': 0xFFF8F6FF,
      'surface': 0xFFFFFFFF
    },
    'Classic Academic': {
      'seed': 0xFF194E82,
      'accent': 0xFFB98742,
      'background': 0xFFF7F8FA,
      'surface': 0xFFFFFFFF
    },
    'Custom Studio': {
      'seed': 0xFF7952E8,
      'accent': 0xFF20B9B1,
      'background': 0xFFF4F7FC,
      'surface': 0xFFFFFFFF
    },
    'Aurora Glass': {
      'seed': 0xFF4F46E5,
      'accent': 0xFF06B6D4,
      'background': 0xFFF3F7FF,
      'surface': 0xFFFFFFFF
    },
    'Graphite Pro': {
      'seed': 0xFF769BFF,
      'accent': 0xFF3CE0C9,
      'background': 0xFF111827,
      'surface': 0xFF1F2937
    },
    'Solar Warm': {
      'seed': 0xFFC15A1C,
      'accent': 0xFFE4A63D,
      'background': 0xFFFFF8EF,
      'surface': 0xFFFFFFFF
    },
    'Emerald Studio': {
      'seed': 0xFF087A69,
      'accent': 0xFF87B886,
      'background': 0xFFF0F9F4,
      'surface': 0xFFFFFFFF
    },
  };

  /// The exact active library entry; not guessed from a shared seed color.
  String? activeDesignName = 'الآفاق الثلجي الشامل';
  ThemeMode mode = ThemeMode.light;
  bool motion = true;

  /// Rich timing (longer and further) instead of subtle; see [MotionPrefs].
  bool motionRich = false;
  MotionStyle motionStyle = MotionStyle.slide;
  bool motionStagger = false;

  /// Global sidebar layout, edited only in Appearance Studio.
  String institutionVisualMode = 'application';
  InstitutionVisualOptions institutionOptions =
      const InstitutionVisualOptions();
  bool _savingInstitutionOptions = false;
  String navigationStyle = 'royal'; // royal, classic, minimal
  bool glass = true;

  /// Rendering quality; independent of palette, accessibility and saved themes.
  PerformanceProfile performanceProfile = PerformanceProfile.smooth;
  double radius = 18;
  double fontScale = 1;

  /// Button shape and size, card style, density, typeface and icon badges
  /// for every screen (component studio, V6.207 phase 6).
  ComponentStyle components = ComponentStyle.defaults;

  /// Up to eight complete user-owned color/typography designs, portable via
  /// HomeThemeBackup together with the active palette.
  Map<String, Map<String, dynamic>> savedThemes = {};

  /// The one motion scale the whole app reads from.
  MotionPrefs get motionPrefs => MotionPrefs(
      enabled: motion,
      rich: motionRich,
      style: motionStyle,
      stagger: motionStagger);

  /// Reads the motion scale straight from storage for screens that do not
  /// hold an [Appearance]. Any unreadable value falls back to defaults.
  static MotionPrefs readMotion(LocalStore store) {
    try {
      final raw = store.read('appearance_v1');
      if (raw == null) return MotionPrefs.defaults;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return MotionPrefs.fromJson({
        'enabled': data['motion'],
        'rich': data['motionRich'],
        'style': data['motionStyle'],
        'stagger': data['motionStagger']
      });
    } catch (_) {
      return MotionPrefs.defaults;
    }
  }

  Map<String, dynamic> _themeSnapshot() => {
        'seed': seed,
        'accent': accent,
        'background': background,
        'surface': surface,
        'textColor': textColor,
        'headingColor': headingColor,
        'buttonColor': buttonColor,
        'borderColor': borderColor,
        'iconColor': iconColor,
        'progressColor': progressColor,
        'navigationColor': navigationColor,
        'navigationTextColor': navigationTextColor,
        'headerColor': headerColor,
        'headerTextColor': headerTextColor,
        'mode': mode.name,
        'motion': motion,
        'glass': glass,
        'navigationStyle': navigationStyle,
        'radius': radius,
        'fontScale': fontScale,
      };

  static Map<String, Map<String, dynamic>> normalizeSavedThemes(Object? raw) {
    final results = <String, Map<String, dynamic>>{};
    if (raw is! Map) return results;
    const colors = <String>[
      'seed',
      'accent',
      'background',
      'surface',
      'textColor',
      'headingColor',
      'buttonColor',
      'borderColor',
      'iconColor',
      'progressColor',
      'navigationColor',
      'navigationTextColor',
      'headerColor',
      'headerTextColor',
    ];
    for (final entry in raw.entries) {
      if (results.length >= 8) break;
      final name = entry.key;
      if (name is! String ||
          name.trim().isEmpty ||
          name.length > 40 ||
          entry.value is! Map) {
        continue;
      }
      final palette = entry.value as Map;
      final seed = palette['seed'];
      final font = palette['fontScale'];
      final radius = palette['radius'];
      final mode = palette['mode'];
      if (seed is! int ||
          seed < 0 ||
          seed > 0xFFFFFFFF ||
          font is! num ||
          font < .85 ||
          font > 1.3 ||
          radius is! num ||
          radius < 8 ||
          radius > 30 ||
          !['light', 'dark', 'system'].contains(mode) ||
          palette['motion'] is! bool ||
          palette['glass'] is! bool) {
        continue;
      }
      var bad = false;
      for (final field in colors) {
        final value = palette[field];
        if (value != null &&
            (value is! int || value < 0 || value > 0xFFFFFFFF)) {
          bad = true;
        }
      }
      if (bad) continue;
      results[name] = <String, dynamic>{
        for (final field in colors) field: palette[field],
        'mode': mode,
        'motion': palette['motion'],
        'glass': palette['glass'],
        'radius': radius.toDouble(),
        'fontScale': font.toDouble(),
        'navigationStyle': const {'royal', 'classic', 'minimal'}
                .contains(palette['navigationStyle'])
            ? palette['navigationStyle']
            : 'royal',
      };
    }
    return results;
  }

  Future<void> saveNamedTheme(String name) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty ||
        normalizedName.length > 40 ||
        (savedThemes.length >= 8 && !savedThemes.containsKey(normalizedName))) {
      throw const FormatException('اسم غير صالح أو تجاوزت ثمانية تصاميم');
    }
    savedThemes[normalizedName] = _themeSnapshot();
    await _persist();
  }

  Future<void> applyNamedTheme(String name) async {
    final theme = savedThemes[name];
    if (theme == null) throw const FormatException('التصميم المحفوظ غير موجود');
    seed = theme['seed'] as int;
    accent = theme['accent'] as int?;
    background = theme['background'] as int?;
    surface = theme['surface'] as int?;
    textColor = theme['textColor'] as int?;
    headingColor = theme['headingColor'] as int?;
    buttonColor = theme['buttonColor'] as int?;
    borderColor = theme['borderColor'] as int?;
    iconColor = theme['iconColor'] as int?;
    progressColor = theme['progressColor'] as int?;
    navigationColor = theme['navigationColor'] as int?;
    navigationTextColor = theme['navigationTextColor'] as int?;
    headerColor = theme['headerColor'] as int?;
    headerTextColor = theme['headerTextColor'] as int?;
    mode = ThemeMode.values.firstWhere((v) => v.name == theme['mode']);
    motion = theme['motion'] as bool;
    glass = theme['glass'] as bool;
    radius = (theme['radius'] as num).toDouble();
    fontScale = (theme['fontScale'] as num).toDouble();
    navigationStyle = theme['navigationStyle'] as String? ?? 'royal';
    activeDesignName =
        null; // This is a saved custom design, not a library entry.
    await _persist();
  }

  Future<void> deleteNamedTheme(String name) async {
    savedThemes.remove(name);
    await _persist();
  }

  void _restore() {
    try {
      institutionOptions = InstitutionVisualOptions.read(
          store.read(InstitutionVisualOptions.storageKey));
      final institutional = store.read('institution_visual_mode_v1');
      if (InstitutionVisualTheme.modes.contains(institutional)) {
        institutionVisualMode = institutional!;
      }
      String? raw = store.read('appearance_v1');
      try {
        final snapshots = store.readRecords(HomeThemeBackup.key);
        if (snapshots.isNotEmpty &&
            HomeThemeBackup.validate(snapshots).isEmpty) {
          raw = jsonEncode({
            for (final entry in snapshots.first.entries)
              if (entry.key != 'id' && entry.key != 'title')
                entry.key: entry.value
          });
        }
      } catch (_) {/* Retain the last known raw theme on corrupt snapshots. */}
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      seed = (data['seed'] as num?)?.toInt() ?? seed;
      accent = (data['accent'] as num?)?.toInt();
      background = (data['background'] as num?)?.toInt();
      surface = (data['surface'] as num?)?.toInt();
      textColor = (data['textColor'] as num?)?.toInt();
      headingColor = (data['headingColor'] as num?)?.toInt();
      buttonColor = (data['buttonColor'] as num?)?.toInt();
      borderColor = (data['borderColor'] as num?)?.toInt();
      iconColor = (data['iconColor'] as num?)?.toInt();
      progressColor = (data['progressColor'] as num?)?.toInt();
      navigationColor = (data['navigationColor'] as num?)?.toInt();
      navigationTextColor = (data['navigationTextColor'] as num?)?.toInt();
      headerColor = (data['headerColor'] as num?)?.toInt();
      headerTextColor = (data['headerTextColor'] as num?)?.toInt();
      mode = ThemeMode.values.firstWhere((v) => v.name == data['mode'],
          orElse: () => ThemeMode.system);
      motion = data['motion'] as bool? ?? true;
      motionRich = data['motionRich'] as bool? ?? false;
      motionStyle = MotionPrefs.fromJson({'style': data['motionStyle']}).style;
      motionStagger = data['motionStagger'] as bool? ?? false;
      glass = data['glass'] as bool? ?? true;
      performanceProfile =
          PerformanceProfileDetails.fromStored(data['performanceProfile']);
      radius = (data['radius'] as num?)?.toDouble() ?? 18;
      fontScale = (data['fontScale'] as num?)?.toDouble() ?? 1;
      components = ComponentStyle.fromJson(data['components']);
      savedThemes = normalizeSavedThemes(data['savedThemes']);
      final active = data['activeDesignName'];
      activeDesignName =
          active is String && designs.containsKey(active) ? active : null;
      final savedStyle = data['navigationStyle'];
      if (const {'royal', 'classic', 'minimal'}.contains(savedStyle)) {
        navigationStyle = savedStyle as String;
      } else {
        final legacy = store.read('visual_nav_variant_v400');
        if (const {'royal', 'classic', 'minimal'}.contains(legacy)) {
          navigationStyle = legacy!;
        }
      }
    } catch (_) {/* Invalid settings fall back to safe defaults. */}
  }

  Future<void> update(
      {int? color,
      ThemeMode? themeMode,
      bool? animations,
      bool? translucent,
      double? corners,
      double? textScale,
      int? accentColor,
      int? backgroundColor,
      int? surfaceColor,
      bool? richMotion,
      MotionStyle? style,
      bool? staggerLists,
      PerformanceProfile? renderingProfile}) async {
    performanceProfile = renderingProfile ?? performanceProfile;
    motionRich = richMotion ?? motionRich;
    motionStyle = style ?? motionStyle;
    motionStagger = staggerLists ?? motionStagger;
    if (color != null ||
        accentColor != null ||
        backgroundColor != null ||
        surfaceColor != null) {
      activeDesignName = null;
    }
    seed = color ?? seed;
    accent = accentColor ?? accent;
    background = backgroundColor ?? background;
    surface = surfaceColor ?? surface;
    mode = themeMode ?? mode;
    motion = animations ?? motion;
    glass = translucent ?? glass;
    radius = corners ?? radius;
    fontScale = textScale ?? fontScale;
    await _persist();
  }

  Future<void> _persist() async {
    notifyListeners();
    final data = <String, dynamic>{
      'seed': seed,
      'accent': accent,
      'background': background,
      'surface': surface,
      'mode': mode.name,
      'motion': motion,
      'glass': glass,
      'radius': radius,
      'fontScale': fontScale,
      'performanceProfile': performanceProfile.name,
      'navigationStyle': navigationStyle,
      'activeDesignName': activeDesignName,
      'motionRich': motionRich,
      'motionStyle': motionStyle.name,
      'motionStagger': motionStagger,
      'textColor': textColor,
      'headingColor': headingColor,
      'buttonColor': buttonColor,
      'borderColor': borderColor,
      'iconColor': iconColor,
      'progressColor': progressColor,
      'navigationColor': navigationColor,
      'navigationTextColor': navigationTextColor,
      'headerColor': headerColor,
      'headerTextColor': headerTextColor,
      'savedThemes': savedThemes,
      'components': components.toJson(),
    };
    await store.writeAppearanceSnapshot(data);
  }

  /// Changes the component style of the whole app and saves it.
  Future<void> updateComponents(ComponentStyle next) async {
    components = next;
    await _persist();
  }

  Future<void> updateInstitutionVisualMode(String mode) async {
    if (!InstitutionVisualTheme.modes.contains(mode)) {
      throw const FormatException('نمط غير معروف');
    }
    if (_savingInstitutionOptions) {
      throw StateError('institution appearance busy');
    }
    _savingInstitutionOptions = true;
    try {
      await store.write('institution_visual_mode_v1', mode);
      institutionVisualMode = mode;
      notifyListeners();
    } finally {
      _savingInstitutionOptions = false;
    }
  }

  Future<void> updateInstitutionOptions(InstitutionVisualOptions next) async {
    if (_savingInstitutionOptions) {
      throw StateError('institution appearance busy');
    }
    final raw = next.encode();
    _savingInstitutionOptions = true;
    try {
      await store.write(InstitutionVisualOptions.storageKey, raw);
      institutionOptions = next;
      notifyListeners();
    } finally {
      _savingInstitutionOptions = false;
    }
  }

  InstitutionVisualProfile get institutionProfile =>
      InstitutionVisualProfile(institutionVisualMode, institutionOptions);
  Future<void> applyInstitutionCloudProfile(String uid,
      InstitutionVisualProfile next, InstitutionVisualProfile expected) async {
    if (_savingInstitutionOptions ||
        store.activeAccount != uid ||
        institutionProfile.fingerprint != expected.fingerprint) {
      throw StateError('institution appearance changed');
    }
    next.toJson();
    _savingInstitutionOptions = true;
    try {
      final modeRaw = store.read('institution_visual_mode_v1'),
          optionsRaw = store.read(InstitutionVisualOptions.storageKey);
      final stored = InstitutionVisualProfile(
          InstitutionVisualTheme.modes.contains(modeRaw)
              ? modeRaw!
              : 'application',
          InstitutionVisualOptions.read(optionsRaw));
      if (stored.fingerprint != expected.fingerprint) {
        throw StateError('institution appearance changed');
      }
      await store.writeInstitutionVisualProfile(
          uid: uid,
          mode: next.mode,
          options: next.options.encode(),
          expectedMode: modeRaw,
          expectedOptions: optionsRaw);
      institutionVisualMode = next.mode;
      institutionOptions = next.options;
      notifyListeners();
    } finally {
      _savingInstitutionOptions = false;
    }
  }

  Future<void> updateNavigationStyle(String style) async {
    if (!const {'royal', 'classic', 'minimal'}.contains(style)) {
      throw const FormatException('نمط القائمة غير معروف');
    }
    final previous = navigationStyle;
    navigationStyle = style;
    try {
      await _persist();
    } catch (_) {
      navigationStyle = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setRole(String role, int? color) async {
    activeDesignName = null;
    switch (role) {
      case 'text':
        textColor = color;
        break;
      case 'heading':
        headingColor = color;
        break;
      case 'button':
        buttonColor = color;
        break;
      case 'border':
        borderColor = color;
        break;
      case 'icon':
        iconColor = color;
        break;
      case 'progress':
        progressColor = color;
        break;
      case 'navigation':
        navigationColor = color;
        break;
      case 'navigationText':
        navigationTextColor = color;
        break;
      case 'header':
        headerColor = color;
        break;
      case 'headerText':
        headerTextColor = color;
        break;
      case 'accent':
        accent = color;
        break;
      case 'background':
        background = color;
        break;
      case 'surface':
        surface = color;
        break;
      default:
        throw const FormatException('Unknown color role');
    }
    await _persist();
  }

  Future<void> applyDesign(String name) async {
    final values = designs[name];
    if (values == null) throw const FormatException('Unknown design');
    final previous = _themeSnapshot();
    final previousActive = activeDesignName;
    activeDesignName = name;
    seed = values['seed']!;
    accent = values['accent'];
    background = values['background'];
    surface = values['surface'];
    textColor = null;
    headingColor = null;
    buttonColor = null;
    navigationColor = values['navigation'] ??
        (Color(values['background']!).computeLuminance() < .18
            ? values['background']
            : Color.lerp(Color(values['seed']!), const Color(0xFF071B3C), .76)!
                .toARGB32());
    navigationTextColor = values['navigationText'] ??
        contrastOn(Color(navigationColor!)).toARGB32();
    headerColor = values['header'] ?? values['background'];
    headerTextColor =
        values['headerText'] ?? contrastOn(Color(headerColor!)).toARGB32();
    borderColor = null;
    iconColor = null;
    progressColor = null;
    final base = Color(values['background']!);
    mode = base.computeLuminance() < .18 ? ThemeMode.dark : ThemeMode.light;
    try {
      await _persist();
    } catch (_) {
      // Storage failures should not leave a palette looking successfully
      // applied in memory when IndexedDB still holds the previous colors.
      activeDesignName = previousActive;
      seed = previous['seed'] as int;
      accent = previous['accent'] as int?;
      background = previous['background'] as int?;
      surface = previous['surface'] as int?;
      textColor = previous['textColor'] as int?;
      headingColor = previous['headingColor'] as int?;
      buttonColor = previous['buttonColor'] as int?;
      navigationColor = previous['navigationColor'] as int?;
      navigationTextColor = previous['navigationTextColor'] as int?;
      headerColor = previous['headerColor'] as int?;
      headerTextColor = previous['headerTextColor'] as int?;
      borderColor = previous['borderColor'] as int?;
      iconColor = previous['iconColor'] as int?;
      progressColor = previous['progressColor'] as int?;
      mode = ThemeMode.values
          .firstWhere((entry) => entry.name == previous['mode']);
      notifyListeners();
      rethrow;
    }
  }

  static double contrastRatio(Color first, Color second) {
    final a = first.computeLuminance();
    final b = second.computeLuminance();
    return ((a > b ? a : b) + .05) / ((a < b ? a : b) + .05);
  }

  /// Near-black or white, whichever reads better on [background]. The
  /// switch point is where both give the same contrast (luminance about
  /// 0.2); a fixed 0.4 left white text at about 3:1 on mid-tone colors.
  static Color contrastOn(Color background) =>
      contrastRatio(const Color(0xFF111827), background) >
              contrastRatio(Colors.white, background)
          ? const Color(0xFF111827)
          : Colors.white;

  /// [color], moved towards black or white only as far as needed to reach
  /// [min] contrast on [against] (WCAG 2.x AA: 4.5 for text, 3 for large
  /// text and controls). Colors that already pass are returned unchanged, so
  /// a chosen identity keeps its hue in both modes.
  static Color ensureContrast(Color color, Color against, {double min = 4.5}) {
    if (contrastRatio(color, against) >= min) return color;
    final target = contrastRatio(Colors.white, against) >=
            contrastRatio(Colors.black, against)
        ? Colors.white
        : Colors.black;
    for (var step = 1; step < 20; step++) {
      final moved = Color.lerp(color, target, step / 20)!;
      if (contrastRatio(moved, against) >= min) return moved;
    }
    return target;
  }

  /// A saved surface color as it should appear in [brightness]: a light
  /// header or navigation color chosen for the light theme becomes a calm
  /// dark tone in the dark theme (and the reverse), instead of a light bar
  /// on a dark page.
  static Color forMode(Color color, Brightness brightness, Color page) {
    final luminance = color.computeLuminance();
    if (brightness == Brightness.dark && luminance > .42) return page;
    if (brightness == Brightness.light && luminance < .18) return page;
    return color;
  }

  Future<void> reset() async {
    // Reset to the snow identity. Existing saved user themes stay untouched.
    components = ComponentStyle.defaults;
    accent = 0xFF236781;
    background = 0xFFF0F7FC;
    surface = 0xFFFFFFFF;
    textColor = null;
    headingColor = null;
    buttonColor = null;
    navigationColor = 0xFFE1EDF6;
    navigationTextColor = 0xFF173A56;
    headerColor = 0xFFF0F7FC;
    headerTextColor = 0xFF173A56;
    borderColor = null;
    iconColor = null;
    progressColor = null;
    await update(
        color: 0xFF345B75,
        themeMode: ThemeMode.light,
        animations: true,
        translucent: true,
        corners: 18,
        textScale: 1,
        renderingProfile: PerformanceProfile.smooth);
  }

  // Bounded theme cache. The complete set of inputs is keyed explicitly so
  // live studio previews that mutate fields directly cannot return stale colors.
  final _themes = <Brightness, (Object, ThemeData)>{};
  ThemeData theme(Brightness brightness) {
    final signature = (
      seed,
      accent,
      background,
      surface,
      textColor,
      headingColor,
      buttonColor,
      borderColor,
      iconColor,
      progressColor,
      navigationColor,
      navigationTextColor,
      headerColor,
      headerTextColor,
      radius,
      performanceProfile,
      motion,
      motionRich,
      motionStyle,
      motionStagger,
      glass,
      fontScale,
      institutionVisualMode,
      institutionOptions.palette,
      institutionOptions.spacing,
      institutionOptions.radius,
      components
    );
    final cached = _themes[brightness];
    if (cached != null && cached.$1 == signature) return cached.$2;
    final value = _buildTheme(brightness);
    _themes[brightness] = (signature, value);
    return value;
  }

  ThemeData _buildTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    // A saved dark reference palette must not leave the *light* theme with
    // near-black backgrounds (or vice versa) when the user toggles modes.
    // Preserve the stored palette unchanged; derive only the opposite-mode
    // rendering from it. Explicitly selected matching-mode palettes remain
    // exact, and neither records nor named designs are rewritten.
    final rawBg = background == null
        ? (dark ? const Color(0xFF0A0E1F) : const Color(0xFFF4F8F7))
        : Color(background!);
    final rawSurface = surface == null
        ? (dark ? const Color(0xFF141A33) : Colors.white)
        : Color(surface!);
    final bg = dark && rawBg.computeLuminance() > .42
        ? Color.lerp(const Color(0xFF0A0E1F), Color(seed), .12)!
        : !dark && rawBg.computeLuminance() < .18
            ? Color.lerp(const Color(0xFFF4F8F7), Color(seed), .035)!
            : rawBg;
    final surfaceColor = dark && rawSurface.computeLuminance() > .42
        ? Color.lerp(const Color(0xFF141A33), Color(seed), .12)!
        : !dark && rawSurface.computeLuminance() < .18
            ? Colors.white
            : rawSurface;
    final generated =
        ColorScheme.fromSeed(seedColor: Color(seed), brightness: brightness);
    // Primary and accent colors are also used for text (links, text buttons,
    // selected labels), so each keeps at least 4.5:1 on the page and on cards
    // in this mode. A dark accent chosen for the light theme becomes a
    // lighter tone of the same hue in the dark theme, and vice versa.
    // 5:1 rather than the 4.5 minimum leaves room for the tinted containers
    // these colors also sit on.
    Color readable(Color color) =>
        ensureContrast(ensureContrast(color, surfaceColor, min: 5), bg, min: 5);
    // A saved text color that is not readable in this mode (navy chosen for
    // the light theme, shown on a dark page) gives way to the clearest one.
    Color text(int? saved, Color on) =>
        saved == null || contrastRatio(Color(saved), on) < 4.5
            ? contrastOn(on)
            : Color(saved);
    final secondary =
        readable(accent == null ? generated.secondary : Color(accent!));
    final primary = readable(generated.primary);
    final scheme = generated.copyWith(
      primary: primary,
      onPrimary: contrastOn(primary),
      secondary: secondary,
      onSecondary: contrastOn(secondary),
      surface: surfaceColor,
      onSurface: text(textColor, surfaceColor),
      onSurfaceVariant:
          ensureContrast(generated.onSurfaceVariant, surfaceColor),
      error: readable(generated.error),
      onError: contrastOn(readable(generated.error)),
      outline: borderColor == null ? generated.outline : Color(borderColor!),
    );
    final foreground = text(textColor, bg);
    final heading = headingColor == null ? foreground : text(headingColor, bg);
    final header =
        headerColor == null ? bg : forMode(Color(headerColor!), brightness, bg);
    // Selected chips and segments are tinted with the primary color; their
    // label keeps 4.5:1 on that tint, not only on a plain card.
    final selectedTint =
        Color.alphaBlend(scheme.primary.withValues(alpha: .25), surfaceColor);
    final onSelected = ensureContrast(scheme.secondary, selectedTint);
    final headerInk = text(headerTextColor, header);
    final baseText = ThemeData(
            useMaterial3: true,
            brightness: brightness,
            fontFamily: components.typeface == Typeface.plex
                ? Appearance.fontFamily
                : null)
        .textTheme;
    final typography =
        baseText.apply(bodyColor: foreground, displayColor: heading).copyWith(
              titleLarge: baseText.titleLarge?.copyWith(color: heading),
              titleMedium: baseText.titleMedium?.copyWith(color: heading),
              titleSmall: baseText.titleSmall?.copyWith(color: heading),
              headlineSmall: baseText.headlineSmall?.copyWith(color: heading),
              headlineMedium: baseText.headlineMedium?.copyWith(color: heading),
            );
    // Reference images use gold for the primary call-to-action on dark cards,
    // while teal identifies selection and progress. User overrides win.
    final action = buttonColor == null
        ? (dark ? scheme.secondary : scheme.primary)
        : Color(buttonColor!);
    return ThemeData(
      useMaterial3: true, brightness: brightness, colorScheme: scheme,
      fontFamily:
          components.typeface == Typeface.plex ? Appearance.fontFamily : null,
      scaffoldBackgroundColor: bg,
      // V4.33: shared comfortable hit targets, keyboard focus and calm
      // scrolling feedback on desktop, tablet and mobile. Each reads the
      // active color palette rather than a hard-coded page identity.
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: components.visualDensity,
      focusColor: scheme.primary.withValues(alpha: .15),
      hoverColor: scheme.primary.withValues(alpha: .07),
      splashColor: scheme.secondary.withValues(alpha: .14),
      textSelectionTheme: TextSelectionThemeData(
          cursorColor: scheme.primary,
          selectionColor: scheme.primary.withValues(alpha: .27),
          selectionHandleColor: scheme.primary),
      scrollbarTheme: ScrollbarThemeData(
          thumbVisibility: const WidgetStatePropertyAll(false),
          thumbColor: WidgetStatePropertyAll(
              scheme.primary.withValues(alpha: dark ? .48 : .32)),
          trackColor: WidgetStatePropertyAll(
              scheme.outlineVariant.withValues(alpha: .10)),
          radius: const Radius.circular(100),
          thickness: const WidgetStatePropertyAll(6)),
      // Legacy DropdownButton popup surfaces use ThemeData.canvasColor.
      // Keep them aligned with modern DropdownMenu and PopupMenu widgets.
      canvasColor: surfaceColor,
      pageTransitionsTheme: PageTransitionsTheme(builders: {
        for (final platform in TargetPlatform.values)
          platform: HorizonPageTransitionsBuilder(motionPrefs)
      }),
      // V3.94: the same identity now reaches dialogs, menus, tiles and
      // secondary actions, not just feature headers. Every color follows the
      // active preset or explicit color customization.
      tooltipTheme: TooltipThemeData(
          waitDuration: const Duration(milliseconds: 430),
          showDuration: const Duration(milliseconds: 1700),
          decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(10),
              border:
                  Border.all(color: scheme.secondary.withValues(alpha: .36))),
          textStyle: TextStyle(color: foreground, fontSize: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9)),
      // Legacy DropdownButton controls inherit canvasColor, textTheme and
      // colorScheme. ThemeData has no dropdownButtonTheme parameter in the
      // supported Flutter SDK; component-level settings are owned by
      // AcademySelectField instead.
      // Consistent dropdown design across academic calendar, coursework,
      // administration and student screens; reacts to the selected identity.
      dropdownMenuTheme: DropdownMenuThemeData(
          inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: scheme.primary.withValues(alpha: dark ? .15 : .055),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: scheme.outlineVariant)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: .65))),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: scheme.primary, width: 1.5))),
          menuStyle: MenuStyle(
              elevation: const WidgetStatePropertyAll(9),
              backgroundColor: WidgetStatePropertyAll(surfaceColor),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(17),
                  side: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: .6)))))),
      menuTheme: MenuThemeData(
          style: MenuStyle(
              elevation: const WidgetStatePropertyAll(10),
              backgroundColor: WidgetStatePropertyAll(surfaceColor),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15))),
              padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(vertical: 6)))),
      // V4.31: popup selections and reusable menu panels share the same
      // selected-state highlight, minimum hit area, and text palette.
      menuButtonTheme: MenuButtonThemeData(
          style: ButtonStyle(
              foregroundColor: WidgetStatePropertyAll(foreground),
              minimumSize: const WidgetStatePropertyAll(Size(40, 44)),
              padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
              overlayColor:
                  WidgetStatePropertyAll(scheme.primary.withValues(alpha: .10)),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(radius * .70))))),
      popupMenuTheme: PopupMenuThemeData(
          color: surfaceColor,
          surfaceTintColor: Colors.transparent,
          elevation: 14,
          position: PopupMenuPosition.under,
          textStyle: typography.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w600, color: foreground),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(color: scheme.primary.withValues(alpha: .28)))),
      // V4.30: shared visual behavior for collapsed sections and toolbars;
      // the colors follow the selected design preset without per-screen styles.
      expansionTileTheme: ExpansionTileThemeData(
          iconColor: scheme.primary,
          collapsedIconColor: scheme.onSurfaceVariant,
          textColor: foreground,
          collapsedTextColor: foreground,
          backgroundColor: surfaceColor,
          collapsedBackgroundColor: surfaceColor,
          childrenPadding: const EdgeInsetsDirectional.fromSTEB(12, 2, 12, 12),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius * .75),
              side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: .5))),
          collapsedShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius * .75),
              side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: .35)))),
      iconButtonTheme: IconButtonThemeData(
          style: ButtonStyle(
              iconColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.disabled)
                      ? scheme.onSurfaceVariant.withValues(alpha: .4)
                      : states.contains(WidgetState.selected)
                          ? scheme.secondary
                          : scheme.primary),
              overlayColor:
                  WidgetStatePropertyAll(scheme.primary.withValues(alpha: .10)),
              shape: WidgetStatePropertyAll(
                  components.buttonShape == ButtonShape.pill
                      ? const CircleBorder()
                      : components.buttonBorder(radius)))),
      listTileTheme: ListTileThemeData(
          // Title/subtitle hierarchy shared by every list row.
          // Sizes are explicit: the theme's base text styles carry no size
          // (Material adds it per script later), so a style without one would
          // fall back to 14.
          titleTextStyle: typography.titleSmall?.copyWith(
              fontSize: 16, fontWeight: FontWeight.w600, color: foreground),
          subtitleTextStyle: typography.bodySmall
              ?.copyWith(fontSize: 14, color: scheme.onSurfaceVariant),
          iconColor: scheme.primary,
          selectedColor: scheme.secondary,
          selectedTileColor: scheme.primary.withValues(alpha: .13),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
          minVerticalPadding: components.listVerticalPadding,
          contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 12)),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: dark ? scheme.secondary : scheme.primary,
              minimumSize: Size(48, components.controlHeight),
              shape: components.buttonBorder(radius))),
      elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
              backgroundColor: surfaceColor,
              foregroundColor: foreground,
              elevation: glass ? performanceProfile.panelElevationCap : 0,
              minimumSize: Size(48, components.controlHeight),
              padding: components.buttonPadding,
              shape: components.buttonBorder(radius).copyWith(
                  side: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: .5))))),
      segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
              visualDensity: VisualDensity.comfortable,
              shape: WidgetStatePropertyAll(components.buttonBorder(radius)),
              backgroundColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? scheme.primary.withValues(alpha: .22)
                      : surfaceColor),
              foregroundColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? onSelected
                      : foreground))),
      // V4.32: cards, contextual actions, section navigation and primary
      // creation buttons use one palette, radius scale and focus language.
      floatingActionButtonTheme: FloatingActionButtonThemeData(
          backgroundColor: scheme.primary,
          foregroundColor: contrastOn(scheme.primary),
          elevation: glass ? 5 : 1,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius * .85))),
      dividerTheme: DividerThemeData(
          color: scheme.outlineVariant.withValues(alpha: .7),
          thickness: .8,
          space: 24),
      bannerTheme: MaterialBannerThemeData(
          backgroundColor: scheme.surfaceContainerHigh,
          contentTextStyle: typography.bodyMedium?.copyWith(color: foreground)),
      // Common drawer/navigation surfaces across administration, students,
      // learning modules and any future sidebar implementation.
      drawerTheme: DrawerThemeData(
          backgroundColor: surfaceColor,
          scrimColor: scheme.scrim.withValues(alpha: .35),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadiusDirectional.only(
                  topEnd: Radius.circular(radius),
                  bottomEnd: Radius.circular(radius)))),
      navigationDrawerTheme: NavigationDrawerThemeData(
          backgroundColor: surfaceColor,
          indicatorColor: scheme.primary.withValues(alpha: .15),
          indicatorShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius * .75))),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: surfaceColor,
          indicatorColor: scheme.secondary.withValues(alpha: .27),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? scheme.secondary
                  : scheme.onSurfaceVariant,
              size: states.contains(WidgetState.selected) ? 27 : 24)),
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              fontSize: 11,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w900
                  : FontWeight.w600,
              color: states.contains(WidgetState.selected)
                  ? scheme.secondary
                  : foreground))),
      navigationRailTheme: NavigationRailThemeData(
          backgroundColor: surfaceColor,
          indicatorColor: scheme.secondary.withValues(alpha: .20),
          selectedIconTheme: IconThemeData(color: scheme.secondary, size: 25),
          unselectedIconTheme:
              IconThemeData(color: scheme.onSurfaceVariant, size: 22),
          selectedLabelTextStyle:
              TextStyle(color: scheme.secondary, fontWeight: FontWeight.w800),
          unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant)),
      tabBarTheme: TabBarThemeData(
          indicatorColor: scheme.secondary,
          dividerColor: scheme.outlineVariant.withValues(alpha: .25),
          labelColor: scheme.secondary,
          unselectedLabelColor: scheme.onSurfaceVariant),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              foregroundColor: scheme.onSurface,
              minimumSize: Size(48, components.controlHeight),
              padding: components.buttonPadding,
              side: BorderSide(color: scheme.secondary.withValues(alpha: .40)),
              shape: components.buttonBorder(radius))),
      bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: surfaceColor,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
      snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      textTheme: typography,
      iconTheme: IconThemeData(
          color: iconColor == null ? scheme.primary : Color(iconColor!)),
      appBarTheme: AppBarTheme(
          backgroundColor: header,
          foregroundColor: headerInk,
          centerTitle: false,
          scrolledUnderElevation: 0,
          elevation: 0,
          // One title weight and size for every top bar (V6.207 phase 6).
          titleTextStyle: typography.titleLarge?.copyWith(
              fontSize: 22, fontWeight: FontWeight.w700, color: headerInk)),
      dividerColor: borderColor == null ? null : Color(borderColor!),
      cardTheme: CardThemeData(
          elevation: components.cardStyle == CardStyle.soft && glass
              ? performanceProfile.panelElevationCap
              : 0,
          color: components.cardStyle == CardStyle.flat
              ? Color.lerp(surfaceColor, scheme.primary, dark ? .07 : .035)
              : surfaceColor,
          surfaceTintColor: Colors.transparent,
          shadowColor: scheme.primary.withValues(alpha: .18),
          margin: const EdgeInsets.symmetric(vertical: 6),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
              side: components.cardStyle == CardStyle.flat
                  ? BorderSide.none
                  : BorderSide(
                      width:
                          components.cardStyle == CardStyle.outlined ? 1.3 : 1,
                      color: borderColor == null
                          ? scheme.outlineVariant.withValues(
                              alpha: components.cardStyle == CardStyle.outlined
                                  ? 1
                                  : .6)
                          : Color(borderColor!)))),
      progressIndicatorTheme: ProgressIndicatorThemeData(
          color: progressColor == null ? scheme.primary : Color(progressColor!),
          linearTrackColor: scheme.primary.withValues(alpha: .14),
          linearMinHeight: 9,
          borderRadius: BorderRadius.circular(999)),
      // Shared presentation rules for admin grids, filtered lists, and the
      // reference-style editors. They are visual only; no field state changes.
      dataTableTheme: DataTableThemeData(
          headingRowColor: WidgetStatePropertyAll(
              Color.lerp(surfaceColor, scheme.primary, dark ? .14 : .07)!),
          dataRowColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? scheme.primary.withValues(alpha: .15)
                  : surfaceColor),
          headingTextStyle: typography.labelLarge
              ?.copyWith(color: heading, fontWeight: FontWeight.w800),
          dataTextStyle: typography.bodyMedium?.copyWith(color: foreground),
          headingRowHeight: 54,
          dataRowMinHeight: 52,
          dataRowMaxHeight: 76,
          dividerThickness: .55,
          columnSpacing: 24,
          horizontalMargin: 16),
      // Toolbar and button groups must not introduce a second visual identity.
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (context) =>
            const Icon(Icons.arrow_back_rounded),
        closeButtonIconBuilder: (context) => const Icon(Icons.close_rounded),
      ),
      switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? scheme.onPrimary
                  : scheme.outline),
          trackColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? scheme.primary
                  : scheme.surfaceContainerHighest),
          // An off switch keeps a visible outline (non-text contrast, 3:1).
          trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? Colors.transparent
                  : ensureContrast(scheme.outline, surfaceColor, min: 3))),
      checkboxTheme: CheckboxThemeData(
          fillColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? scheme.primary : null),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(5))),
      chipTheme: ChipThemeData(
          backgroundColor: scheme.primary.withValues(alpha: dark ? .11 : .055),
          selectedColor: scheme.primary.withValues(alpha: .25),
          checkmarkColor: onSelected,
          // The chip resolves only the label's color by state and takes the
          // rest of the style as it is, so the typeface and size come from
          // the text theme and only the color is a WidgetStateColor.
          labelStyle: typography.labelLarge?.copyWith(
              color: WidgetStateColor.resolveWith(
                  (states) => states.contains(WidgetState.disabled)
                      ? scheme.onSurface.withValues(alpha: .38)
                      : states.contains(WidgetState.selected)
                          ? onSelected
                          : scheme.onSurface)),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .7)),
          shape: components.buttonShape == ButtonShape.rounded
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))
              : components.buttonBorder(radius)),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor:
              Color.lerp(surfaceColor, scheme.primary, dark ? .09 : .035),
          contentPadding: EdgeInsets.symmetric(
              horizontal: 16, vertical: components.fieldVerticalPadding),
          prefixIconColor: scheme.primary,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(radius),
              borderSide: BorderSide(color: scheme.outline)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(radius),
              borderSide: BorderSide(
                  color: borderColor == null
                      ? scheme.outlineVariant
                      : Color(borderColor!))),
          errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(radius),
              borderSide: BorderSide(color: scheme.error)),
          focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(radius),
              borderSide: BorderSide(color: scheme.error, width: 2)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(radius),
              borderSide: BorderSide(color: scheme.primary, width: 2))),
      dialogTheme: DialogThemeData(
          backgroundColor: surfaceColor,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: typography.titleLarge?.copyWith(
              fontSize: 22, fontWeight: FontWeight.w700, color: heading),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius + 6))),
      datePickerTheme: DatePickerThemeData(
          backgroundColor: surfaceColor,
          headerBackgroundColor: scheme.primary,
          headerForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius + 8))),
      timePickerTheme: TimePickerThemeData(
          backgroundColor: surfaceColor,
          hourMinuteColor: scheme.primary.withValues(alpha: .14),
          dayPeriodColor: scheme.primary.withValues(alpha: .14),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius + 8))),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: action,
              foregroundColor: contrastOn(action),
              minimumSize: Size(48, components.controlHeight),
              padding: components.buttonPadding,
              shape: components.buttonBorder(radius))),
      extensions: [
        InstitutionVisualTheme(institutionVisualMode, radius,
            options: institutionOptions),
        HorizonThemeExtension(
            // Palette-specific premium gradients rather than a hard-coded purple
            // header (which previously overrode the emerald-and-gold reference).
            heroStart: Color.lerp(bg, Color(seed), dark ? .17 : .48)!,
            heroEnd: Color.lerp(bg, Color(seed), dark ? .38 : .65)!,
            accent: scheme.secondary,
            cardBorder: scheme.outlineVariant,
            badgeStyle: components.badgeStyle)
      ],
    );
  }
}

class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen(
      {super.key, required this.appearance, this.initialTab = 0});
  final Appearance appearance;

  /// 0 library, 1 colours, 2 navigation and preview, 3 components.
  final int initialTab;
  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  late int _studioTab = widget.initialTab.clamp(0, 3); // see initialTab

  final hex = TextEditingController();
  final accentHex = TextEditingController();
  final bgHex = TextEditingController();
  final surfaceHex = TextEditingController();
  final textHex = TextEditingController();
  final headingHex = TextEditingController();
  final buttonHex = TextEditingController();
  final borderHex = TextEditingController();
  final iconHex = TextEditingController();
  final progressHex = TextEditingController();
  final navigationHex = TextEditingController();
  final navigationTextHex = TextEditingController();
  final headerHex = TextEditingController();
  final headerTextHex = TextEditingController();
  @override
  void initState() {
    super.initState();
    hex.text = _hex(widget.appearance.seed);
    accentHex.text =
        widget.appearance.accent == null ? '' : _hex(widget.appearance.accent!);
    bgHex.text = widget.appearance.background == null
        ? ''
        : _hex(widget.appearance.background!);
    surfaceHex.text = widget.appearance.surface == null
        ? ''
        : _hex(widget.appearance.surface!);
    textHex.text = widget.appearance.textColor == null
        ? ''
        : _hex(widget.appearance.textColor!);
    headingHex.text = widget.appearance.headingColor == null
        ? ''
        : _hex(widget.appearance.headingColor!);
    buttonHex.text = widget.appearance.buttonColor == null
        ? ''
        : _hex(widget.appearance.buttonColor!);
    borderHex.text = widget.appearance.borderColor == null
        ? ''
        : _hex(widget.appearance.borderColor!);
    iconHex.text = widget.appearance.iconColor == null
        ? ''
        : _hex(widget.appearance.iconColor!);
    progressHex.text = widget.appearance.progressColor == null
        ? ''
        : _hex(widget.appearance.progressColor!);
    navigationHex.text = widget.appearance.navigationColor == null
        ? ''
        : _hex(widget.appearance.navigationColor!);
    navigationTextHex.text = widget.appearance.navigationTextColor == null
        ? ''
        : _hex(widget.appearance.navigationTextColor!);
    headerHex.text = widget.appearance.headerColor == null
        ? ''
        : _hex(widget.appearance.headerColor!);
    headerTextHex.text = widget.appearance.headerTextColor == null
        ? ''
        : _hex(widget.appearance.headerTextColor!);
  }

  String _hex(int value) =>
      value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase();
  int? _parse(String value) => HorizonColorPicker.parseHex(value)?.toARGB32();
  List<Color> get _presetColors =>
      [for (final v in Appearance.palettes.values) Color(v)];

  /// A color drag may emit hundreds of updates. Persist a maximum of one
  /// change per 100 ms, then flush the final chosen color when the sheet closes.
  /// This avoids rebuilding the entire MaterialApp for each pointer pixel.
  Future<void> _openColorPicker(
      {required String title,
      required Color initial,
      required ValueChanged<int> onApply,
      required TextEditingController controller}) async {
    Timer? throttle;
    int? pending;
    void flush() {
      final value = pending;
      pending = null;
      if (value != null) onApply(value);
    }

    try {
      await horizonPickColor(
          context: context,
          title: title,
          initial: initial,
          presets: _presetColors,
          onChanged: (color) {
            controller.text = HorizonColorPicker.hexOf(color);
            pending = color.toARGB32();
            throttle ??= Timer(const Duration(milliseconds: 100), () {
              throttle = null;
              flush();
            });
          });
    } finally {
      throttle?.cancel();
      flush();
    }
  }

  void _applyField(
      TextEditingController controller, ValueChanged<int> onApply) {
    final value = _parse(controller.text);
    if (value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أدخل لون HEX من 6 خانات')));
      return;
    }
    onApply(value);
  }

  void _syncFields() {
    final a = widget.appearance;
    hex.text = _hex(a.seed);
    accentHex.text = a.accent == null ? '' : _hex(a.accent!);
    bgHex.text = a.background == null ? '' : _hex(a.background!);
    surfaceHex.text = a.surface == null ? '' : _hex(a.surface!);
    textHex.text = a.textColor == null ? '' : _hex(a.textColor!);
    headingHex.text = a.headingColor == null ? '' : _hex(a.headingColor!);
    buttonHex.text = a.buttonColor == null ? '' : _hex(a.buttonColor!);
    borderHex.text = a.borderColor == null ? '' : _hex(a.borderColor!);
    iconHex.text = a.iconColor == null ? '' : _hex(a.iconColor!);
    progressHex.text = a.progressColor == null ? '' : _hex(a.progressColor!);
    navigationHex.text =
        a.navigationColor == null ? '' : _hex(a.navigationColor!);
    navigationTextHex.text =
        a.navigationTextColor == null ? '' : _hex(a.navigationTextColor!);
    headerHex.text = a.headerColor == null ? '' : _hex(a.headerColor!);
    headerTextHex.text =
        a.headerTextColor == null ? '' : _hex(a.headerTextColor!);
  }

  Future<void> _saveNamedTheme() async {
    final ctrl = TextEditingController();
    try {
      final name = await horizonShowDialog<String?>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('حفظ تصميم الألوان والخطوط'),
                  content: TextField(
                      controller: ctrl,
                      maxLength: 40,
                      decoration:
                          const InputDecoration(labelText: 'اسم التصميم')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                        child: const Text('حفظ'))
                  ]));
      if (!mounted || name == null || name.isEmpty) return;
      if (widget.appearance.savedThemes.containsKey(name)) {
        final replace = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('استبدال التصميم المحفوظ؟'),
                    content: Text(name),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('استبدال'))
                    ]));
        if (replace != true || !mounted) return;
      }
      await widget.appearance.saveNamedTheme(name);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر حفظ التصميم: ${describeError(e)}')));
      }
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _deleteNamedTheme(String name) async {
    final confirm = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('حذف التصميم المحفوظ؟'),
                content: Text(name),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف'))
                ]));
    if (confirm != true || !mounted) return;
    await widget.appearance.deleteNamedTheme(name);
  }

  Widget _colorField(String label, TextEditingController controller,
          ValueChanged<int> onApply) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(
                child: TextField(
                    controller: controller,
                    maxLength: 7,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                        labelText: label, prefixText: '#', counterText: ''),
                    onSubmitted: (_) => _applyField(controller, onApply))),
            const SizedBox(width: 6),
            IconButton.filledTonal(
                tooltip: 'اختيار لون: $label',
                icon: const Icon(Icons.colorize),
                onPressed: () {
                  final current = _parse(controller.text) ??
                      Theme.of(context).colorScheme.primary.toARGB32();
                  _openColorPicker(
                      title: label,
                      initial: Color(current),
                      onApply: onApply,
                      controller: controller);
                }),
            const SizedBox(width: 6),
            FilledButton(
                onPressed: () => _applyField(controller, onApply),
                child: const Text('تطبيق'))
          ]));
  Widget _resetRole(
          String title, TextEditingController controller, String role) =>
      Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Expanded(child: Text(title)),
            IconButton(
                tooltip: 'إعادة لون $title إلى الافتراضي',
                onPressed: () async {
                  controller.clear();
                  await widget.appearance.setRole(role, null);
                },
                icon: const Icon(Icons.restart_alt_rounded)),
          ]));
  @override
  void dispose() {
    for (final field in [
      hex,
      accentHex,
      bgHex,
      surfaceHex,
      textHex,
      headingHex,
      buttonHex,
      borderHex,
      iconHex,
      progressHex,
      navigationHex,
      navigationTextHex,
      headerHex,
      headerTextHex
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  void applyHex() {
    final value = hex.text.trim().replaceAll('#', '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أدخل 6 خانات HEX صحيحة، مثال: 7952E8')));
      return;
    }
    widget.appearance.update(color: int.parse('FF$value', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.appearance;
    return Scaffold(
        appBar: AcademyAppBar(title: const Text('استوديو المظهر والألوان')),
        body: AnimatedBuilder(
            animation: a,
            builder: (context, _) => HorizonListView
                    .children(padding: const EdgeInsets.all(20), children: [
                  Text('صمّم أكاديميتك',
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text(
                      'تغييرات فورية محفوظة على هذا الجهاز. يمكن استعادة المظهر الافتراضي في أي وقت.'),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                      onPressed: () async {
                        try {
                          await a.applyDesign('الآفاق الثلجي الشامل');
                          await a.updateInstitutionVisualMode('application');
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'تم تطبيق الهوية الثلجية وتوحيد المظهر المؤسسي')));
                          }
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'تعذر إكمال تطبيق الهوية؛ تحقق من المظهر الحالي')));
                          }
                        }
                      },
                      icon: const Icon(Icons.ac_unit_rounded),
                      label: const Text('اعتماد الثلجي على التطبيق والأقسام')),
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    ChoiceChip(
                        label: const Text('مكتبة التصميمات'),
                        avatar: const Icon(Icons.style_outlined, size: 18),
                        selected: _studioTab == 0,
                        onSelected: (_) => setState(() => _studioTab = 0)),
                    ChoiceChip(
                        label: const Text('الألوان والتخصيص'),
                        avatar: const Icon(Icons.palette_outlined, size: 18),
                        selected: _studioTab == 1,
                        onSelected: (_) => setState(() => _studioTab = 1)),
                    ChoiceChip(
                        label: const Text('المعاينة والتنقل'),
                        avatar:
                            const Icon(Icons.view_sidebar_outlined, size: 18),
                        selected: _studioTab == 2,
                        onSelected: (_) => setState(() => _studioTab = 2)),
                    ChoiceChip(
                        label: const Text('المكونات والأزرار'),
                        avatar: const Icon(Icons.widgets_outlined, size: 18),
                        selected: _studioTab == 3,
                        onSelected: (_) => setState(() => _studioTab = 3)),
                  ]),
                  if (_studioTab == 3) ComponentStudio(appearance: a),
                  const SizedBox(height: 18),
                  if (_studioTab == 2) ...[
                    // Full widget gallery, not a background screenshot: changes in the
                    // selected palette are reflected here immediately, including charts.
                    const HorizonHero(
                        title: 'المعاينة الحية للتصميم',
                        subtitle:
                            'جرّب مظهر العناوين والبطاقات والرسوم والقوائم كما سيظهر في الأكاديمية.',
                        icon: Icons.palette_outlined),
                    const SizedBox(height: 10),
                    const HorizonNotice(
                        icon: Icons.info_outline,
                        title: 'معاينة توضيحية فقط',
                        body:
                            'الأرقام أدناه لتجربة الألوان والمسافات ولا تمثل نتائج الطالب أو بيانات الأكاديمية الفعلية.'),
                    const SizedBox(height: 10),
                    const PremiumStatGrid(items: [
                      PremiumStat(
                          label: 'بطاقة إحصائية',
                          count: 12,
                          icon: Icons.fact_check_outlined),
                      PremiumStat(
                          label: 'بطاقة إنجاز',
                          count: 8,
                          icon: Icons.emoji_events_outlined),
                      PremiumStat(
                          label: 'بطاقة تنبيهات',
                          count: 3,
                          icon: Icons.notifications_active_outlined),
                      PremiumStat(
                          label: 'بطاقة مكتبة',
                          count: 24,
                          icon: Icons.menu_book_outlined),
                    ]),
                    const SizedBox(height: 10),
                    const ReferenceActionTiles(actions: [
                      ReferenceQuickAction(
                          label: 'معاينة زر رئيسي',
                          icon: Icons.play_arrow_rounded,
                          onTap: null,
                          selected: true),
                      ReferenceQuickAction(
                          label: 'معاينة زر ثانوي',
                          icon: Icons.settings_outlined,
                          onTap: null),
                      ReferenceQuickAction(
                          label: 'معاينة المكتبة',
                          icon: Icons.local_library_outlined,
                          onTap: null),
                    ]),
                    const SizedBox(height: 10),
                    const ReferenceAnalyticsGrid(children: [
                      ReferenceDonutChart(
                          title: 'توزيع توضيحي',
                          subtitle: 'بيانات عرض فقط لا ترتبط بطالب',
                          metrics: [
                            ReferenceMetric('الجزء الأول', 7),
                            ReferenceMetric('الجزء الثاني', 3)
                          ]),
                      ReferenceBarsChart(
                          title: 'مخطط أعمدة توضيحي',
                          subtitle: 'أرقام لمعاينة شدة الألوان',
                          metrics: [
                            ReferenceMetric('قسم أول', 4),
                            ReferenceMetric('قسم ثانٍ', 8)
                          ]),
                      ReferenceTrendChart(
                          title: 'مخطط اتجاه توضيحي',
                          subtitle: 'قيم تجريبية لمعاينة الخط',
                          points: [
                            ReferenceTrendPoint('1', 2),
                            ReferenceTrendPoint('2', 5),
                            ReferenceTrendPoint('3', 4)
                          ]),
                    ]),
                    const SizedBox(height: 14),
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(children: [
                                    Icon(Icons.view_sidebar_rounded,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Text('تصميم القائمة الجانبية',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge))
                                  ]),
                                  const SizedBox(height: 5),
                                  const Text(
                                      'تبديل شكل القائمة من هنا؛ هذه الخيارات لم تعد تزاحم التنقل الرئيسي.'),
                                  const SizedBox(height: 12),
                                  Wrap(spacing: 9, runSpacing: 9, children: [
                                    for (final item in const [
                                      (
                                        'royal',
                                        'ملكي فاخر',
                                        Icons.auto_awesome_rounded
                                      ),
                                      (
                                        'classic',
                                        'كلاسيكي',
                                        Icons.view_list_rounded
                                      ),
                                      (
                                        'minimal',
                                        'هادئ',
                                        Icons.view_stream_rounded
                                      ),
                                    ])
                                      ChoiceChip(
                                          label: Text(item.$2),
                                          avatar: Icon(item.$3, size: 18),
                                          selected:
                                              a.navigationStyle == item.$1,
                                          onSelected: (_) =>
                                              a.updateNavigationStyle(item.$1)),
                                  ]),
                                ]))),
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('الهوية المؤسسية والتقارير والأكاديمية',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge),
                                  const Text(
                                      'اختر الثلجي الموحد أو ألوان التطبيق أو الهوية السابقة. يمتد الثلجي إلى بطاقات وخلفيات شاشات أكاديمية مختارة.'),
                                  Wrap(spacing: 8, runSpacing: 8, children: [
                                    for (final item in const [
                                      ('legacy', 'الهوية السابقة'),
                                      ('snow', 'ثلجي موحد'),
                                      ('application', 'اتباع مظهر التطبيق')
                                    ])
                                      ChoiceChip(
                                          label: Text(item.$2),
                                          selected: a.institutionVisualMode ==
                                              item.$1,
                                          onSelected: (_) async {
                                            try {
                                              await a
                                                  .updateInstitutionVisualMode(
                                                      item.$1);
                                            } catch (_) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(const SnackBar(
                                                        content: Text(
                                                            'تعذر حفظ المظهر المؤسسي')));
                                              }
                                            }
                                          })
                                  ]),
                                ]))),
                    if (a.institutionVisualMode == 'snow')
                      InstitutionVisualOptionsCard(
                          current: a.institutionOptions,
                          globalRadius: a.radius,
                          onSave: a.updateInstitutionOptions),
                    InstitutionVisualSyncCard(
                        readLocal: () => a.institutionProfile,
                        applyLocal: a.applyInstitutionCloudProfile,
                        globalRadius: a.radius),
                    const SizedBox(height: 16),
                  ],
                  if (_studioTab == 0) ...[
                    Text('مكتبة التصميمات الكاملة',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                        'اضغط على التصميم لتطبيقه فورًا على الثيم والقائمة والترويسة. التصميم المختار محفوظ بعد إعادة التشغيل.',
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      for (final design in Appearance.designs.entries)
                        _DesignCard(
                            name: design.key,
                            values: design.value,
                            selected: a.activeDesignName == design.key,
                            onTap: () async {
                              try {
                                await a.applyDesign(design.key);
                              } catch (error) {
                                if (mounted) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                          content: Text(
                                              'تعذر تطبيق التصميم: ${describeError(error)}')));
                                }
                                return;
                              }
                              if (!mounted) return;
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  content: Text(
                                      'تم تطبيق «${design.key}» على الواجهة والقائمة والترويسة')));
                              _syncFields();
                              hex.text = _hex(a.seed);
                              accentHex.text =
                                  a.accent == null ? '' : _hex(a.accent!);
                              bgHex.text = a.background == null
                                  ? ''
                                  : _hex(a.background!);
                              surfaceHex.text =
                                  a.surface == null ? '' : _hex(a.surface!);
                              textHex.clear();
                              headingHex.clear();
                              buttonHex.clear();
                              borderHex.clear();
                              iconHex.clear();
                              progressHex.clear();
                              navigationHex.clear();
                              navigationTextHex.clear();
                              headerHex.clear();
                              headerTextHex.clear();
                            }),
                    ]),
                    const SizedBox(height: 16),
                    Row(children: [
                      Expanded(
                          child: Text('تصميماتي المحفوظة',
                              style: Theme.of(context).textTheme.titleLarge)),
                      FilledButton.tonalIcon(
                          onPressed: _saveNamedTheme,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('حفظ تصميم'))
                    ]),
                    if (a.savedThemes.isEmpty)
                      const Text('لم تحفظ مجموعة ألوان وخطوط باسمك بعد.'),
                    for (final name in a.savedThemes.keys)
                      Card(
                          child: ListTile(
                              title: Text(name),
                              leading: const Icon(Icons.palette_outlined),
                              trailing: PopupMenuButton<String>(
                                  tooltip: 'إدارة التصميم',
                                  position: PopupMenuPosition.under,
                                  constraints: BoxConstraints(
                                      minWidth: 240,
                                      maxWidth: AcademyPremiumMenu.width,
                                      maxHeight:
                                          MediaQuery.sizeOf(context).height *
                                              .7),
                                  onSelected: (choice) async {
                                    if (choice == 'apply') {
                                      await a.applyNamedTheme(name);
                                      if (mounted) _syncFields();
                                    }
                                    if (choice == 'delete') {
                                      await _deleteNamedTheme(name);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                        AcademyPremiumMenu.action<String>(
                                            'apply',
                                            'تطبيق التصميم',
                                            Icons.check_circle_outline_rounded,
                                            description:
                                                'اعتماد الألوان والخلفيات المحفوظة'),
                                        const PopupMenuDivider(),
                                        AcademyPremiumMenu.action<String>(
                                            'delete',
                                            'حذف التصميم',
                                            Icons.delete_outline_rounded,
                                            accent: Theme.of(context)
                                                .colorScheme
                                                .error,
                                            description:
                                                'حذف النسخة المحفوظة بعد التأكيد'),
                                      ]))),
                    const SizedBox(height: 16),
                    Text('لوحات الألوان الجاهزة',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: Appearance.palettes.entries
                            .map((e) => ChoiceChip(
                                  label: Text(e.key),
                                  selected: a.seed == e.value,
                                  avatar: CircleAvatar(
                                      backgroundColor: Color(e.value),
                                      radius: 10),
                                  onSelected: (_) {
                                    a.update(color: e.value);
                                    hex.text = e.value
                                        .toRadixString(16)
                                        .substring(2)
                                        .toUpperCase();
                                  },
                                ))
                            .toList()),
                    const SizedBox(height: 20),
                  ],
                  if (_studioTab == 1) ...[
                    Text('لون مخصص (HEX)',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: TextField(
                              controller: hex,
                              maxLength: 7,
                              textDirection: TextDirection.ltr,
                              decoration: const InputDecoration(
                                  labelText: 'مثال: 7952E8', prefixText: '#'),
                              onSubmitted: (_) => applyHex())),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                          tooltip: 'اختيار اللون الأساسي',
                          icon: const Icon(Icons.colorize),
                          onPressed: () => _openColorPicker(
                              title: 'اللون الأساسي',
                              initial: Color(a.seed),
                              controller: hex,
                              onApply: (value) => a.update(color: value))),
                      const SizedBox(width: 6),
                      FilledButton(
                          onPressed: applyHex, child: const Text('تطبيق'))
                    ]),
                    const SizedBox(height: 14),
                    Builder(builder: (context) {
                      final bg = a.background == null
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF0B1020)
                              : const Color(0xFFF4F7FC))
                          : Color(a.background!);
                      final surface = a.surface == null
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF19233B)
                              : Colors.white)
                          : Color(a.surface!);
                      final ink = a.textColor == null
                          ? Appearance.contrastOn(bg)
                          : Color(a.textColor!);
                      final ratio = Appearance.contrastRatio(surface, ink);
                      return ratio >= 4.5
                          ? const SizedBox.shrink()
                          : Card(
                              child: ListTile(
                              leading: const Icon(Icons.contrast_outlined,
                                  color: Colors.orange),
                              title: Text(
                                  'تحذير: تباين النصوص مع البطاقات منخفض (${ratio.toStringAsFixed(1)}:1)'),
                              subtitle: const Text(
                                  'عدّل ألوان النص أو البطاقات حتى تصبح القراءة مريحة.'),
                            ));
                    }),
                    Text('تحكم متقدم بالألوان',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    _colorField('لون التمييز', accentHex,
                        (v) => a.update(accentColor: v)),
                    _colorField('خلفية الصفحات', bgHex,
                        (v) => a.update(backgroundColor: v)),
                    _colorField('خلفية البطاقات', surfaceHex,
                        (v) => a.update(surfaceColor: v)),
                    const SizedBox(height: 12),
                    Text('هوية القائمة والترويسة',
                        style: Theme.of(context).textTheme.titleLarge),
                    _colorField('خلفية القائمة الجانبية', navigationHex,
                        (v) => a.setRole('navigation', v)),
                    _colorField('نصوص القائمة الجانبية', navigationTextHex,
                        (v) => a.setRole('navigationText', v)),
                    _colorField('خلفية الشريط العلوي', headerHex,
                        (v) => a.setRole('header', v)),
                    _colorField('نصوص الشريط العلوي', headerTextHex,
                        (v) => a.setRole('headerText', v)),
                    Wrap(spacing: 12, children: [
                      _resetRole('القائمة', navigationHex, 'navigation'),
                      _resetRole(
                          'نص القائمة', navigationTextHex, 'navigationText'),
                      _resetRole('الترويسة', headerHex, 'header'),
                      _resetRole('نص الترويسة', headerTextHex, 'headerText'),
                    ]),
                    const SizedBox(height: 9),
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(children: [
                              Container(
                                  width: 90,
                                  height: 95,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                      color: a.navigationColor == null
                                          ? Theme.of(context)
                                              .colorScheme
                                              .surface
                                          : Color(a.navigationColor!),
                                      borderRadius: BorderRadius.circular(12)),
                                  child: Column(children: [
                                    Icon(Icons.home_outlined,
                                        color: a.navigationTextColor == null
                                            ? Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                            : Color(a.navigationTextColor!)),
                                    const SizedBox(height: 9),
                                    Text('القائمة',
                                        style: TextStyle(
                                            color: a.navigationTextColor == null
                                                ? Theme.of(context)
                                                    .colorScheme
                                                    .onSurface
                                                : Color(
                                                    a.navigationTextColor!))),
                                  ])),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Column(children: [
                                Container(
                                    height: 40,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                        color: a.headerColor == null
                                            ? Theme.of(context)
                                                .scaffoldBackgroundColor
                                            : Color(a.headerColor!),
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                    child: Text('ترويسة الأكاديمية',
                                        style: TextStyle(
                                            color: a.headerTextColor == null
                                                ? Theme.of(context)
                                                    .colorScheme
                                                    .onSurface
                                                : Color(a.headerTextColor!)))),
                                const SizedBox(height: 7),
                                Container(
                                    height: 44,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                        color: a.surface == null
                                            ? Theme.of(context).cardColor
                                            : Color(a.surface!),
                                        borderRadius:
                                            BorderRadius.circular(a.radius)),
                                    child: const Text(
                                        'بطاقة تعليمية · معاينة مباشرة')),
                              ])),
                            ]))),
                    _colorField(
                        'لون النصوص', textHex, (v) => a.setRole('text', v)),
                    _colorField('لون العناوين', headingHex,
                        (v) => a.setRole('heading', v)),
                    _colorField('لون الأزرار', buttonHex,
                        (v) => a.setRole('button', v)),
                    _colorField(
                        'لون الحدود', borderHex, (v) => a.setRole('border', v)),
                    _colorField(
                        'لون الأيقونات', iconHex, (v) => a.setRole('icon', v)),
                    _colorField('لون مؤشرات التقدم', progressHex,
                        (v) => a.setRole('progress', v)),
                    HorizonFlow(spacing: 8, runSpacing: 8, children: [
                      for (final role in const [
                        ('text', 'النصوص'),
                        ('heading', 'العناوين'),
                        ('button', 'الأزرار'),
                        ('border', 'الحدود'),
                        ('icon', 'الأيقونات'),
                        ('progress', 'التقدم'),
                        ('accent', 'التمييز'),
                        ('background', 'الخلفية'),
                        ('surface', 'البطاقات')
                      ])
                        OutlinedButton(
                            onPressed: () async {
                              await a.setRole(role.$1, null);
                              if (!mounted) return;
                              switch (role.$1) {
                                case 'text':
                                  textHex.clear();
                                  break;
                                case 'heading':
                                  headingHex.clear();
                                  break;
                                case 'button':
                                  buttonHex.clear();
                                  break;
                                case 'border':
                                  borderHex.clear();
                                  break;
                                case 'icon':
                                  iconHex.clear();
                                  break;
                                case 'progress':
                                  progressHex.clear();
                                  break;
                                case 'accent':
                                  accentHex.clear();
                                  break;
                                case 'background':
                                  bgHex.clear();
                                  break;
                                case 'surface':
                                  surfaceHex.clear();
                                  break;
                              }
                            },
                            child: Text('إعادة ${role.$2}')),
                    ]),
                    const SizedBox(height: 8),
                  ],
                  if (_studioTab == 2) ...[
                    Text('تفاصيل العرض والأداء',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(
                        'اختر مستوى المؤثرات حسب سرعة هاتفك. لا يتغير تصميم الهوية أو بياناتك.',
                        style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 10),
                    for (final profile in PerformanceProfile.values)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            title: Text(profile.label,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            subtitle: Text(profile.description),
                            leading: Icon(
                                profile == a.performanceProfile
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                color: Theme.of(context).colorScheme.primary),
                            selected: profile == a.performanceProfile,
                            onTap: () => a.update(renderingProfile: profile),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            tileColor: profile == a.performanceProfile
                                ? Theme.of(context)
                                    .colorScheme
                                    .primaryContainer
                                    .withValues(alpha: .25)
                                : Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerLow,
                          )),
                    OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    const PerformanceDiagnosticsScreen())),
                        icon: const Icon(Icons.speed_rounded),
                        label: const Text(
                            'فحص أداء التمرير والتنقل على هذا الجهاز')),
                    const Divider(height: 28),
                    Text('وضع العرض',
                        style: Theme.of(context).textTheme.titleLarge),
                    SegmentedButton<ThemeMode>(segments: const [
                      ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('نهاري'),
                          icon: Icon(Icons.light_mode_outlined)),
                      ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('ليلي'),
                          icon: Icon(Icons.dark_mode_outlined)),
                      ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('تلقائي'),
                          icon: Icon(Icons.settings_suggest_outlined)),
                    ], selected: {
                      a.mode
                    }, onSelectionChanged: (v) => a.update(themeMode: v.first)),
                    const SizedBox(height: 12),
                    SwitchListTile(
                        title: const Text('حركات انتقال ناعمة'),
                        subtitle:
                            const Text('أوقفها لتحسين الأداء أو تقليل الحركة'),
                        value: a.motion,
                        onChanged: (v) => a.update(animations: v)),
                    if (a.motion) ...[
                      Text('شكل الانتقال',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      SegmentedButton<MotionStyle>(segments: const [
                        ButtonSegment(
                            value: MotionStyle.fade,
                            label: Text('تلاشٍ'),
                            icon: Icon(Icons.blur_on)),
                        ButtonSegment(
                            value: MotionStyle.slide,
                            label: Text('انزلاق'),
                            icon: Icon(Icons.swap_vert)),
                        ButtonSegment(
                            value: MotionStyle.scale,
                            label: Text('تكبير'),
                            icon: Icon(Icons.zoom_out_map)),
                      ], selected: {
                        a.motionStyle
                      }, onSelectionChanged: (v) => a.update(style: v.first)),
                      SwitchListTile(
                          title: const Text('حركة قوية'),
                          subtitle: const Text('مدة أطول وانتقال أبعد'),
                          value: a.motionRich,
                          onChanged: (v) => a.update(richMotion: v)),
                      SwitchListTile(
                          title: const Text('ظهور القوائم واحدة تلو الأخرى'),
                          value: a.motionStagger,
                          onChanged: (v) => a.update(staggerLists: v)),
                    ],
                    SwitchListTile(
                        title: const Text('بطاقات بعمق بصري'),
                        subtitle: const Text('ظلال خفيفة مع الحفاظ على الأداء'),
                        value: a.glass,
                        onChanged: (v) => a.update(translucent: v)),
                    Text('استدارة البطاقات: ${a.radius.round()}'),
                    Slider(
                        value: a.radius,
                        min: 8,
                        max: 30,
                        divisions: 22,
                        onChanged: (v) => a.update(corners: v)),
                    Text('حجم الخط: ${(a.fontScale * 100).round()}٪'),
                    Slider(
                        value: a.fontScale,
                        min: .85,
                        max: 1.3,
                        divisions: 9,
                        onChanged: (v) => a.update(textScale: v)),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                        onPressed: () async {
                          // Reload every field from the restored values, so no box keeps a stale color.
                          await a.reset();
                          _syncFields();
                        },
                        icon: const Icon(Icons.restart_alt),
                        label: const Text('استعادة المظهر الافتراضي')),
                    const SizedBox(height: 20),
                  ],
                ])));
  }
}

/// Preview card for a complete design: seed-to-accent gradient, the page
/// background, and a selected outline when the design is active.
class _DesignCard extends StatelessWidget {
  const _DesignCard(
      {required this.name,
      required this.values,
      required this.selected,
      required this.onTap});
  final String name;
  final Map<String, int> values;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final seed = Color(values['seed']!);
    final accent = Color(values['accent'] ?? values['seed']!);
    final page = Color(values['background'] ?? 0xFFF4F7FC);
    final card = Color(values['surface'] ?? 0xFFFFFFFF);
    return Semantics(
      button: true,
      selected: selected,
      label: 'تصميم $name',
      child: SizedBox(
          width: 216,
          child: Material(
            color: card,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color:
                            selected ? scheme.primary : scheme.outlineVariant,
                        width: selected ? 2 : 1)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A real widget preview (not a flattened screenshot): miniature
                      // navigation, metric cards and bars in this design's own colors.
                      Container(
                          height: 118,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                              color: page,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: accent.withValues(alpha: .45))),
                          child: Column(children: [
                            Container(
                                height: 23,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: [
                                  card,
                                  seed.withValues(alpha: .55)
                                ])),
                                child: Row(children: [
                                  CircleAvatar(
                                      radius: 5, backgroundColor: accent),
                                  const SizedBox(width: 5),
                                  Expanded(
                                      child: Container(
                                          height: 3,
                                          decoration: BoxDecoration(
                                              color:
                                                  accent.withValues(alpha: .75),
                                              borderRadius:
                                                  BorderRadius.circular(4)))),
                                  const SizedBox(width: 24),
                                  Icon(Icons.menu_book_rounded,
                                      size: 13, color: accent),
                                ])),
                            Expanded(
                                child: Padding(
                                    padding: const EdgeInsets.all(5),
                                    child: Row(children: [
                                      SizedBox(
                                          width: 17,
                                          child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceAround,
                                              children: [
                                                Icon(Icons.home_outlined,
                                                    color: seed, size: 11),
                                                Icon(Icons.insights_outlined,
                                                    color: accent, size: 11),
                                                Icon(Icons.settings_outlined,
                                                    color: seed, size: 11),
                                              ])),
                                      const SizedBox(width: 5),
                                      Expanded(
                                          child: Column(children: [
                                        Row(children: [
                                          for (var i = 0; i < 3; i++)
                                            Expanded(
                                                child: Container(
                                                    height: 19,
                                                    margin: const EdgeInsets.only(
                                                        left: 3),
                                                    decoration: BoxDecoration(
                                                        gradient:
                                                            LinearGradient(
                                                                colors: [
                                                              card,
                                                              seed.withValues(
                                                                  alpha: .28)
                                                            ]),
                                                        border: Border.all(
                                                            color: seed.withValues(
                                                                alpha: .28)),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                                4))))
                                        ]),
                                        const SizedBox(height: 7),
                                        Expanded(
                                            child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                children: [
                                              for (var i = 0; i < 7; i++)
                                                Expanded(
                                                    child: Container(
                                                        height:
                                                            10.0 + i % 4 * 7,
                                                        margin: const EdgeInsets
                                                            .symmetric(
                                                            horizontal: 2),
                                                        decoration: BoxDecoration(
                                                            color: i == 3
                                                                ? accent
                                                                : seed.withValues(
                                                                    alpha: .75),
                                                            borderRadius:
                                                                const BorderRadius
                                                                    .vertical(
                                                                    top: Radius
                                                                        .circular(3)))))
                                            ])),
                                      ])),
                                    ]))),
                          ])),
                      const SizedBox(height: 6),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                            child: Text(name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: card.computeLuminance() > .42
                                        ? const Color(0xFF111827)
                                        : Colors.white))),
                        if (selected)
                          Icon(Icons.check_circle, size: 16, color: accent),
                      ]),
                    ]),
              ),
            ),
          )),
    );
  }
}
