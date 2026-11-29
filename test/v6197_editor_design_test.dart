import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/institution_visual_options.dart';
import 'package:smart_horizons_academy/app/institution_visual_theme.dart';
import 'package:smart_horizons_academy/features/knowledge/widgets/knowledge_editor_design.dart';

void main() {
  testWidgets('snow metrics use chosen radius and spacing', (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [
          InstitutionVisualTheme('snow', 14,
              options: InstitutionVisualOptions(spacing: 'relaxed', radius: 26))
        ]),
        home: Builder(builder: (context) {
          expect(KnowledgeEditorDesign.space(context, 10), 13);
          expect(KnowledgeEditorDesign.radius(context, 10).topLeft.x, 26);
          return const SizedBox();
        })));
  });
  testWidgets('legacy metrics remain unchanged', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      expect(KnowledgeEditorDesign.space(context, 10), 10);
      expect(KnowledgeEditorDesign.radius(context, 10).topLeft.x, 10);
      return const SizedBox();
    })));
  });
}
