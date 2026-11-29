# دليل اختبار المشروع — Smart Horizons Academy (V3.82.1)

## 1. المتطلبات
- Flutter SDK مستقر متوافق مع Dart `>=3.5.0 <4.0.0` (الموجود في `pubspec.yaml`).
- Android Studio أو Android SDK لبناء APK، ومتصفح Chrome للويب.
- لا يلزم ملف `google-services.json`: تهيئة Firebase محمية بمهلة وبعودة آمنة، فيظهر التطبيق بوضع "السحابة غير متاحة" دون توقف.

## 2. الفحص الآلي كاملاً (أسرع طريقة)
من جذر المشروع:

**Windows (PowerShell):**
```
powershell -ExecutionPolicy Bypass -File tools\verify_project_windows.ps1
```
**macOS / Linux:**
```
bash tools/verify_project_unix.sh
```
السكربت يكتب السجلات في `verification_logs/` ويتوقف عند أول خطأ. ينتج الـ APK في `build/app/outputs/flutter-apk/app-debug.apk`.

## 3. الفحص خطوة بخطوة (لتحديد أين يقف الخطأ)
```
flutter pub get
dart format --set-exit-if-changed lib/core/storage lib/core/home/home_plan_coordinator.dart test/home_plan_coordinator_test.dart
flutter analyze
flutter test test/home_plan_coordinator_test.dart
flutter test
flutter build apk --debug
flutter build web --release
```
- الخطوة الثانية (`dart format`) تفشل إذا احتاج الملف تنسيقاً؛ شغّل `dart format` بدون الخيار لإصلاحه.
- `flutter test test/home_plan_coordinator_test.dart` تختبر التعديل الجديد في V3.82.1 فقط.

## 4. تشغيل التطبيق للاختبار اليدوي
- الويب: `flutter run -d chrome`
- Android: `flutter run -d <device-id>` (بعد تفعيل وضع المطور)

## 5. ما يجب اختباره يدوياً
1. افتح الرئيسية، أنشئ مهمة، غيّر موعدها، ثم أكملها. تحقق من تحديث اللوحة فوراً دون إعادة تشغيل. **هذه نقطة الخطر الأولى.**
2. أغلق التطبيق وأعد فتحه؛ تأكد أن المهام والخطة باقيتان.
3. افتح خطة اليوم وأكمل مهمة مرتبطة بالتقويم؛ تحقق أن الموعد في التقويم صار مكتملاً.
4. عدّل المهمة من نافذتين (أو تبويبين في الويب) ثم احفظ في الثانية؛ يجب أن ترفض الشاشة المتقادمة الحفظ وتطلب إعادة التحميل.
5. أعد ترتيب الاختصارات وأخفِ بعضها واستعدها؛ تحقق من بقاء الترتيب بعد إعادة التشغيل.
6. جرّب الوضع العربي والإنجليزي، والشاشة الصغيرة (هاتف) والكبيرة (ويب).

## 6. ما يجب إرساله لي عند الفشل
- الملف `verification_logs/analyze.log` و`verification_logs/test.log` ورسالة الخطأ الكاملة.
- الخطوة التي فشلت وإصدار Flutter (`flutter --version`).
- لقطة شاشة أو وصف دقيق للخطوة اليدوية التي فشلت.

## 7. حدود معروفة (لا تُعد أخطاء)
- السحابة والمصادقة وخدمات الذكاء والبريد غير مهيأة؛ ستظهر كحالة غير متاحة.
- اختبار CAS الحقيقي على Hive غير موجود بعد؛ اختبارات المنسق تستخدم مخزناً وهمياً.
- لم يُختبر أي نظام من الـ270 بعد على جهاز. التقرير الحالي: 0/270 مقبولاً.
