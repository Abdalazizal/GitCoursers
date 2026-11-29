# تشغيل واختبار V5.79

من جذر المشروع:

```bash
flutter pub get
flutter analyze
flutter test test/v579_free_canvas_lock_priority_test.dart test/v579_component_contrast_audit_test.dart
flutter test
flutter run -d chrome
flutter run
```

اختبارات الخادم:

```bash
cd backend
npm ci
npm run check
npm test
```

اختبارات قواعد Firebase تحتاج Firebase Emulator وتبعياته وإعدادات المشروع التجريبي؛ لا تنشر القواعد قبل نجاحها. اختبار السحب يجب أن يشمل القفل والتداخل والرجوع والإعادة واختلاف حجم الشاشة.
