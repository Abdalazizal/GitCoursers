import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/home/widgets/educational_tools_header.dart';

void main() {
  testWidgets('shared educational tools surfaces render in RTL',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: SingleChildScrollView(
              child: Column(children: [
        EducationalToolsHeader(
            title: 'الأهداف',
            description: 'متابعة الإنجاز',
            icon: Icons.flag_outlined),
        EducationalToolsSection(
            title: 'البحث والتصفية', child: Text('محتوى القسم')),
        EducationalToolsActions(
            children: [TextButton(onPressed: null, child: Text('تعديل'))]),
        EducationalToolsFeedback(message: 'معلومة', isError: false),
        EducationalToolsEmptyState(
            title: 'لا توجد بيانات', message: 'أضف سجلًا'),
      ]))),
    )));
    expect(find.text('الأهداف'), findsOneWidget);
    expect(find.text('البحث والتصفية'), findsOneWidget);
    expect(find.text('لا توجد بيانات'), findsOneWidget);
  });
}
