# V4.49 — تحويل محركات توزيع الوقت إلى الثواني

## تعديلات فعلية على ملفات المصدر
- `lib/core/learning/day_plan_budget.dart`: الميزانية ومجموع فترات التركيز والاستراحات وحساب تجاوز الميزانية أصبحت تستعمل الثواني الصحيحة. حقول الدقائق في المخرجات للتوافق فقط.
- `lib/features/home/learner_dashboard_screen.dart`: تمرير الإعدادات الدقيقة من `DashboardSettings` إلى محرك الميزانية بدل الاعتماد على الحقول المقربة.
- `lib/core/learning/study_plan.dart`: دعم `dailySeconds` و`secondsPerItem` في توزيع عناصر خطة الدراسة وحفظ `durationSeconds` لكل عنصر.
- `lib/core/learning/lesson_review_plan.dart`: دعم `dailySeconds` و`secondsPerTask` لمهام مراجعة المناهج والاختبارات.
- `lib/core/home/home_timeline_plan.dart`: احتساب نهاية المهمة والجلسات المتعارضة بالثواني وحفظ مدة الجلسة الدقيقة.
- `lib/core/academy/academy_curriculum.dart`: قبول `durationSeconds` عند إنشاء عنصر منهجي جديد مع الإبقاء على حقل الدقائق القديم.
- `test/seconds_engines_v449_test.dart`: اختبارات لحساب بومودورو والميزانية الدقيقة وتوافق البيانات القديمة ومهام المراجعة القصيرة.

## قيود التحقق
لا يتوفر Flutter/Dart SDK في بيئة التحرير؛ لم تُشغّل اختبارات `flutter test` أو `flutter analyze` ولم يُتحقق من تشغيل Android/Web. لم تُحوّل كل عمليات إدخال وإخراج بيانات المناهج والـ CSV أو جميع شاشات التحكم. لا تُعتمد هذه النسخة نهائياً قبل اختبارها.
