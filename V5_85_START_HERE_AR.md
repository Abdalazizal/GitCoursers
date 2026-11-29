# تشغيل وفحص V5.85
1. فك ضغط الأرشيف في مجلد مستقل.
2. تأكد من تثبيت Flutter وAndroid SDK.
3. نفذ `flutter pub get` ثم `dart format lib/core/academy/academy_domain_operations.dart lib/features/academy/curriculum_studio_screen.dart test/v585_academy_domain_operations_test.dart`.
4. نفذ `flutter analyze` ثم `flutter test test/v585_academy_domain_operations_test.dart` ثم `flutter test`.
5. شغّل `flutter run` على جهازك، وافتح استوديو الأكاديمية والمناهج ثم محفظة المجالات.
6. اختبر عداد المخاطر وزر تصدير قائمة المراجعة، ولا تعتمد النشر حتى تفعيل التحقق الخادمي.
