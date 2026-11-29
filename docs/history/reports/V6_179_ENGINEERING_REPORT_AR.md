# التقرير الهندسي V6.179 — 6.179.0+385

## نطاق الإصدار
المصدر المباشر SHCA_V6178.zip، بصمة SHA-256: `6b8f86bb2e25b5a8e57b49c0d1dabc70e039ffe2ac088c5d87577d758db7c5e3`.
تعديل 80 ملفًا سابقًا (75 Dart، أربعة CJS، وpubspec.yaml)، وإضافة 29 ملفًا برمجيًا واختباريًا وأداة تشغيل: 10 وحدات خلفية، ستة ملفات اختبار ومحاكاة Node، تسعة ملفات Dart في lib، ثلاثة ملفات اختبارات Dart وأداة Windows. المجموع 109 ملفات تطوير، لا احتساب التقرير والنسخ والسجلات. هدف التعديلات 70 تحقق، هدف الإضافات 50 لم يتحقق. لا حذف لملفات الأصل. لا تمثل الملفات السبعون سبعين وظيفة جديدة، بل دمجًا واحدًا واسع النطاق لحماية الاتصالات في أجزاء مختلفة.

## 1. حماية استدعاءات التطبيق
- استبدلت 115 موضعًا مباشرًا لاستدعاء httpsCallable في 70 ملفًا من Flutter بمسار sessionCallable مشترك؛ لم تغير أسماء الاستدعاءات أو معاملات المهلة أو الحمولات. يلتقط الحساب عند بدء الطلب ويتابع تغيّر UID، ويقارن وقت المصادقة ومطالبات الدور والمؤسسة وplatformRoot وemail_verified قبل وبعد الرد. يرفض الرد المكتشف أنه يعود لجلسة متغيرة، ويفصل الاشتراك في جميع الحالات. لا يحفظ رمز المصادقة ولا يستعمله خارج Firebase. فحص التغطية النصي تحقق من عدم بقاء استدعاءات مباشرة خارج الحارس.
- الحارس مكمل لتوثيق الخادم وقواعد Firestore، لا يمنع كل سباقات SDK أو يعيد عملية تم تنفيذها على الخادم، ولا يمحو البيانات التي عُرضت سابقًا أو يضمن كشف تبديل جميع المطالبات غير المدرجة. لا ضمان لعزل واجهة قديمة قبل بدء طلب جديد إن لم يكن لها حارس خاص بها. الاستدعاءات تتطلب حسابًا مصادقًا؛ يُستخدم FirebaseAuth الافتراضي كما في المصدر، مع قراءة نتائج رمز المصادقة مرتين. أثر الأداء على الأجهزة الفعلية غير مقاس. أربعة اختبارات Dart للحارس مكتوبة غير مشغلة.

## 2. التفويض المؤسسي والأرشيف
- توسعة وثيقة التفويض إلى schema 2: archiveRead منطقي ومجموعة healthGroups مستقلة من خمس مجموعات. قراءة وثائق schema 1 الأصلية مع بصماتها القديمة؛ الصلاحيات الجديدة معطلة ضمنيًا فيها. طلب grant القديم الذي لا يرسل حقول الصلاحيات الجديدة لا يمنحها. جميع المنح والإبطال بتوقع المراجعة وتوثيق السبب؛ تكتب نسخة مراجعة immutable في revisions داخل المعاملة نفسها مع التدقيق. لا ترحيل بأثر رجعي ولا استعادة تلقائية للمراجعات.
- academyDelegatedReportArchive: permissions، list، get، compare فقط. التحقق من الحساب والمؤسسة والدور والتفويض الحي وصلاحيته قبل وبعد القراءة؛ لا كتابة ولا منح حق root. أرشيف من 20 سجلًا لكل صفحة؛ يقرأ محتوى اللقطة الأصلية على الخادم، يتحقق من بصمتها، يحجب الأقسام غير المفوضة ويزيل معرف المسؤول وسبب الحفظ والبصمة الأصلية، وينشئ بصمة جديدة خاصة بالعرض المحدود. القائمة تعيد قراءة اللقطات لضمان تطابق بصمة العرض؛ تكلف قراءة إضافية. المقارنة تحجب المجموعات الممنوعة. 7/30/90 ضمن سقف التفويض. الإبطال يمنع الطلبات الجديدة، ولا يسحب النسخ السابقة من الحافظة أو الشاشة. لا ضمان ذرية عبر Auth والشبكة.
- foundationReportDelegationDirectory: قائمة 20 تفويضًا مسجلًا حسب معرف الوثيقة، للمؤسسة المحددة فقط. لا دليل لجميع حسابات Firebase؛ لا يعيد أسباب الحفظ ولا المسؤول. الحالة مخزنة محسوبة وقت القراءة، ليست دليلًا على سلامة الحساب الحي. تصفية الواجهة على الصفحات المحملة فقط. foundationReportDelegationHistory: 20 مراجعة في الصفحة، حسب رقم المراجعة تنازليًا، root فقط، دون تعديل أو استعادة. قد تتغير البيانات أثناء تصفح الصفحات. سجلات التفويض والمراجعات محمية بقاعدة المنع المباشر القائمة.
- دمج خيارات التفويض والأرشيف والمراقبة في الواجهات السابقة، إضافة شاشتي الدليل والتاريخ، إخفاء أدوات الحفظ والاستعادة والجدولة من العرض المفوض. التأكد من صلاحيات الأرشيف قبل إتاحته في الواجهة، وعند فشل طلب أرشيف مفوض تُزال البيانات المحملة في الشاشة. لا تمثّل هذه الإضافات تفويضًا عامًا لكل عمليات النظام.

## 3. المراقبة التشغيلية الموحدة
- foundationOperationsHealth وacademyDelegatedOperationsHealth، خمسة مجالات: مهام إرسال التنبيهات، تدقيق المحافظ، خطط الترحيل، جولات التوصيات، طلبات إلغاء الجوائز. عدادات لحالات السجلات المخزنة فقط باستخدام استعلامات تجميعية، ولا تُقرأ بيانات الطلاب الخام. لكل مجال حالة available/inconsistent/unavailable، إجمالي، حالات، غير مصنف، وعداد مراجعة بحسب المجال. القيم المفقودة أو غير المتسقة ليست صفرًا. كل استعلام مستقل، ليس لقطة ذرية أو إثباتًا لصحة الخدمات أو تسليم الرسائل. العدادات المحتاجة للمراجعة ليست كلها أخطاء (مثل انتظار الموافقة).
- صلاحيات المراقبة المفوضة مستقلة عن مجموعات التقارير والأرشيف، ولا ينفذ الاستعلام أصلًا للمجموعات غير المفوضة. recheck للتفويض بعد القراءة. شاشة ثلجية جديدة مع بطاقات متجاوبة وفلتر المجموعات المحتاجة مراجعة. تحويل الثيم المحلي لمركز العمليات إلى الثلجي مع المحافظة على الثيم العام وباقي الوظائف. لم تُختبر الواجهات بصريًا.

## 4. الاحتفاظ بخطط الترحيل التاريخي
- foundationBackfillPlanCleanup، root فقط، معاينة صفحات 20 خطة مر عليها سبعة أيام بعد انتهاء صلاحيتها (الصلاحية الأصلية 7 أيام). لا تنظيف آلي، تأكيد يدوي بسبب موثق وصلاحية معاينة عشر دقائق. بصمة المعاينة تغطي المؤسسة والوقت والمعرفات والبصمات؛ ليست توقيعًا ولا بديلًا للصلاحيات. كل حذف يعيد قراءة السجلات والتحقق من بصمتها وتاريخها وعدم وجود حجز سارٍ داخل معاملة واحدة؛ أي تغير يلغي الدفعة. تجاوز السجلات غير المطابقة في المعاينة، وإتاحة مؤشر الصفحة التالية. حذف بيانات الخطة فقط، دون نقاط أو إيصالات أو درجات أو أدلة أو سجلات التدقيق الأصلية؛ قد يضيع تقدم خطة غير مكتملة بعد انتهاء مدة الاحتفاظ. لا استعادة بعد حذف الخطة؛ لا حذف تلقائي أو حذف لأي سجل فعلي في حساب المستخدم.
- لا فهرس مركب جديد في هذه الدفعة؛ استعلامات جديدة بترتيب معرف الوثيقة/رقم المراجعة أو expiresAtMs مع معرف الوثيقة؛ تعتمد على إعدادات Firestore وفهارسه الافتراضية، لم يُختبر النشر الحي.

## 5. نتائج التحقق
1975 حالة Node ناجحة، 22 حالة جديدة مقابل 1953 في V6.178، 207 ملفات اختبار مستقلة على المصدر النهائي. 34 حالة مركزة (22 جديدة و12 سابقة). صفر فشل أو تخطٍ أو إلغاء. فحص صياغة 429 ملف CJS في backend/functions. فحص التغطية النصي لمسارات الاتصال ليس اختبار تشغيل Flutter. 9 حالات Dart جديدة في ثلاثة ملفات (4 سياق جلسة، 3 مراقبة منها حالتا Widget، 2 معاينة تنظيف) مكتوبة ولم تُنفذ.
لا تتوفر Flutter أو Dart أو Firebase CLI في البيئة. لم يتم تحليل Flutter أو تشغيل اختبارات Dart أو بناء APK أو تشغيل محاكي Firebase أو التحقق البصري الحقيقي؛ قد تظهر أخطاء SDK أو تحليل أو واجهات عند التشغيل. أداة التحقق على Windows: `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6179_WINDOWS.ps1 -BuildApk`. تحتاج جهازًا مجهزًا بإعدادات المشروع. لا ادعاء بجاهزية الإنتاج. لم يتحقق البند 19.

## 6. المتبقي الحقيقي
لم يتحقق حد 50 إضافة (29 فعلية)، رغم تحقق 80 تعديلًا. تحقق جزئي للبنود 15/16/18. لا تزال أتمتة الترحيل لكامل المؤسسة، التفويض لبقية عمليات الكتابة والسياسات، التوقيع الفعلي لملفات PDF، النسخ الاحتياطي الخارجي الكامل، التكامل الحي، والتحقق التشغيلي والبصري والتخصيص العام متبقية. هذه ليست شهادة قبول إنتاجي.

## الملفات المعدلة (80)
- `backend/functions/academy_report_delegation_callable.cjs`
- `backend/functions/academy_report_delegation_contract.cjs`
- `backend/functions/academy_report_delegation_store.cjs`
- `backend/functions/index.cjs`
- `lib/core/academy/academy_exam_desk_cloud.dart`
- `lib/core/academy/academy_learning_directory_client.dart`
- `lib/core/academy/academy_official_results_cloud.dart`
- `lib/core/academy/academy_recommendation_student_cloud.dart`
- `lib/core/academy/academy_recommendation_walk_cloud.dart`
- `lib/core/academy/academy_report_archive.dart`
- `lib/core/academy/academy_report_archive_difference.dart`
- `lib/core/academy/academy_verified_analytics_cloud.dart`
- `lib/core/academy/curriculum_workspace_sync.dart`
- `lib/core/academy/learning_hall_playback_cloud.dart`
- `lib/features/academy/academy_attendance_insights_screen.dart`
- `lib/features/academy/academy_attendance_screen.dart`
- `lib/features/academy/academy_calendar_connect_screen.dart`
- `lib/features/academy/academy_cloud_governance_screen.dart`
- `lib/features/academy/academy_cohort_completion_report_screen.dart`
- `lib/features/academy/academy_competencies_screen.dart`
- `lib/features/academy/academy_competency_assessment_screen.dart`
- `lib/features/academy/academy_competency_cohort_rate_screen.dart`
- `lib/features/academy/academy_competency_evidence_screen.dart`
- `lib/features/academy/academy_competency_history_screen.dart`
- `lib/features/academy/academy_completion_certificate_screen.dart`
- `lib/features/academy/academy_completion_review_queue_screen.dart`
- `lib/features/academy/academy_course_directory_screen.dart`
- `lib/features/academy/academy_course_progress_screen.dart`
- `lib/features/academy/academy_criterion_insights_screen.dart`
- `lib/features/academy/academy_cross_course_recommendation_screen.dart`
- `lib/features/academy/academy_daily_schedule_screen.dart`
- `lib/features/academy/academy_department_enterprise_screen.dart`
- `lib/features/academy/academy_learning_activity_screen.dart`
- `lib/features/academy/academy_learning_completion_screen.dart`
- `lib/features/academy/academy_learning_hall_assets_screen.dart`
- `lib/features/academy/academy_learning_hall_journal_screen.dart`
- `lib/features/academy/academy_lesson_assets_screen.dart`
- `lib/features/academy/academy_lesson_directory_screen.dart`
- `lib/features/academy/academy_lesson_studio_screen.dart`
- `lib/features/academy/academy_participation_wallet_screen.dart`
- `lib/features/academy/academy_practice_quizzes_screen.dart`
- `lib/features/academy/academy_prerequisites_screen.dart`
- `lib/features/academy/academy_program_admissions_screen.dart`
- `lib/features/academy/academy_recognition_screen.dart`
- `lib/features/academy/academy_training_assignments_screen.dart`
- `lib/features/academy/academy_unit_availability_screen.dart`
- `lib/features/academy/academy_unit_cohort_rate_screen.dart`
- `lib/features/academy/academy_unit_lesson_transfers_screen.dart`
- `lib/features/academy/academy_unit_proof_screen.dart`
- `lib/features/academy/academy_unit_report_screen.dart`
- `lib/features/academy/academy_units_management_screen.dart`
- `lib/features/academy/academy_week_control_screen.dart`
- `lib/features/academy/assistant/assistant_cloud_client.dart`
- `lib/features/academy/curriculum_import_center_screen.dart`
- `lib/features/academy/inbox/learning_inbox_client.dart`
- `lib/features/academy/learning_hall_community_screen.dart`
- `lib/features/academy/learning_hall_control_center_screen.dart`
- `lib/features/academy/learning_hall_insights_screen.dart`
- `lib/features/academy/learning_hall_student_rights_screen.dart`
- `lib/features/academy/lesson_video_panel.dart`
- `lib/features/academy/widgets/academy_wallet_self_audit_panel.dart`
- `lib/features/academy/widgets/academy_wallet_verification_panel.dart`
- `lib/features/administration/foundation_admin_screen.dart`
- `lib/features/administration/foundation_calendar_delivery_monitor_screen.dart`
- `lib/features/administration/foundation_enterprise_report_screen.dart`
- `lib/features/administration/foundation_identity_screen.dart`
- `lib/features/administration/foundation_incident_inbox_screen.dart`
- `lib/features/administration/foundation_incidents_screen.dart`
- `lib/features/administration/foundation_institution_admin_session.dart`
- `lib/features/administration/foundation_my_security_screen.dart`
- `lib/features/administration/foundation_operations_console.dart`
- `lib/features/administration/foundation_recognition_board_emergency_panel.dart`
- `lib/features/administration/foundation_recognition_catalog_screen.dart`
- `lib/features/administration/foundation_recognition_security_screen.dart`
- `lib/features/administration/foundation_report_archive_screen.dart`
- `lib/features/administration/foundation_report_delegation_screen.dart`
- `lib/features/administration/foundation_wallet_reconciliation_screen.dart`
- `lib/features/knowledge/knowledge_studio_screen.dart`
- `lib/features/labs/institution_lab_screen.dart`
- `pubspec.yaml`

## الملفات الجديدة (29)
- `backend/functions/academy_backfill_cleanup_callable.cjs`
- `backend/functions/academy_backfill_cleanup_contract.cjs`
- `backend/functions/academy_backfill_cleanup_service.cjs`
- `backend/functions/academy_backfill_cleanup_store.cjs`
- `backend/functions/academy_delegated_report_archive.cjs`
- `backend/functions/academy_operations_health_callable.cjs`
- `backend/functions/academy_operations_health_catalog.cjs`
- `backend/functions/academy_operations_health_service.cjs`
- `backend/functions/academy_report_delegation_directory.cjs`
- `backend/functions/academy_report_delegation_history.cjs`
- `backend/test/academy_backfill_cleanup.test.cjs`
- `backend/test/academy_delegated_report_archive.test.cjs`
- `backend/test/academy_operations_health.test.cjs`
- `backend/test/academy_report_delegation_registry.test.cjs`
- `backend/test/academy_session_client_coverage.test.cjs`
- `backend/test/helpers/administrative_registry_db.cjs`
- `lib/core/academy/academy_backfill_cleanup_preview.dart`
- `lib/core/academy/academy_operations_health.dart`
- `lib/core/security/session_bound_callable.dart`
- `lib/core/security/session_request_fence.dart`
- `lib/features/administration/foundation_backfill_cleanup_screen.dart`
- `lib/features/administration/foundation_operations_health_screen.dart`
- `lib/features/administration/foundation_report_delegation_directory_screen.dart`
- `lib/features/administration/foundation_report_delegation_history_screen.dart`
- `lib/features/administration/widgets/foundation_health_group_card.dart`
- `test/v6179_backfill_cleanup_preview_test.dart`
- `test/v6179_operations_health_test.dart`
- `test/v6179_session_fence_test.dart`
- `tools/VERIFY_V6179_WINDOWS.ps1`
