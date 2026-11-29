# التقرير الهندسي — SHCA V6.205

## نطاق التنفيذ
على المصدر الفعلي V6.204؛ الإصدار 6.205.0+411. دفعة متابعة محددة وليست إغلاقًا لكل النقاط الـ28. لم تحذف أي ملف من V6.204. المقارنة مع V6.203: 2332 ملفًا غائبًا، جميعها من v694 المستبعد سابقًا؛ لم نستبعده مرة ثانية. الحزمة الأصلية V6.203 محفوظة.

## المنجز
- مركز إدارة الأقسام: تراجع وإعادة تطبيق محفوظان عبر إعادة فتح المركز؛ آخر 12 عملية متصلة فقط. يحفظ النص الأصلي للفهرس وسجل الحركة معًا في معاملة سجل الاسترداد الموجودة في LocalStore. تحقق CAS من الفهرس والسجل؛ تعارض الكتابات يمنع الاستعادة القديمة. بعد تعديل جديد تزال إمكانية إعادة تطبيق الفرع المتراجع عنه، وعند انقطاع السلسلة يبدأ فرع جديد. هذه آلية تراجع للفهرس وليس لحذف بيانات المستخدم أو درجاته. لا حذف من أقسام المحتوى، ولا تغيير صلاحيات.
- مؤشرات حقيقية للفهرس: الأقسام الرئيسية والفرعية الظاهرة وغير الظاهرة، مع مراعاة إخفاء الأب. زر المؤشرات يفتح حوارًا متجاوبًا؛ لا تُنشأ إحصاءات استخدام وهمية.
- بحث موحد للقوائم الكبيرة وفهرس الأقسام: إزالة التشكيل والتطويل من نسخة البحث، توحيد الألف والياء والأرقام العربية والفارسية، مطابقة الكلمات بصرف النظر عن ترتيبها. لا تغيير للنصوص المخزنة والمعرفات. فهرسة تسميات الخيارات مرة عند فتح المحدد وتحديثها عند تغيير قائمة الخيارات.
- توحيد المظهر والأداء: تخزين ThemeData مؤقتًا بنسختين (فاتح/داكن)، بمفتاح يشمل قيم الألوان والشكل والحركة والإعدادات المؤسسية؛ يتغير عند تعديلها حتى لو تغيرت الحقول مباشرة. الرسوم البيانية المشتركة تحترم وضع الانسيابية وإعداد تقليل الحركة. لم نغير لوحة المستخدم المحفوظة.
- أزرار تحديث فعلية في 14 شاشة إدارة مؤسسية (قراءة الصلاحيات، السياسات، التفويضات، التعافي، الجرد، التقارير وغيرها) و5 شاشات تعليمية (الواجبات، الاختبارات القصيرة، الأدلة، التحكم بقاعة التعلم، الأرشيف). ترتبط بالقراءة القائمة وليست أزرارًا شكلية، مع حارس الانشغال والحساب حيث متاح. لا تغيير لعقود الخادم.
- استعلاما OCR ودفتر قاعة التعلم الدوريان يعملان عند ظهور مسارهما وفي حالة resumed فقط. لا إيقاف الحفظ التلقائي أو الحماية أو عمليات الوسائط النشطة. هذا ليس تعليقًا عامًا لكل عمليات التطبيق.

## التحقق المنفذ
- اختبارات Node: 2624 نجاح، صفر فشل، من تشغيل جديد داخل V6.205؛ سجل مستقل. الخادم لم يتغير.
- فحص معجمي للأقواس والنصوص: 1522 ملف Dart، صفر إخفاق؛ مسارات الاستيراد المحلية: 1522 ملف، صفر مفقود.
- اختبارات أداة الفحص المعجمي: 8 ناجحة.
- 5 اختبارات Dart جديدة مكتوبة، لم تُشغّل (سجل التراجع، التعارض، الفروع، البحث، ذاكرة الثيم).
- Flutter/Dart SDK غير متوفر؛ لم ينفذ flutter analyze أو flutter test أو APK أو اختبار تشغيل Firebase أو قياس الأداء الحقيقي. لا ادعاء بإغلاق أخطاء المترجم أو تحسن زمني مقاس.
- تحقق سلامة الأرشيف والبصمات أثناء التغليف، ولا ملفات مفقودة من V6.204.

## حدود الإنجاز والقرارات
- ملفات Dart المعدلة: 26؛ ملفات برمجية/اختبارية/أداة جديدة: 4؛ أقل من اتفاق الحد الأدنى (50/70). لم نضخم الجرد أو نستبدل أنظمة قائمة. لا ملفات محذوفة.
- تم اختيار تاريخ تراجع محدود 12 لمنع نمو التخزين، وهو إعداد جديد لم يحدده المستخدم. لا يُحذف المحتوى الأصلي. لم تتم ترقية الحزم أو تغيير قواعد البيانات السحابية لأن التوافق يحتاج SDK وبيئة اختبار.
- متبقٍ: تعميم تصميم الواجهات المستقلة والقوائم والحقول والجداول، تدقيق بقية الأقسام الفارغة والجزئية، استكمال التكامل وقواعد الحذف/الاستعادة الآمنة لكل نظام، تقييم التقنيات، قياس الإقلاع والتنقل والذاكرة، والتحقق النهائي عبر Flutter. لا تعتبر هذه الحزمة إصدارًا نهائيًا للإنتاج.

## تشغيل التحقق
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6205_WINDOWS.ps1 -BuildApk
```

## الملفات المعدلة قبل التقرير
- CHANGELOG_AR.md
- lib/app/appearance.dart
- lib/app/widgets/academy_search_select_dialog.dart
- lib/app/widgets/horizon_charts.dart
- lib/core/storage/local_store.dart
- lib/features/academy/academy_competency_evidence_screen.dart
- lib/features/academy/academy_learning_hall_journal_screen.dart
- lib/features/academy/academy_practice_quizzes_screen.dart
- lib/features/academy/academy_recommendation_archive_screen.dart
- lib/features/academy/academy_training_assignments_screen.dart
- lib/features/academy/curriculum_import_center_screen.dart
- lib/features/academy/learning_hall_control_center_screen.dart
- lib/features/administration/foundation_backfill_plan_screen.dart
- lib/features/administration/foundation_backup_write_grant_screen.dart
- lib/features/administration/foundation_calendar_push_policy_screen.dart
- lib/features/administration/foundation_certificate_emergency_screen.dart
- lib/features/administration/foundation_institution_participation_screen.dart
- lib/features/administration/foundation_learning_delivery_screen.dart
- lib/features/administration/foundation_operations_health_screen.dart
- lib/features/administration/foundation_policy_history_archive_screen.dart
- lib/features/administration/foundation_policy_restore_delegation_screen.dart
- lib/features/administration/foundation_recommendation_control_screen.dart
- lib/features/administration/foundation_recovery_bundle_screen.dart
- lib/features/administration/foundation_recovery_inventory_screen.dart
- lib/features/administration/foundation_recovery_replica_screen.dart
- lib/features/administration/foundation_report_delegation_screen.dart
- lib/features/home/catalog_manager_screen.dart
- pubspec.yaml

## الملفات الجديدة قبل التقرير
- START_V6205_HERE_AR.md
- delivery/V6_205_NODE_TESTS.log
- lib/app/widgets/academy_search_text.dart
- lib/core/catalog/catalog_edit_history.dart
- test/v6205_catalog_history_test.dart
- tools/VERIFY_V6205_WINDOWS.ps1
