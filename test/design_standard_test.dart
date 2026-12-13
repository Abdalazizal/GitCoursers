// The design standard behind the shared theme and widgets:
//  * every built-in design keeps text readable (WCAG AA 4.5:1) in the light
//    and the dark theme, including the header, links and selected chips;
//  * dates are picked from a calendar, never typed;
//  * imports start from a file, with pasting as the fallback.
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:smart_horizons_academy/app/appearance.dart';
import 'package:smart_horizons_academy/app/design_tokens.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/app/widgets/academy_date_field.dart';
import 'package:smart_horizons_academy/app/widgets/academy_file_transfer.dart';
import 'package:smart_horizons_academy/core/storage/local_store.dart';
import 'package:smart_horizons_academy/features/academy/widgets/academy_program_visual_identity.dart';

import 'support/widget_hive.dart';
import 'v6207_screen_interaction_test.dart' show CancelledPicker;

class _OneFilePicker extends CancelledPicker {
  @override
  Future<FilePickerResult?> pickFiles(
          {String? dialogTitle,
          String? initialDirectory,
          FileType type = FileType.any,
          List<String>? allowedExtensions,
          Function(FilePickerStatus)? onFileLoading,
          bool allowCompression = true,
          int compressionQuality = 30,
          bool allowMultiple = false,
          bool withData = false,
          bool withReadStream = false,
          bool lockParentWindow = false,
          bool readSequential = false}) async =>
      FilePickerResult([
        PlatformFile(
            name: 'backup.json',
            size: 11,
            bytes: Uint8List.fromList('{"ok":true}'.codeUnits))
      ]);
}

void main() {
  WidgetHive.register();

  test('ensureContrast only moves colors that fail', () {
    const navy = Color(0xFF173A56);
    expect(Appearance.ensureContrast(navy, Colors.white), navy);
    final lifted = Appearance.ensureContrast(navy, const Color(0xFF0A0E1F));
    expect(Appearance.contrastRatio(lifted, const Color(0xFF0A0E1F)),
        greaterThanOrEqualTo(4.5));
    // Mid-tone backgrounds get the darker text when it reads better.
    expect(Appearance.contrastOn(const Color(0xFF6595A7)),
        const Color(0xFF111827));
  });

  test('banner ink and gradient stops reach 5:1 on every stop', () {
    // Mid tones where a fixed luminance cut chose white at about 3:1, the
    // light-mode hero (#6e93a5) and a pastel dark-mode banner (#b4c6ef).
    for (final mid in const [
      Color(0xFF6E93A5),
      Color(0xFFB4C6EF),
      Color(0xFF808080),
      Color(0xFF0B3D2E),
      Color(0xFFF4E3B1),
    ]) {
      final ink = DesignTokens.inkOn(mid);
      // The better of the two inks; on pure mid grey neither reaches 4.5
      // (4.49 and 3.95), which is why the stops are fitted under the ink.
      final other = ink == Colors.white ? DesignTokens.darkInk : Colors.white;
      expect(DesignTokens.contrast(ink, mid),
          greaterThanOrEqualTo(DesignTokens.contrast(other, mid)),
          reason: '$mid');
      final fitted = DesignTokens.fitUnder(ink, [mid]).single;
      expect(DesignTokens.contrast(ink, fitted), greaterThanOrEqualTo(5),
          reason: '$mid');
    }
    for (final ink in const [Colors.white, DesignTokens.darkInk]) {
      final stops = DesignTokens.fitUnder(ink, const [
        Color(0xFFB4C6EF),
        Color(0xFF6E93A5),
        Color(0xFF1B2A4A),
        Color(0xFFF7F7F7),
      ]);
      for (final stop in stops) {
        expect(DesignTokens.contrast(ink, stop), greaterThanOrEqualTo(5),
            reason: '$ink on $stop');
      }
    }
    // A stop that already reads well is left as it is.
    expect(DesignTokens.fitUnder(Colors.white, const [Color(0xFF06234E)]),
        const [Color(0xFF06234E)]);
  });

  testWidgets('every built-in design is readable in light and dark',
      (tester) async {
    final dir = WidgetHive.tempDir('design_standard_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('design'));
    }))!;
    final appearance = Appearance(store);
    final problems = <String>[];
    for (final name in Appearance.designs.keys) {
      await tester.runAsync(() => appearance.applyDesign(name));
      for (final brightness in Brightness.values) {
        final t = appearance.theme(brightness);
        final s = t.colorScheme;
        void pair(String what, Color? ink, Color? on) {
          if (ink == null || on == null) return;
          final r = Appearance.contrastRatio(ink, on);
          if (r < 4.5) {
            problems
                .add('$name/${brightness.name} $what ${r.toStringAsFixed(2)}');
          }
        }

        pair('header title', t.appBarTheme.foregroundColor,
            t.appBarTheme.backgroundColor);
        pair('body text', t.textTheme.bodyMedium?.color,
            t.scaffoldBackgroundColor);
        pair('text on cards', s.onSurface, s.surface);
        pair('secondary text', s.onSurfaceVariant, s.surface);
        pair('links (page)', s.secondary, t.scaffoldBackgroundColor);
        pair('links (card)', s.secondary, s.surface);
        pair('primary on card', s.primary, s.surface);
        pair('error on card', s.error, s.surface);
        final tint =
            Color.alphaBlend(s.primary.withValues(alpha: .25), s.surface);
        pair(
            'selected chip label',
            WidgetStateProperty.resolveAs<Color?>(
                t.chipTheme.labelStyle?.color, {WidgetState.selected}),
            tint);
        final filled = t.filledButtonTheme.style;
        pair('filled button', filled?.foregroundColor?.resolve({}),
            filled?.backgroundColor?.resolve({}));
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  testWidgets('program banners keep white text readable in every palette',
      (tester) async {
    final dir = WidgetHive.tempDir('design_banner_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('banner'));
    }))!;
    final problems = <String>[];
    for (final brightness in Brightness.values) {
      final base = Appearance(store).theme(brightness);
      for (final mode in InstitutionVisualTheme.modes) {
        for (final palette in InstitutionVisualOptions.palettes.keys) {
          final theme = base.copyWith(extensions: [
            ...base.extensions.values,
            InstitutionVisualTheme(mode, 18,
                options: InstitutionVisualOptions(palette: palette)),
          ]);
          final stops =
              AcademyProgramVisualIdentity.navigationFor(theme).colors;
          for (final c in stops) {
            final r = Appearance.contrastRatio(Colors.white, c);
            if (r < 4.5) {
              problems.add('${brightness.name}/$mode/$palette '
                  '${r.toStringAsFixed(2)}');
            }
          }
        }
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  testWidgets('chip labels keep the app typeface and change color by state',
      (tester) async {
    final dir = WidgetHive.tempDir('design_chip_');
    final store = (await tester.runAsync(() async {
      Hive.init(dir.path);
      return LocalStore.fromBox(await Hive.openBox<String>('chip'));
    }))!;
    for (final brightness in Brightness.values) {
      final theme = Appearance(store).theme(brightness);
      await tester.pumpWidget(MaterialApp(
          theme: theme,
          // No fade between the two themes: each pass reads its own colors.
          themeAnimationDuration: Duration.zero,
          home: Scaffold(
              body: Row(children: [
            FilterChip(
                label: const Text('مختار'), selected: true, onSelected: (_) {}),
            FilterChip(
                label: const Text('غير مختار'),
                selected: false,
                onSelected: (_) {}),
          ]))));
      TextStyle drawn(String label) => tester
          .widget<RichText>(find
              .descendant(
                  of: find.widgetWithText(FilterChip, label),
                  matching: find.byType(RichText))
              .first)
          .text
          .style!;
      final expected = theme.textTheme.labelLarge!;
      for (final label in ['مختار', 'غير مختار']) {
        final style = drawn(label);
        // A WidgetStateTextStyle in the chip theme lost all of these.
        expect(style.fontFamily, expected.fontFamily, reason: label);
        expect(style.fontSize, expected.fontSize, reason: label);
        expect(style.fontWeight, expected.fontWeight, reason: label);
      }
      final scheme = theme.colorScheme;
      final tint = Color.alphaBlend(
          scheme.primary.withValues(alpha: .25), scheme.surface);
      expect(Appearance.contrastRatio(drawn('مختار').color!, tint),
          greaterThanOrEqualTo(4.5));
      expect(drawn('غير مختار').color, scheme.onSurface);
    }
  });

  testWidgets('a date is picked from the calendar and stored as YYYY-MM-DD',
      (tester) async {
    final controller = TextEditingController();
    String? changed;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AcademyDateField(
                controller: controller,
                label: 'الموعد',
                firstDate: DateTime(2026),
                lastDate: DateTime(2026, 12, 31),
                onChanged: (v) => changed = v))));
    expect(AcademyDateField.cleanLabel('تاريخ البداية YYYY-MM-DD (اختياري)'),
        'تاريخ البداية (اختياري)');
    expect(AcademyDateField.isDateLabel('من YYYY-MM-DD'), isTrue);
    // Typing is not possible: the field is read-only and opens the picker.
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.readOnly, isTrue);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(controller.text, matches(RegExp(r'^2026-\d{2}-15$')));
    expect(changed, controller.text);
    expect(AcademyDateField.parse(controller.text), isNotNull);
    // Optional dates can be cleared.
    await tester.tap(find.byTooltip('مسح التاريخ'));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(changed, '');
    controller.dispose();
  });

  testWidgets('imports start from a file; pasting is the fallback',
      (tester) async {
    FilePicker.platform = _OneFilePicker();
    addTearDown(() => FilePicker.platform = CancelledPicker());
    String? result;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () async => result =
                    await AcademyFileTransfer.importDialog(context,
                        title: 'استيراد'),
                child: const Text('فتح')))));
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    expect(find.text('اختيار ملف'), findsOneWidget);
    // The paste box is folded away until asked for.
    expect(find.text('محتوى الملف'), findsNothing);
    await tester.tap(find.text('اختيار ملف'));
    await tester.pumpAndSettle();
    expect(result, '{"ok":true}');

    // Fallback: paste the file's text.
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('لصق النص بدلًا من ذلك'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '{"pasted":1}');
    await tester.tap(find.text('استخدام النص'));
    await tester.pumpAndSettle();
    expect(result, '{"pasted":1}');
  });
}
