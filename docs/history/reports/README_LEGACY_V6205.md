## V6.43 Visual Daily Timetable + Native XLSX

See `README_V643_VISUAL_TIMETABLE_XLSX_AR.md` and `V6_43_VISUAL_TIMETABLE_XLSX_ENGINEERING_REPORT_AR.md`. Includes local drag/drop day grid, safe multi-day template copying and staff-only approved XLSX reports. Flutter builds, emulator tests, external calendar OAuth sync and FCM push are not verified/implemented.

## V6.38 Unit analytics and large prerequisite proofs

See `README_V638_UNITS_ANALYTICS_AR.md` and `V6_38_UNIT_ANALYTICS_ENGINEERING_REPORT_AR.md`.

**أحدث إصدار: V6.36.0+239** — راجع `README_V636_UNIT_AVAILABILITY_AR.md` و`V6_36_UNIT_AVAILABILITY_ENGINEERING_REPORT_AR.md` لسياسة النشر والإخفاء والجدولة داخل الوحدات.

**V6.35:** راجع `README_V635_UNIT_LESSON_TRANSFERS_AR.md` لنقل الدروس بين الوحدات عبر مراجعة مستقلة.

> **آخر إصدار: V6.34.0+237 — التحكم المؤسسي بوحدات الدورات.** راجع `README_V634_UNITS_CONTROL_AR.md` و`V6_34_UNITS_CONTROL_ENGINEERING_REPORT_AR.md`. بقية مقدمات هذا الملف تتضمن تاريخ تطوير قديم ولا تمثل آخر حالة.

> أحدث تطوير للدورات: V6.32 — تنبيهات مواعيد الواجبات التدريبية الاختيارية داخل التطبيق. راجع `README_V632_TRAINING_REMINDERS_AR.md` وقواعد Firebase.

# أكاديمية الآفاق الذكية — Smart Horizons Comprehensive Academy

**الإصدار الحالي V6.24.0+227 — مكتبة المرفقات المؤسسية المحمية للدروس.**
راجع [دليل رفع المرفقات ومراجعتها](README_V624_SECURE_ATTACHMENTS_AR.md)، و[التقرير الهندسي](V6_24_SECURE_ATTACHMENTS_ENGINEERING_REPORT_AR.md)، و[دليل الدروس](README_V623_LESSONS_AR.md)، و[سجل التغييرات](CHANGELOG_AR.md).

**V6.12 — التصحيح الموضوعي وتفصيل النتائج المعتمدة.** [تقرير الإصدار وأدلة التحقق](V6_12_ENGINEERING_REPORT_AR.md) · [الترتيب الرسمي للأنظمة الـ15 والوظائف الـ158](docs/SHCA_OFFICIAL_SYSTEM_ORDER_AR.md).

**V6.11 — إعداد الاختبارات وبنك أسئلة القسم.** يشرح [تقرير الإصدار وخريطة وظائف القسم](V6_11_EXAMINATION_ENGINEERING_REPORT_AR.md) مسار التأليف والجدولة والاعتماد، ونتائج التحقق وطريقة التجربة.

هذا هو مصدر مشروع Flutter الحالي بعد متابعة العمل على نسخة V3.82، مع الاحتفاظ بملفات التطبيق والاختبارات والأصول والإعدادات اللازمة للمشروع، وإزالة ملفات سجل الإصدارات السابقة من الحزمة النظيفة.

## التشغيل محلياً

يتطلب Flutter SDK المتوافق مع `pubspec.yaml` وDart SDK المرفق به.

```bash
flutter --version
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
```

لتشغيل Android:
```bash
flutter devices
flutter run -d <DEVICE_ID>
```

## بنية المشروع

- `lib/`: واجهات التطبيق والمنطق والخدمات والبيانات.
- `assets/`: الهوية والبيانات والموارد.
- `test/`: اختبارات الوحدة والواجهات.
- `android/` و`web/`: ملفات المنصات.
- `docs/`: المعمارية والتوصيف والمصفوفات الحالية.
- `tools/`: أدوات الفحص والتدقيق والتوليد.
- `firestore.rules`: قواعد Firestore الحالية، ويجب مراجعتها واختبارها في بيئة Firebase قبل أي استخدام إنتاجي.

## ملاحظات مهمة

- هذه حزمة مصدر Flutter وليست APK.
- وجود وظيفة في الواجهة أو في الفهرس لا يعني أنها مقبولة أو جاهزة إنتاجياً.
- يجب تشغيل `flutter analyze` و`flutter test` والبناء الفعلي في بيئة تحتوي Flutter SDK قبل اعتماد الإصدار.
- أي خدمة خارجية تحتاج حساباً أو مفاتيح أو إعدادات مؤسسية يجب إعدادها بطريقة آمنة؛ لا تضع الأسرار في المصدر.
