# أكاديمية الآفاق الذكية الشاملة — SHCA

**Smart Horizons Comprehensive Academy** · تطبيق Flutter (Android وWeb) مع خادم Firebase Cloud Functions (Node.js).

> الإصدار الحالي: **6.206.0+412**. التقرير الهندسي لهذا الإصدار مع أدلة التحقق:
> [`docs/V6_206_ENGINEERING_REPORT_AR.md`](docs/V6_206_ENGINEERING_REPORT_AR.md)

## حالة التحقق (تشغيل فعلي، V6.206)

| الفحص | النتيجة |
|---|---|
| `flutter analyze` (مع قواعد `flutter_lints` القياسية) | **لا توجد مشكلات** |
| `dart format --set-exit-if-changed lib test integration_test` | **ناجح** |
| `flutter test` | **2624 ناجحًا، صفر فاشل** |
| اختبارات الخادم `node --test backend/test/*.test.cjs` | **2624 ناجحًا، صفر فاشل** |
| قواعد Firestore وStorage على المحاكي (`npm run test:rules`) | **45/45** (مع اختبار تزامن متقطع موثق) |
| `flutter build web --release` | **ناجح** |
| `flutter build apk --debug` / `--release` / `--split-per-abi` | **ناجح** |
| تفقّد الأنظمة الـ134 في المتصفح | **134/134 تُفتح، صفر أخطاء**؛ 89 بشاشة مخصصة و45 بالقالب العام ([التفاصيل](docs/V6_206_FUNCTIONAL_SWEEP_AR.md)) |

السجلات الكاملة في `delivery/v6206/`.

## التشغيل

المتطلبات: Flutter **3.47.x** (Dart 3.13)، وJDK 17 أو أحدث، وAndroid SDK 36، وNode.js 20 أو أحدث للخادم.

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome                         # الويب
flutter run -d <DEVICE_ID>                    # Android
flutter build apk --release --split-per-abi   # حزمة لكل معمارية (أصغر حجمًا)
flutter build web --release
```

الخادم:

```bash
cd backend
npm ci
npm run check && npm run postcheck
npm test
```

## ما يلزم من الجهة المشغّلة (خارج المصدر)

- **Firebase:** المصدر لا يحتوي ملفات إعداد المشروع، وهذا مقصود لأنه لا توجد أسرار في المستودع. بدونها يعرض التطبيق شاشة الدخول ويبيّن أن خدمة الحسابات غير متاحة، ولا يتجاوز المصادقة؛ والوضع المحلي متاح فقط باختيار صريح من المستخدم. لتفعيل السحابة: `flutterfire configure`، ثم `npm run deploy:security` و`npm run deploy:functions`.
- **توقيع الإصدار:** يُنشأ `android/key.properties` والمفتاح خارج المستودع (ملفات `*.jks` مستثناة في `.gitignore`).
- **اختبارات قواعد الأمان (Emulator):** `cd backend && npm run test:rules` تتطلب Firebase CLI.

## بنية المستودع

| المسار | المحتوى |
|---|---|
| `lib/app` | نظام التصميم، والمظهر، والمكونات المشتركة |
| `lib/core` | المنطق والنماذج والتخزين المحلي (Hive) والتكامل السحابي |
| `lib/features` | الشاشات حسب النظام: الأكاديمية، والإدارة، والتقييم، والمعرفة… |
| `test/` | اختبارات الوحدة والواجهات؛ `test/support` أدوات مشتركة |
| `integration_test/` | اختبارات تشغيل على جهاز أو محاكي |
| `backend/` | Cloud Functions واختباراتها وسكربتات التشغيل |
| `firestore.rules`، `storage.rules` | قواعد الأمان |
| `docs/` | المواصفات والتصميم؛ `docs/history` تقارير الإصدارات السابقة |
| `delivery/v6206/` | سجلات التحقق الفعلية لهذا الإصدار |

سجل التغييرات: [`CHANGELOG_AR.md`](CHANGELOG_AR.md).
