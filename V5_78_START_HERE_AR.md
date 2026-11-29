# تعليمات اختبار الإصدار V5.78

افتح مجلد المشروع الذي يحتوي على `pubspec.yaml`، ثم شغّل:

```bash
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter build web --release
flutter build apk --debug
```

لاختبار وحدة backend دون صلاحيات Firebase إنتاجية:

```bash
cd backend
npm install --no-audit --no-fund
npm test
npm run check
```

للقواعد باستخدام Firebase Emulator وJava وتبعيات Firebase المحلية:

```bash
cd backend
npm run test:rules
```

لتسجيل بوابة التحقق في جذر المشروع:

```bash
python tools/verify_v578_release.py
```

ترجع بوابة الإصدار كود خروج غير صفري عندما تكون هناك اختبارات متوقفة أو فاشلة؛ هذا **مقصود** ولا يعني أن ملفات ZIP تالفة. لا تنشر Firebase أو تستورد بيانات رسمية قبل التفويض والاختبار على Emulator.
