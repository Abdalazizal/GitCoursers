import 'package:flutter_test/flutter_test.dart';

/// The customization studio builds only the selected workspace (focus mode):
/// 'إدارة الأقسام' (sections), 'المظهر والتخطيط' (appearance and layout) or
/// 'معاينة اللوحة' (preview). Open the tab that holds the controls under test.
Future<void> openStudioTab(WidgetTester tester, String label) async {
  final tab = find.text(label);
  await tester.ensureVisible(tab.first);
  await tester.tap(tab.first);
  await tester.pumpAndSettle();
}
