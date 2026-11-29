# ملف تسليم جلسة الاستئناف

- المشروع: Smart Horizons Comprehensive Academy
- خط الأساس: V3.82.0+82 — الحالة الحالية V3.82.1 (تعزيز اختبارات المنسق)
- ما تم: `PlanStorage` + اختبارات `HomePlanCoordinator` (انظر CHANGELOG_AR.md).
- لم يُشغَّل Flutter بعد: ابدأ بـ `flutter pub get` ثم `dart format --set-exit-if-changed` على الملفات المعدلة:
  `lib/core/storage/plan_storage.dart`, `lib/core/storage/local_store.dart`, `lib/core/home/home_plan_coordinator.dart`, `test/home_plan_coordinator_test.dart`
- ثم `flutter analyze` و`flutter test test/home_plan_coordinator_test.dart` وبعدها `flutter test` كاملاً.
- لا توجد ترحيلات Hive ولا تغييرات في معرفات الأنظمة أو مخططات التخزين.

## الأولوية التالية
1. تشغيل `flutter analyze` و`flutter test` كاملاً؛ اختبارات Hive الحقيقية موجودة في `test/local_store_cas_test.dart` وتحديث اللوحة الحي في `test/learner_dashboard_live_update_test.dart`.
2. اختبار الجهاز للبنود 01–08 (السحب، المنتقيات، الاختصارات، المؤشرات الموزونة) لأن الاختبارات لا تغطي اللمس والتخطيط الفعلي.
3. إغلاق أدلة الأنظمة 1–8 بعد نجاح الخطوتين السابقتين، ثم الانتقال إلى 9–19.

**مهم:** لا يُسجَّل أي نظام كـ ACCEPTED قبل إرفاق دليل التنفيذ والاختبار والبيئة والمراجعة. الوضع الحالي 0/270.
