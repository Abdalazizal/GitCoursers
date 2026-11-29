# تقرير التنفيذ V6.170 — 6.170.0+376

## 1. المصدر وحجم الإنجاز الحقيقي
المصدر الأصلي SHCA_V6169.zip. أضيفت 58 ملفًا برمجيًا واختباريًا فعليًا: 20 ملف خادم، 13 ملف اختبار Node وأدوات محاكاة، 20 ملف Dart للواجهات والنماذج والخدمات، و5 ملفات اختبار Flutter. عُدّل 21 ملفًا قائمًا؛ لم يُحذف أي ملف. تحقق هدف إضافة 50 ملفًا فأكثر، لكن هدف تعديل 70 ملفًا لم يتحقق، والنقص 49 ملفًا. لم تُستخدم تعديلات شكلية أو مكررة لإكمال العدد. يحتفظ المشروع بجميع ملفات المصدر بما فيها v694؛ تُحفظ النسخ الأصلية للملفات المعدلة في أرشيف مستقل داخل الحزمة.

## 2. سلة استعادة التقارير ودورة حياة الحذف
- foundationReportRetention: preview/apply/move. إعادة استخدام معاينة V6.169 وحماية أحدث لقطة؛ عند التأكيد تُنقل اللقطات إلى سلة الاستعادة بدل حذفها نهائيًا. نقل 20 لقطة كحد أقصى مع مطابقة البصمات، وحفظ النسخة الكاملة، وإزالة اللقطة من الأرشيف النشط وسجل التدقيق في المعاملة نفسها. action=move جديد حتى لا يرسل التطبيق الجديد طلب apply إلى خادم V6.169 قديم يحذف دون سلة. يدعم الخادم الجديد apply القديم كعملية نقل قابلة للاستعادة، لا حذف نهائي. يلزم نشر الخادم والتطبيق معًا، والتأكد من قواعد البيانات والفهارس في البيئة المرحلية.
- foundationReportTrash: list/get/restore/requestPurge/cancelPurge/reviewPurge. تصفح 20 لقطة لكل صفحة، مع استقلال المؤسسة والفترة. معاينة المحتوى المحفوظ، واستعادة المعرف والمحتوى والبصمة الأصلية داخل معاملة. رفض الاستعادة إذا وجدت لقطة نشطة بالمعرف نفسه أو تغيرت البصمة. إعادة الاستعادة لا تنسخ البيانات الأصلية للطالب ولا تعيد إنشاء التقرير من العدادات الحالية. قد تصبح اللقطة المستعادة مؤهلة للنقل مجددًا وفق سياسة الاحتفاظ الحالية.
- لا حذف نهائي قبل مرور 30 يومًا من النقل إلى السلة. يتطلب الحذف طلبًا من مدير منصة ثم موافقة مدير منصة مختلف خلال سبعة أيام، مع إعادة فحص أهلية مقدم الطلب قبل الموافقة. يمكن الرفض أو سحب الطلب من منشئه أو الاستعادة (تلغي الطلب). الطلب المنتهي لا ينفذ تلقائيًا ويمكن إنشاء طلب جديد. التحقق من Firebase Auth ليس ذريًا مع Firestore. لا حذف آلي، ولا استعادة للقطات المحذوفة قبل V6.170. البصمات للتحقق من سلامة بنية البيانات، وليست توقيعًا رقميًا.
- إضافة مجموعة academy_enterprise_report_trash مع حظر الوصول المباشر وفهرس أيام الفترة/وقت النقل. لا حذف لبيانات الطلاب أو المحافظ أو سجل التدقيق أو نتائج التشغيل. تاريخ الإجراءات يبقى في foundation_audit؛ لا توجد مهمة تنظيف آلي للسلة أو لسجل الطلبات.

## 3. التوقيت ومراجعات سياسة التقارير
- إضافة دقيقة يومية ثابتة بتوقيت UTC اختيارية إلى سياسة الجدولة، ضمن 0..1439. السجلات القديمة بلا الحقل تحافظ على الجدولة النسبية. أول استحقاق في أقرب وقت UTC محدد لم يمر؛ الاستحقاق اللاحق يعتمد على تاريخ UTC الذي تم فيه الحفظ زائد الفاصل المختار. لا يدعم DST أو المناطق الزمنية بأسماء IANA، ولا يجمع الفترات الفائتة تلقائيًا. العامل السابق كل 15 دقيقة، ولا يوجد ضمان للتنفيذ في الدقيقة المحددة.
- runNow: طلب تنفيذ في أقرب دورة، لا يتجاوز الحد الزمني للحفظ أو الحجز الجاري؛ يتطلب تفعيل السياسة، مراجعة مطابقة وسببًا. يسجل مراجعة جديدة وهوية المدير الذي طلب التشغيل.
- policyHistory وrestorePolicy: تاريخ غير قابل للتعديل عبر الواجهات لكل مؤسسة وفترة، يتضمن إعدادات كل مراجعة من V6.170 فصاعدًا مع بصمة SHA-256. 20 مراجعة لكل صفحة. الاستعادة تنشئ مراجعة جديدة، وتعيد القيم فقط لا بيانات تاريخ التشغيل أو اللقطات، وتبطل الحجز السابق، وترفض الكتابة فوق مراجعة أحدث. لا ترحيل تلقائي لمراجعات ما قبل الإصدار. تحفظ المراجعة مع السياسة والتدقيق في معاملة واحدة.

## 4. تنبيهات التشغيل المؤسسية
- foundationReportAlerts: list/ack. ينشئ عامل الجدولة تنبيهًا ضمن معاملة إنهاء تشغيل مسجل بالفشل أو حفظ تقرير جزئي، ويعرض هوية اللقطة عند توفرها. لا تخزين لنص الاستثناء أو بيانات الطالب. التنبيهات مشتركة بين مديري المنصة المخولين، مستقلة بالمؤسسة وفترة التقرير، 20 تنبيهًا لكل صفحة، مرشح غير المراجعة فقط، وتسجيل الاطلاع مع سبب وبصمة مطابقة. تسجيل الاطلاع ليس إصلاحًا للحادث. لا Push أو بريد إلكتروني، ولا تنبيه مضمون إذا تعطل العامل قبل إنهاء المعاملة. لا حذف تلقائي للتنبيهات؛ يظل تاريخها محفوظًا. فهرس report_schedule_alerts مطلوب عند النشر.

## 5. المسح التعليمي التلقائي القابل للاستئناف
- academyRecommendationWalk: get/start/step/cancel. مهمة واحدة محفوظة لكل حساب طالب داخل مؤسسته، بمعرف عشوائي ومراجعة CAS وبصمة تحقق. بدء جولة جديدة يتطلب مراجعة المهمة الحالية ويستبدلها، وإلغاء الجولة لا يعدل الدرجات أو التسجيلات. صلاحية 24 ساعة، حد 5000 خطوة؛ لا يعني ذلك اختبار أداء بهذا الحجم. انتهاء المهلة يمنع المعالجة؛ المهمة المنتهية تبقى إلى أن تستبدل بجولة جديدة، ولا توجد جدولة تنظيف مستقلة.
- يتنقل محرك المسح عبر دليل الشعب المقبولة والبرامج والدورات، ويستعمل معاملات V6.168 للتحقق من التسجيل والقبول والأنساب والمتطلبات، ثم محرك التوصيات السابق لفحص صفحة دروس واحدة في كل خطوة. يحتفظ بطوابير الصفحات وبمؤشرات القراءة على الخادم، ولا يثق في مؤشرات أو معرفات يرسلها العميل. صفحات الدليل 10 سجلات، وصفحات الدروس درسان؛ قد يعيد الدليل صفحة فارغة بمؤشر متابعة. لا تجاوز للصفحة الفارغة. إعادة التحقق من الهوية قبل وبعد كل طلب. الأرقام تمثل صفحات ودروسًا وسياقات دورات تمت معالجتها؛ قد تظهر دورة في أكثر من سياق، ولا تُعد أعدادًا فريدة لجميع التسجيلات. إحصاءات الجولة ليست لقطة ذرية، وقد تتغير البيانات بين الطلبات. انتهاء الجولة يعني انتهاء المرور على الدليل المتاح، لا إثبات اكتمال التعلم أو التسجيلات المخفية/غير المتاحة. تعذر قراءة الدليل يوقف الخطوة مع بقاء المؤشر لإعادة المحاولة؛ الدورة التي يرجعها محرك التوصيات غير متاحة تُسجل كحالة غير متاحة ويتابع المسح. حماية CAS تمنع تثبيت المؤشر مرتين؛ قد تكرر الطلبات المتزامنة تكلفة القراءة قبل رفض أحدها. لا عامل يعمل في الخلفية لهذه الخدمة، ولا حصة يومية مستقلة لبدء الجولات؛ يجب مراجعة التكلفة قبل الإنتاج.
- واجهة مسح مستقل من مركز التوصيات السابق: تحميل الحالة، بدء/إعادة بدء، خطوة واحدة أو حتى خمس خطوات متتالية أثناء بقاء الشاشة مفتوحة، إيقاف بعد الطلب الجاري، إلغاء المهمة. تجميع ما يصل إلى 100 توصية في ذاكرة الشاشة مع إزالة التكرار حسب سياق الدورة والدرس وترتيب المرتجع أولًا، دون ادعاء ترتيب شامل. لا حفظ لمحتويات التوصيات على الخادم أو الجهاز؛ قد تضيع نتيجة خطوة إذا انقطع الاتصال بعد حفظ المؤشر وقبل وصول الرد. يمكن إعادة الجولة. تُمسح القائمة عند تبديل الحساب أو بدء جولة جديدة أو إلغائها، ويمكن مسحها يدويًا. لا درجات رسمية أو ذكاء اصطناعي خارجي أو إجابات اختبار. حظر وصول العميل المباشر لمجموعة academy_recommendation_walks.

## 6. الواجهات والتصميم
- ثلاث شاشات إدارية جديدة للسلة والتنبيهات ومراجعات السياسة، ومكونات التحكم بالتوقيت وحالة التشغيل، وشاشة مسح تعليمية ومكونات التحكم والحالة والتوصيات. توحيد الثيم الثلجي المحلي لست شاشات تقارير مع الخلفية #F0F7FC والبطاقات البيضاء والعناوين #173A56 والأزرار #345B75؛ لا تغيير للثيم العام أو تخصيصات بقية التطبيق. استخدمت الشاشات الإدارية حارس الحساب السابق، ونماذج تحقق بنيوي للاستجابات والتصفح، مع حالات الانتظار والأخطاء والتأكيدات.

## 7. الاختبارات الفعلية وحدودها
- 1802 اختبار Node ناجحًا، 35 حالة جديدة مقارنة بـ1767 في V6.169، و68 اختبارًا مركزًا؛ صفر فشل وصفر تخطٍ. فحص صياغة 343 ملف CJS من الخادم ناجح. الاختبارات تشمل المعاينة والنقل والاستعادة، الحذف المستقل والرفض وانتهاء المهلة وإعادة التحقق من مقدم الطلب، المراجعات والتعارض، الجدولة UTC، التنبيهات، التصفح، التوافق مع الخادم القديم في أمر النقل، المسح عبر صفحات متعددة، استئناف المؤشر، التزامن والعزل ورفض فساد البيانات. معاملات قاعدة البيانات وهمية ومتسلسلة، وليست Firebase Emulator أو اختبار تزامن إنتاجي. تحقق نصي من تسجيل الوظائف والقواعد والفهارس، لا نشر أو اختبار قواعد حقيقي.
- 10 حالات اختبار Dart جديدة مكتوبة في 5 ملفات جديدة وملف سابق معدل؛ لم تُشغل. لا Flutter ولا Dart ولا Firebase CLI في هذه البيئة. لا APK ولا اختبار بصري أو تشغيل Firebase/Cloud Scheduler/App Check فعلي. يلزم تشغيل flutter analyze وflutter test، والتحقق من فهارس وقواعد ووظائف Firebase في مشروع مرحلي، واختبارات الحمل والأمان والتكلفة. لا أعتبر المشروع مكتملًا إنتاجيًا.
- 21 ملفًا معدلًا، 58 ملف تطوير جديد، 5039 ملفًا سابقًا مطابقًا، صفر حذف. تُضمّن سجلات الاختبارات وبيان SHA-256 والنسخ الأصلية للملفات المعدلة.

## 8. ما زال متبقيًا
الترحيل التاريخي الآلي لكامل المؤسسات؛ منح الإنجازات للمحافظ فوق 2000 إيصال؛ المصمم الحر للشارات؛ QR والتوقيع المؤسسي وبوابة تحقق خارجية؛ تحسين التوصيات الشاملة وحفظ النتائج بسياسة مناسبة؛ مزود AI فعلي؛ Push والبريد؛ تفويض الصلاحيات وفصل جميع سياسات الحوكمة؛ النسخ الاحتياطي الخارجي الكامل؛ مراقبة الخوادم والنشر؛ التصميم الثلجي العام؛ اختبارات Flutter والحمل والأمان الفعلية. ضمن التقارير تبقى المنطقة الزمنية المحلية وDST، مراقبة تعطل العامل قبل حفظ الحالة، سياسة الاحتفاظ بالتنبيهات، النسخ الخارجي. ضمن المسح تبقى المعالجة المجدولة والحدود التشغيلية واختبار الحمل. لم يتحقق طلب تعديل 70 ملفًا قائمًا؛ هذه دفعة 58 إضافة برمجية واختبارية و21 تعديلًا حقيقيًا.

## 9. الملفات المعدلة (21)
- `backend/functions/academy_report_archive_store.cjs`
- `backend/functions/academy_report_retention_contract.cjs`
- `backend/functions/academy_report_retention_service.cjs`
- `backend/functions/academy_report_schedule_contract.cjs`
- `backend/functions/academy_report_schedule_lease.cjs`
- `backend/functions/academy_report_schedule_service.cjs`
- `backend/functions/academy_report_schedule_store.cjs`
- `backend/functions/index.cjs`
- `backend/test/academy_report_retention_service.test.cjs`
- `firestore.indexes.json`
- `firestore.rules`
- `lib/core/academy/academy_report_schedule.dart`
- `lib/features/academy/academy_cross_course_recommendation_screen.dart`
- `lib/features/administration/foundation_enterprise_report_screen.dart`
- `lib/features/administration/foundation_report_archive_screen.dart`
- `lib/features/administration/foundation_report_schedule_screen.dart`
- `lib/features/administration/widgets/foundation_report_retention_panel.dart`
- `lib/features/administration/widgets/foundation_report_schedule_policy_panel.dart`
- `lib/features/administration/widgets/foundation_report_schedule_status_panel.dart`
- `pubspec.yaml`
- `test/v6169_report_schedule_test.dart`

## 10. ملفات التطوير الجديدة (58)
- `backend/functions/academy_recommendation_walk_advance.cjs`
- `backend/functions/academy_recommendation_walk_callable.cjs`
- `backend/functions/academy_recommendation_walk_contract.cjs`
- `backend/functions/academy_recommendation_walk_directory.cjs`
- `backend/functions/academy_recommendation_walk_progress.cjs`
- `backend/functions/academy_recommendation_walk_service.cjs`
- `backend/functions/academy_recommendation_walk_state.cjs`
- `backend/functions/academy_recommendation_walk_store.cjs`
- `backend/functions/academy_recommendation_walk_tree.cjs`
- `backend/functions/academy_report_alert_callable.cjs`
- `backend/functions/academy_report_alert_contract.cjs`
- `backend/functions/academy_report_alert_service.cjs`
- `backend/functions/academy_report_alert_store.cjs`
- `backend/functions/academy_report_policy_revision.cjs`
- `backend/functions/academy_report_schedule_clock.cjs`
- `backend/functions/academy_report_trash_callable.cjs`
- `backend/functions/academy_report_trash_contract.cjs`
- `backend/functions/academy_report_trash_service.cjs`
- `backend/functions/academy_report_trash_store.cjs`
- `backend/functions/academy_report_trash_transition.cjs`
- `backend/test/academy_recommendation_walk_contract.test.cjs`
- `backend/test/academy_recommendation_walk_directory.test.cjs`
- `backend/test/academy_recommendation_walk_progress.test.cjs`
- `backend/test/academy_recommendation_walk_service.test.cjs`
- `backend/test/academy_recommendation_walk_tree.test.cjs`
- `backend/test/academy_report_alert_service.test.cjs`
- `backend/test/academy_report_policy_revision.test.cjs`
- `backend/test/academy_report_schedule_clock.test.cjs`
- `backend/test/academy_report_trash_contract.test.cjs`
- `backend/test/academy_report_trash_service.test.cjs`
- `backend/test/academy_v6170_integration.test.cjs`
- `backend/test/helpers/recommendation_walk_fixture.cjs`
- `backend/test/helpers/report_trash_fixture.cjs`
- `lib/core/academy/academy_recommendation_walk_buffer.dart`
- `lib/core/academy/academy_recommendation_walk_cloud.dart`
- `lib/core/academy/academy_recommendation_walk_job.dart`
- `lib/core/academy/academy_recommendation_walk_result.dart`
- `lib/core/academy/academy_report_alert.dart`
- `lib/core/academy/academy_report_policy_revision.dart`
- `lib/core/academy/academy_report_trash.dart`
- `lib/features/academy/academy_recommendation_walk_screen.dart`
- `lib/features/academy/widgets/academy_recommendation_walk_buffer_panel.dart`
- `lib/features/academy/widgets/academy_recommendation_walk_controls.dart`
- `lib/features/academy/widgets/academy_recommendation_walk_results.dart`
- `lib/features/academy/widgets/academy_recommendation_walk_status.dart`
- `lib/features/administration/foundation_report_alerts_screen.dart`
- `lib/features/administration/foundation_report_design.dart`
- `lib/features/administration/foundation_report_policy_history_screen.dart`
- `lib/features/administration/foundation_report_trash_screen.dart`
- `lib/features/administration/widgets/foundation_report_alert_card.dart`
- `lib/features/administration/widgets/foundation_report_clock_panel.dart`
- `lib/features/administration/widgets/foundation_report_policy_revision_card.dart`
- `lib/features/administration/widgets/foundation_report_trash_card.dart`
- `test/v6170_recommendation_walk_buffer_test.dart`
- `test/v6170_recommendation_walk_test.dart`
- `test/v6170_report_alert_test.dart`
- `test/v6170_report_policy_revision_test.dart`
- `test/v6170_report_trash_test.dart`
