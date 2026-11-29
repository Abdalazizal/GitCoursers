import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_merge.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_profile.dart';
import 'package:smart_horizons_academy/app/widgets/institution_visual_merge_dialog.dart';

void main() {
  testWidgets('dialog selects remote palette only and returns a draft',
      (tester) async {
    const a = InstitutionVisualProfile(
        'snow',
        InstitutionVisualOptions(
            palette: 'ice', spacing: 'compact', radius: 20));
    const b = InstitutionVisualProfile(
        'snow',
        InstitutionVisualOptions(
            palette: 'jade', spacing: 'relaxed', radius: 25));
    InstitutionVisualProfile? result;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      result = await showDialog<InstitutionVisualProfile>(
                          context: context,
                          builder: (_) => const InstitutionVisualMergeDialog(
                              merge: InstitutionVisualMerge(a, b)));
                    },
                    child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final chip = find.widgetWithText(ChoiceChip, 'السحابة: ثلجي زمردي');
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعتماد المعاينة'));
    await tester.pumpAndSettle();
    expect(result?.options.palette, 'jade');
    expect(result?.options.spacing, 'compact');
    expect(result?.options.radius, 20);
  });
}
