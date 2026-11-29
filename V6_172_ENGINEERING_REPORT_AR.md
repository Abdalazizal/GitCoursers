# تقرير التنفيذ والتسليم V6.172 — 6.172.0+378

## مصدر الإصدار وحجم العمل
استعيد مجلد العمل الفعلي غير المعبأ من الجولة السابقة /tmp/shca172 وقورن بالأرشيف V6.171. تمت إضافة الحذف الجماعي المؤكد وإصلاح إعادة محاولة حفظ جولة مؤرشفة بعد بدء جولة جديدة. هذا تسليم تراكمي لما تم تنفيذه في الجولتين، لا ادعاء بتنفيذ كل التعديلات في الجولة الأخيرة وحدها. 25 ملفًا جديدًا (9 خادم، 13 Dart، 3 اختبارات Node)، و11 ملفًا معدلًا، دون حذف أي ملف سابق. 6 مرفقات تسليم إضافية غير محسوبة في التطوير. لم يتحقق هدف 50 ملفًا جديدًا و70 ملفًا معدلًا. حفظت النسخ الأصلية للملفات المستبدلة.

## أرشيف التوصيات
- academyRecommendationArchive: list/save/get/compare/remove/removeMany. سجل مستقل داخل المؤسسة، مفتاح مشتق من UID ومعرف الجولة، حتى عشر لقطات لكل طالب. حفظ صريح بطلب الطالب، بعد اكتمال أو إلغاء أو بلوغ سقف أو انتهاء جولة المسح، ومطابقة مراجعة اللقطة والجولة. لا تمديد لتاريخ الاحتفاظ الأصلي؛ لا حفظ للقطات المنتهية. لا ينشأ الأرشيف تلقائيًا عند بدء جولة بديلة. تُسترجع اللقطة بعد استبدال الجولة الحالية إذا لم تنته صلاحيتها.
- بصمة SHA-256 للسلامة البنيوية وليست توقيعًا رقميًا. فحص الهوية الحية قبل المعاملة وبعدها، عزل المؤسسة والطالب، منع الوصول المباشر، حماية App Check. لا تقدم اللقطات صلاحية قراءة الدورة الحالية، ولا تتغير الدرجات أو الحضور. قد تعرض لقطة سابقة بيانات رصد قديمة حتى انتهاء الاحتفاظ مع استمرار أهلية الحساب داخل المؤسسة. الأرشيف محدود بسعة اللقطة الأصلية 200 توصية.
- المقارنة الزمنية بين جولتين حسب السياقات المشتركة، عدد المتطابق والموجود في واحدة فقط، فروق الأنشطة المتبقية والمرتجعة، وعدد مرات إغفال عناصر. لا تُفسر التوصية الغائبة كإنجاز؛ المسح قد يكون جزئيًا. لا تقارن درجات رسمية.
- إصلاح جديد: إعادة طلب الحفظ بنفس معرف الجولة ومراجعة اللقطة المؤرشفة غير المنتهية تعيد السجل نفسه حتى بعد استبدال الجولة الحالية؛ اختلاف المراجعة أو انتهاء الصلاحية يرفض الطلب. لا تعاد كتابة الأرشيف.
- حذف جماعي جديد: طلب صريح بعد تأكيد المستخدم للنسخ المعروضة حتى عشر نسخ بمعرفاتها وبصماتها. يمنع التكرار في الطلب، يراجع كل السجلات قبل الكتابة، ويتراجع عن العملية كلها إذا اختلفت بصمة سجل موجود. السجل الغائب يُعامل كحذف سابق (إعادة الطلب آمنة)، ولا يستعلم خارج حساب الطالب. لا يمس اللقطة الحالية أو التوصيات غير المحددة. واجهة Flutter وزر تأكيد وعدّ نتيجة على مستوى الاستجابة. لا حذف تلقائي لجميع بيانات الطالب.

## حوكمة السياسات ومراقبة الأرشيف
- foundationRecommendationPolicyHistory: سجل المراجعات غير القابلة للتعديل من العميل، 20 مراجعة لكل صفحة، مؤشر قائم على وثيقة مراجعة صحيحة. عند أول تعديل لرأس سياسة V6.171 تُحفظ النسخة السابقة؛ لا يمكن استرجاع تاريخ غير موجود قبل ذلك. حفظ السياسة الجديدة وتاريخها والتدقيق معًا. استعادة قيم مراجعة محفوظة كمراجعة جديدة مع السبب وCAS، لا تغيير مدة اللقطات القديمة. تغيير مراجعة السياسة قد يبطل الموافقة الآلية السابقة عند إعادة فحصها.
- foundationRecommendationArchiveStatus: عدادات المخزن والمنتهي وغير المنتهي، دون أسماء أو هويات، null عند تعذر الاستعلام، ومؤشر تعارض العدادات. استعلامات منفصلة لا تمثل لقطة ذرية.
- academyRecommendationArchiveCleanup: كل 60 دقيقة، حد 100 وثيقة في الدفعة، إعادة تحقق من السجل وصلاحيته داخل المعاملة. foundationCleanupRecommendationArchive: يدوي لمؤسسة مع توثيق البداية والنتيجة والسبب. قد تعيق سجلات فاسدة متراكمة تنظيف الدفعات اللاحقة؛ لا توجد معالجة إصلاح شاملة. لا حذف لسجل السياسات أو اللقطة الحالية أو الحصص أو بيانات الطالب الأكاديمية. سجل البداية والنتيجة ليس ذريًا مع كافة عمليات التنظيف.
- واجهات أرشيف الطالب والمقارنة، وتاريخ السياسة والاستعادة، ومؤشرات الأرشيف والتنظيف. استخدام الهوية البصرية الحالية والثيم المحلي للتقارير. لم يختبر البناء أو العرض البصري.

## الاختبارات
1852 اختبار Node ناجحًا (16 حالة إضافية مقارنة بـ1836 في V6.171، منها حالتان جديدتان في هذه الجولة)، صفر فشل وصفر تخط. 15 اختبارًا مركزًا في ملفات الأرشيف والسياسة والمؤشرات الثلاثة. فحص صياغة 374 ملف CJS ناجح. تشمل الاختبارات التزامن الوهمي وrollback ورفض المعاينة والبصمة الخاطئة والحذف الجماعي وإعادة الحفظ بعد بدء جولة جديدة. المحاكاة ليست Firebase Emulator ولا اختبار حمل حي. لم تتوفر Flutter/Dart/Firebase CLI، لا APK ولا نشر ولا اختبارات تشغيل وبناء Flutter. يجب نشر القواعد والفهارس والخادم مع التطبيق واختبارها مرحليًا.

## المتبقي والقرارات
الترحيل الآلي الشامل للمؤسسة، منح الإنجازات للمحافظ الكبيرة، المصمم البصري الحر للشارات، QR والتوقيع المؤسسي والتحقق الخارجي، AI الحي، Push والبريد، التفويض المؤسسي، النسخ الخارجي الكامل، النشر ومراقبة الخوادم، التصميم الثلجي الشامل، واختبارات التشغيل والحمل والأمان. تحسين سعة وجدولة مسح التوصيات والأرشيف والتنظيف. اعتماد سقف عشر نسخ وعدم تمديد الاحتفاظ الأصلي واشتراط الحذف الصريح؛ ليست حوكمة كاملة لكل البيانات. لا يدعى اكتمال الإنتاج.

## الملفات المعدلة (11)
- `backend/functions/academy_recommendation_policy_contract.cjs`
- `backend/functions/academy_recommendation_policy_service.cjs`
- `backend/functions/academy_recommendation_saved_callable.cjs`
- `backend/functions/index.cjs`
- `backend/test/academy_recommendation_deployment.test.cjs`
- `firestore.indexes.json`
- `firestore.rules`
- `lib/features/academy/academy_recommendation_walk_screen.dart`
- `lib/features/academy/academy_saved_recommendations_screen.dart`
- `lib/features/administration/foundation_recommendation_control_screen.dart`
- `pubspec.yaml`

## ملفات التطوير الجديدة (25)
- `backend/functions/academy_recommendation_archive_callable.cjs`
- `backend/functions/academy_recommendation_archive_cleanup.cjs`
- `backend/functions/academy_recommendation_archive_compare.cjs`
- `backend/functions/academy_recommendation_archive_contract.cjs`
- `backend/functions/academy_recommendation_archive_record.cjs`
- `backend/functions/academy_recommendation_archive_service.cjs`
- `backend/functions/academy_recommendation_archive_status.cjs`
- `backend/functions/academy_recommendation_archive_store.cjs`
- `backend/functions/academy_recommendation_policy_history.cjs`
- `backend/test/academy_recommendation_archive.test.cjs`
- `backend/test/academy_recommendation_archive_status.test.cjs`
- `backend/test/academy_recommendation_policy_history.test.cjs`
- `lib/core/academy/academy_recommendation_archive_cloud.dart`
- `lib/core/academy/academy_recommendation_archive_comparison.dart`
- `lib/core/academy/academy_recommendation_archive_entry.dart`
- `lib/core/academy/academy_recommendation_archive_status.dart`
- `lib/core/academy/academy_recommendation_policy_history.dart`
- `lib/core/academy/academy_recommendation_policy_revision.dart`
- `lib/features/academy/academy_recommendation_archive_screen.dart`
- `lib/features/academy/widgets/academy_recommendation_archive_comparison_panel.dart`
- `lib/features/academy/widgets/academy_recommendation_archive_entry_card.dart`
- `lib/features/academy/widgets/academy_recommendation_archive_snapshot_panel.dart`
- `lib/features/administration/foundation_recommendation_history_screen.dart`
- `lib/features/administration/widgets/foundation_recommendation_archive_status_panel.dart`
- `lib/features/administration/widgets/foundation_recommendation_policy_revision_card.dart`
