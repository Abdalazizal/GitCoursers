# تقرير التنفيذ V6.171 — 6.171.0+377

## 1. حجم التنفيذ ومصدره
المصدر SHCA_V6170.zip. تمت إضافة 59 ملفًا برمجيًا واختباريًا حقيقيًا (22 ملف خادم، 20 ملف Dart للواجهات والنماذج والخدمات، 13 ملف اختبار Node وأداة محاكاة، 4 ملفات اختبار Flutter). تعديل 71 ملفًا قائمًا (62 ملف خادم، 4 ملفات Dart، ملفا اختبار/محاكاة، قواعد Firestore وفهارسها وملف الإصدار). لا حذف لأي ملف سابق. وبذلك تحقق الحد المطلوب 50 إضافة و70 تعديلًا. ليست جميع التعديلات وظائف مستقلة: 50 ملفًا من التعديلات تتعلق بتطبيق حارس تحقق موحد للجلسة الحية على الخدمات القديمة، مع إبقاء صلاحيات المجال والمعاملات الأصلية. ستة ملفات إضافية للتسليم والتوثيق غير محسوبة في الهدف. حفظ نسخ الملفات المستبدلة داخل الحزمة وبيان بصمات SHA-256. الملفات الأصلية المطابقة 5053.

## 2. خطة المتابعة والنتائج المحفوظة
- `academySavedRecommendations`: get/state/clear. تُحفظ التوصيات مع مؤشر تقدم الجولة داخل معاملة Firestore واحدة، بما فيها خطوات العامل الخلفي. يتلقى العميل بيانات محفوظة بعد انقطاع الرد أو إعادة فتح الشاشة، بدل فقدان نتيجة الخطوة. لكل طالب وثيقة خاصة داخل مؤسسته؛ لكل جولة لقطة واحدة، وتستبدل عند بدء جولة جديدة بعد موافقة المستخدم. يبدأ حفظ الجولة السابقة (V6.170) من الخطوة التالية؛ لا يمكن استرجاع توصيات الخطوات الماضية المفقودة.
- يحتفظ النظام بأول 200 توصية فريدة وفق سياق الدورة والشعبة والدرس، مع تحديث المكرر والحفاظ على حالة المتابعة الشخصية. ترتيب المرتجع أولًا ثم المتبقي ثم المفتاح. عداد omitted يسجل مرات إغفال توصيات إضافية عند بلوغ السعة، وليس عددًا فريدًا للتوصيات المستبعدة ولا ترتيبًا عالميًا شاملًا. تُحفظ عناوين الدورات والدروس بعد ضبط طولها حتى 240 حرفًا، ومعرفات السياق والعدادات ووقت الرصد، لا إجابات أو محتوى الدرس. ليست لقطة حية؛ قد تبقى بيانات الرصد السابقة إلى انتهاء مدة الاحتفاظ بعد تغير التسجيل، مع ضرورة بقاء الطالب عضوًا حيًا بالمؤسسة. لا تمنح اللقطة صلاحية الوصول الحالية إلى دورة أو درس. لا يقرأها المدير من واجهة التقارير.
- حالات شخصية: open/later/done/ignored، وتصفية وعدادات مستقلة. لا تغير إنجاز الدرس ولا نتائج الاختبارات ولا الحضور أو النقاط. تغييرات الحالة تراجع الإصدار لمنع التعارض، ولا تعيد كتابة المؤشر التعليمي. حذف اللقطة يدويًا بعد انتهاء الجولة أو إلغائها (المنتهية زمنيًا تُخفى من العرض وتنتظر التنظيف). CAS وبصمة SHA-256 للتحقق من بنية السجل؛ ليست توقيعًا رقميًا. لا سجل دائم لعدة جولات.

## 3. سياسة التوصيات والحصة اليومية المؤسسية
- `foundationRecommendationPolicy`: get/save. سياسة مستقلة لكل مؤسسة، تفعيل المسح وتعطيله، حصة بدء جولات من 1 إلى 10 يوميًا (افتراضي 3)، مدة حفظ من 1 إلى 30 يومًا (افتراضي 7)، السماح بالتشغيل الخلفي (افتراضي غير مفعل). السبب ورقم المراجعة وتدقيق قبل/بعد، مع رفض استبدال مراجعة أحدث. يُراجع الإيقاف قبل قراءة الدليل وأثناء المعاملة. لا يمنع إلغاء الجولة السليمة أو قراءة اللقطة السابقة عند توقف المسح. تغيير مدة الاحتفاظ يطبق على اللقطات الجديدة فقط؛ لا يختصر مدة اللقطات الموجودة.
- حصة مستقلة لكل حساب/مؤسسة وفق يوم UTC، لا تصفر عند إعادة الجولة أو إلغائها. حجز الحصة وإنشاء الجولة واللقطة وإبطال الموافقة الآلية السابقة داخل معاملة واحدة. الحصة محدودة بعدد مرات البدء وليس بعدد جميع القراءات؛ لا ترحيل للحصص قبل V6.171. سقف الجولة السابق 5000 خطوة و24 ساعة كما كان. يجب مراجعة تكلفة Firestore على بيانات حقيقية.

## 4. التشغيل الخلفي ومراقبة المهام
- `academyRecommendationAutomation`: get/enable/pause. اختيار صريح للطالب لكل جولة، بعد سماح المؤسسة. حفظ سياق الجلسة والهوية ورقم مراجعة سياسة المؤسسة (دون تخزين ID token أو refresh token). الإيقاف/إلغاء الجولة/بدء جولة بديلة يوقف الضابط القديم؛ تشغيل الخلفية لا يغير الدرجات ولا يعتمد أي إجراء إداري. تغير سياسة المؤسسة يبطل موافقة التشغيل القديمة عند التحقق التالي؛ لا يعيد العامل تفعيلها تلقائيًا. إذا بقي الضابط مسجلًا مفعّلًا إلى أن يُراجع، يجب إيقافه أو انتظار تحديثه قبل منح موافقة جديدة.
- `academyRecommendationWorker`: كل 5 دقائق، حتى 3 سجلات مستحقة في الدورة، خطوة واحدة لكل مهمة. إعادة المحاولة بعد 15 دقيقة عند خطأ، والإيقاف بعد 3 إخفاقات متتالية، وحفظ المؤشر لتجاوز السجلات غير السليمة. قبل القراءة وبعدها إعادة التحقق من الحساب، الصلاحيات، الجلسة، المؤسسة، وسريان المهمة. تحديث الضابط واللقطة ومؤشر الجولة ذريًا. CAS يمنع تثبيت الخطوة نفسها مرتين، لكن الطلبات المتزامنة قد تكرر تكلفة الاستعلام قبل رفضها. فقد الأهلية يوقف التشغيل. لا ضمان لاستكمال الجولة في 24 ساعة؛ حتى في عدم الازدحام لا يمكن للعامل بخطوة كل 5 دقائق استهلاك سقف 5000 خطوة. لا يُشترط فتح التطبيق بعد تفعيل العامل على خادم منشور؛ لم يُنشر أو يُختبر Cloud Scheduler فعليًا.
- `foundationRecommendationStatus`: عدادات المؤسسة (اللقطات المسجلة، المنتهية، الضوابط المفعلة، الجولات المسجلة بحالة المسح والانتهاء)، وحالة آخر دورة للعامل على مستوى المنصة، بدون هويات الطلاب أو تفاصيل التوصيات. الاستعلامات مستقلة وليست لقطة ذرية. حالات السجلات قد تتأخر عن الحالة الفعلية، والأعداد المتعذرة null لا صفرًا.
- `academyRecommendationCleanup` كل ساعة، حتى 100 لقطة منتهية في الدفعة. `foundationCleanupRecommendations` تنظيف يدوي للمؤسسة مع تسجيل بداية الطلب ونتيجته وسببه في سجل التدقيق. إعادة فحص تاريخ الانتهاء داخل كل معاملة تمنع حذف بديل حديث. لا حذف للجولات أو الحصص أو الضوابط أو الدرجات. سجل بدء العملية والنتيجة ليس معاملة واحدة مع كل عمليات الحذف؛ قد يظل سجل البدء وحده عند الانقطاع. قد تعيق السجلات التالفة المتراكمة تنظيف بقية السجلات، وتحتاج مراجعة. لا مسح فوري لكل البيانات الشخصية عند نقل الطالب أو تعطيله؛ يمنع العرض بغير الهوية المصرح بها ويجري الحذف حسب انتهاء مدة اللقطة.
- قواعد وصول مباشر ممنوع للمجموعات academy_recommendation_policy/quota/saved/auto وacademy_recommendation_worker_control، وفهرس group للتشغيل والتنظيف، وتعطيل فهرسة مصفوفة النتائج لتقليل التكلفة. يجب نشر الفهارس والقواعد قبل التفعيل.

## 5. ترقية الأمن عبر خدمات الأكاديمية السابقة
- إضافة academy_institution_live_session: تحقق من حالة Firebase Auth الحالية، عدم تعطيل الحساب، مطابقة UID والدور والمؤسسة وادعاء البريد المؤكد، وعدم إلغاء الجلسة مقارنة بـ tokensValidAfterTime. لا استبدال لتحقق المجال من القبول أو الصلاحية أو الأدلة أو المنح. في 41 ملفًا من 50 أمكن استخدام الحساب المقروء أصلًا (33 تستعمل assertTrustedIdentity و8 تتحقق محليًا)، وفي 9 ملفات تحتاج نقطة الدخول إلى قراءة هوية إضافية. الاختبار يثبت سلوك الحارس وأنه لا يكرر القراءة في عينات التدريب والوحدات وسير العمل والأصول، وليس اختبار كل نقطة دخول حيّة. قد يضيف التحقق تكلفة وتأخيرًا؛ Firebase Auth قد يتعذر مؤقتًا ويؤدي إلى رفض آمن. يتطلب المستخدم جلسة حديثة عند إبطال الجلسات. لا يمكن جعل التحقق من Auth ومعاملة Firestore ذرية معًا.
- 50 ملفًا من نقاط دخول خدمات المناهج والاستيراد وOCR والجدول والحضور والإدارة والنتائج والوحدات والأصول والكفاءات والمتطلبات والتدريب والاختبارات وقاعة التعلم بما فيها الأذونات والتشغيل والاحتفاظ والمناقشات والتكاملات والتقويم. أُبقي App Check ودور المستخدم والمعاملات الأصلية. في الخدمات المحدثة الأخرى (محفظة الإنجازات والشارات والإفادات والدليل والتوصيات) توحيد فحص الجلسة وتقليل قراءات الهوية المتكررة حيث أمكن. لم يتم تغيير أدوار المستخدمين أو بياناتهم.
- الحارس العام academy_foundation_live_auth: رفض وقت مصادقة غير صحيح أو غير موجب، رفض تغير مؤسسة الحساب غير الجذري وسحب التحقق من البريد. صلاحية مدير المنصة الجذري تبقى عبر المؤسسات وفق تصميم النظام (بعض سجلات التشغيل تحفظ جلسة الجذر دون مؤسسة). تشديد التحقق من وقت المصادقة في سجلات جدولة التقارير وطلبات الحذف النهائي.
- ربط طلب OAuth للتقويم بجلسة صاحب الطلب والتحقق قبل تبادل رمز المزود وقبل الحفظ؛ طلبات التفويض المعلقة القديمة التي لا تحمل سياق الجلسة تتطلب إعادة التفويض بعد التحديث. لا اختبار اتصال Google أو Microsoft فعلي؛ لا تعد هذه التعديلات حماية من كل مخاطر OAuth.

## 6. الواجهات والتصميم
- شاشة خطة المتابعة المحفوظة مع التصفية، حالات المتابعة، عدادات الحصة، وقت الاحتفاظ، حذف اللقطة والتأكيد. شاشة التحكم بالتشغيل الخلفي مع التحميل والتفعيل الصريح والإيقاف. شاشة حوكمة التوصيات في مركز العمليات، تحرير الحصة والاحتفاظ وتفعيل المسح والتشغيل وعرض مؤشرات العامل والتنظيف. تحديث شاشة المسح السابقة وروابطها، إبقاء آلية العرض المؤقتة للمقارنة. حراس الحساب في الشاشات الجديدة، ونماذج تحقق الاستجابة، ومكونات مستقلة. استخدام هوية البرنامج السابقة والثيم الثلجي المحلي للإدارة. لا إعادة تصميم شامل لكل الشاشات، ولم يتم اختبار بصري أو بناء Flutter.

## 7. التحقق الفعلي
- 1836 اختبار Node ناجحًا، 34 حالة جديدة مقارنة بـ1802، 83 اختبارًا مركزًا، صفر فشل وصفر تخطٍ. فحص صياغة 365 ملف خادم CJS. اختبارات معاملات وهمية متسلسلة، بما فيها rollback، CAS، الحصص والسياسة والاحتفاظ، السعة، إبطال الموافقة، تشغيل العامل وتجاوز السجلات غير السليمة، اختبار الحارس على صادرات فعلية لأربع وحدات باستخدام SDK وهمي، وفحص نصي للتغطية في 50 ملفًا. ليست هذه Firebase Emulator أو اختبار حمل/اختبار اختراق/نشر أو ضمان التزامن الإنتاجي.
- 6 حالات اختبار Dart جديدة في 4 ملفات، لم تُشغّل؛ Flutter وDart وFirebase CLI غير متوفرة. لا APK. يجب تشغيل flutter pub get / flutter analyze / flutter test، ونشر القواعد والفهارس والوظائف في مشروع مرحلي وإجراء اختبارات الأمان والتزامن والحمل والأداء قبل الإنتاج. قد توجد أخطاء بناء Flutter غير مكتشفة. لا تمثيل بأن جميع المراحل مكتملة.
- التحقق من ZIP يتضمن جميع الملفات السابقة، مع حفظ النسخ الأصلية لكل ملف متغير. التحديث المصغر مخصص للمصدر المطابق بالضبط، ويتحقق من بصمات المدخلات والمخرجات. لا يستبدل الأرشيف الأصلي.

## 8. المتبقي
الترحيل التاريخي الآلي لكامل المؤسسات، منح الإنجازات للمحافظ الكبيرة، المصمم الحر للشارات، QR والتوقيع المؤسسي وبوابة التحقق، التكامل الفعلي مع مزود AI، Push والبريد، التفويض المؤسسي المتقدم وفصل جميع السياسات، النسخ الخارجي الكامل، مراقبة خوادم فعلية والنشر، التصميم الثلجي الشامل، اختبارات Flutter وFirebase والحمل والأمان. التوصيات: أرشيف متعدد الجولات، ترتيب عالمي فوق 200 عنصر، سياسة مستقلة لمسح الجولات المنتهية والضوابط والحصص، وتوسيع الإنتاجية وقياس التكلفة. تحسين مراقبة التنظيف للسجلات التالفة. لا توجد دعوى لاكتمال الإنتاج.

## 9. قائمة الملفات القائمة المعدلة (71)
- `backend/functions/academy_attendance.cjs`
- `backend/functions/academy_attendance_insights.cjs`
- `backend/functions/academy_calendar_connect.cjs`
- `backend/functions/academy_calendar_push.cjs`
- `backend/functions/academy_competencies.cjs`
- `backend/functions/academy_completion_certificate_callable.cjs`
- `backend/functions/academy_course_progress.cjs`
- `backend/functions/academy_cross_course_recommendation_callable.cjs`
- `backend/functions/academy_curriculum_import.cjs`
- `backend/functions/academy_curriculum_ocr.cjs`
- `backend/functions/academy_curriculum_ocr_batch.cjs`
- `backend/functions/academy_curriculum_storage.cjs`
- `backend/functions/academy_curriculum_workspace.cjs`
- `backend/functions/academy_daily_schedule.cjs`
- `backend/functions/academy_department_backup.cjs`
- `backend/functions/academy_department_enterprise.cjs`
- `backend/functions/academy_discovery_callable.cjs`
- `backend/functions/academy_exam_desk.cjs`
- `backend/functions/academy_exam_directory_callable.cjs`
- `backend/functions/academy_exam_question_bank_callable.cjs`
- `backend/functions/academy_examinations.cjs`
- `backend/functions/academy_external_provenance.cjs`
- `backend/functions/academy_external_sync.cjs`
- `backend/functions/academy_foundation_live_auth.cjs`
- `backend/functions/academy_imported_evidence_correction.cjs`
- `backend/functions/academy_internal_results.cjs`
- `backend/functions/academy_learning_activity.cjs`
- `backend/functions/academy_learning_hall_assistant.cjs`
- `backend/functions/academy_learning_hall_cohort_analytics.cjs`
- `backend/functions/academy_learning_hall_discussion.cjs`
- `backend/functions/academy_learning_hall_insights.cjs`
- `backend/functions/academy_learning_hall_journal.cjs`
- `backend/functions/academy_learning_hall_offline_entitlement_callable.cjs`
- `backend/functions/academy_learning_hall_playback.cjs`
- `backend/functions/academy_learning_hall_policy.cjs`
- `backend/functions/academy_learning_hall_retention_callable.cjs`
- `backend/functions/academy_learning_hall_sessions.cjs`
- `backend/functions/academy_learning_inbox.cjs`
- `backend/functions/academy_lesson_assets.cjs`
- `backend/functions/academy_lesson_completion.cjs`
- `backend/functions/academy_lesson_studio.cjs`
- `backend/functions/academy_participation_wallet_callable.cjs`
- `backend/functions/academy_practice_quizzes.cjs`
- `backend/functions/academy_prerequisites.cjs`
- `backend/functions/academy_program_admissions.cjs`
- `backend/functions/academy_recognition_catalog_callable.cjs`
- `backend/functions/academy_recommendation_walk_callable.cjs`
- `backend/functions/academy_recommendation_walk_service.cjs`
- `backend/functions/academy_recommendation_walk_store.cjs`
- `backend/functions/academy_report_schedule_contract.cjs`
- `backend/functions/academy_report_trash_contract.cjs`
- `backend/functions/academy_training_assignments.cjs`
- `backend/functions/academy_training_reminders.cjs`
- `backend/functions/academy_unit_availability.cjs`
- `backend/functions/academy_unit_batch_proof.cjs`
- `backend/functions/academy_unit_lesson_moves.cjs`
- `backend/functions/academy_unit_secure_assets_callable.cjs`
- `backend/functions/academy_units.cjs`
- `backend/functions/academy_verified_analytics.cjs`
- `backend/functions/academy_week_control.cjs`
- `backend/functions/academy_workflow.cjs`
- `backend/functions/index.cjs`
- `backend/test/academy_foundation_v702.test.cjs`
- `backend/test/helpers/report_schedule_fixture.cjs`
- `firestore.indexes.json`
- `firestore.rules`
- `lib/features/academy/academy_recommendation_walk_screen.dart`
- `lib/features/academy/widgets/academy_recommendation_walk_buffer_panel.dart`
- `lib/features/academy/widgets/academy_recommendation_walk_controls.dart`
- `lib/features/administration/foundation_operations_console.dart`
- `pubspec.yaml`

## 10. ملفات التطوير الجديدة (59)
- `backend/functions/academy_institution_live_session.cjs`
- `backend/functions/academy_recommendation_admin_status.cjs`
- `backend/functions/academy_recommendation_auto_callable.cjs`
- `backend/functions/academy_recommendation_auto_contract.cjs`
- `backend/functions/academy_recommendation_auto_monitor.cjs`
- `backend/functions/academy_recommendation_auto_record.cjs`
- `backend/functions/academy_recommendation_auto_service.cjs`
- `backend/functions/academy_recommendation_auto_step.cjs`
- `backend/functions/academy_recommendation_auto_store.cjs`
- `backend/functions/academy_recommendation_auto_worker.cjs`
- `backend/functions/academy_recommendation_cleanup.cjs`
- `backend/functions/academy_recommendation_identity.cjs`
- `backend/functions/academy_recommendation_policy_contract.cjs`
- `backend/functions/academy_recommendation_policy_service.cjs`
- `backend/functions/academy_recommendation_policy_store.cjs`
- `backend/functions/academy_recommendation_quota.cjs`
- `backend/functions/academy_recommendation_saved_callable.cjs`
- `backend/functions/academy_recommendation_saved_contract.cjs`
- `backend/functions/academy_recommendation_saved_items.cjs`
- `backend/functions/academy_recommendation_saved_record.cjs`
- `backend/functions/academy_recommendation_saved_service.cjs`
- `backend/functions/academy_recommendation_saved_store.cjs`
- `backend/test/academy_institution_live_session.test.cjs`
- `backend/test/academy_legacy_callable_session.test.cjs`
- `backend/test/academy_legacy_session_coverage.test.cjs`
- `backend/test/academy_recommendation_admin_status.test.cjs`
- `backend/test/academy_recommendation_auto_control.test.cjs`
- `backend/test/academy_recommendation_auto_monitor.test.cjs`
- `backend/test/academy_recommendation_auto_step.test.cjs`
- `backend/test/academy_recommendation_cleanup.test.cjs`
- `backend/test/academy_recommendation_deployment.test.cjs`
- `backend/test/academy_recommendation_policy_quota.test.cjs`
- `backend/test/academy_recommendation_saved_record.test.cjs`
- `backend/test/academy_recommendation_saved_service.test.cjs`
- `backend/test/helpers/recommendation_v6171_fixture.cjs`
- `lib/core/academy/academy_recommendation_admin_status.dart`
- `lib/core/academy/academy_recommendation_automation.dart`
- `lib/core/academy/academy_recommendation_automation_cloud.dart`
- `lib/core/academy/academy_recommendation_policy.dart`
- `lib/core/academy/academy_recommendation_quota.dart`
- `lib/core/academy/academy_recommendation_student_cloud.dart`
- `lib/core/academy/academy_saved_recommendation_cloud.dart`
- `lib/core/academy/academy_saved_recommendation_item.dart`
- `lib/core/academy/academy_saved_recommendation_response.dart`
- `lib/core/academy/academy_saved_recommendation_snapshot.dart`
- `lib/features/academy/academy_recommendation_automation_screen.dart`
- `lib/features/academy/academy_recommendation_session.dart`
- `lib/features/academy/academy_saved_recommendations_screen.dart`
- `lib/features/academy/widgets/academy_recommendation_automation_panel.dart`
- `lib/features/academy/widgets/academy_recommendation_quota_panel.dart`
- `lib/features/academy/widgets/academy_saved_recommendation_card.dart`
- `lib/features/academy/widgets/academy_saved_recommendation_filter.dart`
- `lib/features/administration/foundation_recommendation_control_screen.dart`
- `lib/features/administration/widgets/foundation_recommendation_policy_editor.dart`
- `lib/features/administration/widgets/foundation_recommendation_status_panel.dart`
- `test/v6171_recommendation_admin_test.dart`
- `test/v6171_recommendation_automation_test.dart`
- `test/v6171_recommendation_policy_test.dart`
- `test/v6171_saved_recommendation_test.dart`
