import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/section_view_preferences.dart';
import 'package:smart_horizons_academy/core/storage/backup_codec.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_charts.dart';

void main() {
  test('All main sections use separate saved visual profiles', () {
    var rows = <Map<String, dynamic>>[];
    for (var i = 1; i <= 32; i++) {
      final id = 'section_${i.toString().padLeft(2, '0')}';
      rows = SectionViewPreferences.upsert(
          rows,
          id,
          SectionViewOptions(
              layout: i.isEven ? 'list' : 'grid',
              density: 'compact',
              columns: 2,
              showDetails: i.isOdd));
    }
    expect(rows, hasLength(32));
    expect(SectionViewPreferences.validate(rows), isEmpty);
    expect(SectionViewPreferences.read(rows, 'section_01').showDetails, isTrue);
    expect(SectionViewPreferences.read(rows, 'section_02').layout, 'list');
    expect(SectionViewPreferences.read(rows, 'section_03').layout, 'grid');
    expect(SectionViewPreferences.read(rows, 'section_33').layout, 'inherit');
  });

  test(
      'Versioned preferences retain old catalog content and reset individually',
      () {
    final saved = SectionViewPreferences.upsert([], 'section_02',
        const SectionViewOptions(layout: 'list', density: 'ultra'));
    final changed = SectionViewPreferences.upsert(
        saved, 'section_07', const SectionViewOptions(columns: 4));
    final reset = SectionViewPreferences.without(changed, 'section_02');
    expect(reset, hasLength(1));
    expect(SectionViewPreferences.read(reset, 'section_02').density, 'inherit');
    expect(SectionViewPreferences.read(reset, 'section_07').columns, 4);
    expect(saved.single['layout'], 'list');
  });

  test('Malformed duplicate or unsafe layout records fail validation', () {
    final initial = SectionViewPreferences.upsert(
        [], 'section_01', const SectionViewOptions());
    expect(
        SectionViewPreferences.validate([...initial, ...initial]), isNotEmpty);
    expect(
        SectionViewPreferences.validate([
          {...initial.single, 'columns': 42}
        ]),
        isNotEmpty);
    expect(
        SectionViewPreferences.validate([
          {...initial.single, 'isAdmin': true}
        ]),
        isNotEmpty);
    expect(
        SectionViewPreferences.validate([
          {...initial.single, 'layout': 'unknown'}
        ]),
        isNotEmpty);
    expect(
        () => SectionViewPreferences.upsert(
            initial, 'unsupported-id', const SectionViewOptions()),
        throwsFormatException);
  });

  test('Portable backup roundtrip rejects corrupt section preferences', () {
    final rows = SectionViewPreferences.upsert([], 'section_01',
        const SectionViewOptions(showDetails: false, layout: 'list'));
    final encoded =
        WorkspaceBackupCodec.encode({SectionViewPreferences.key: rows});
    final restored =
        WorkspaceBackupCodec.decode(encoded, [SectionViewPreferences.key]);
    expect(
        SectionViewPreferences.read(
                restored[SectionViewPreferences.key]!, 'section_01')
            .showDetails,
        isFalse);
    final bad = WorkspaceBackupCodec.encode({
      SectionViewPreferences.key: [
        {...rows.first, 'density': 'dangerous'}
      ]
    });
    expect(() => WorkspaceBackupCodec.decode(bad, [SectionViewPreferences.key]),
        throwsFormatException);
  });

  testWidgets('Chart bar invokes exact index for a real detail filter',
      (tester) async {
    int? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HorizonBarChart(items: const [
      HorizonBarItem(label: 'متأخرة', value: 6),
      HorizonBarItem(label: 'خلال يومين', value: 2)
    ], onSelected: (index) => selected = index))));
    await tester.tap(find.text('خلال يومين'));
    expect(selected, 1);
    expect(find.text('6'), findsOneWidget);
  });

  testWidgets('Empty chart is honest about missing data', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: HorizonBarChart(
                items: [HorizonBarItem(label: 'بدون بيانات', value: 0)]))));
    expect(find.text('لا توجد بيانات بعد'), findsOneWidget);
  });
}
