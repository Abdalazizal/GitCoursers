# تشغيل وفحص V5.83

من جذر مشروع Flutter:

```powershell
flutter pub get
flutter analyze
flutter test test/v583_curriculum_review_packet_test.dart
flutter test
flutter run -d chrome
flutter run
```

الملف الجديد: `lib/core/academy/curriculum_review_packet.dart`.
هذه الدفعة تقدم أدلة مراجعة محلية فقط، ولا تنفذ اعتماد المناهج على Firebase.
