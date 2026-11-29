# مصفوفة فجوات القسم 01 — الرئيسية (V3.82.1)

**الحالة:** كل الصفوف "غير مثبت". الملفات والاختبارات موجودة في المصدر، لكنها لم تُترجم ولم تُشغَّل لأن Flutter SDK غير متاح في بيئة التنفيذ. لا يُنقل أي نظام إلى ACCEPTED قبل تشغيل `flutter analyze` و`flutter test` وسيناريوهات الجهاز.

| النظام | الكود الموجود | الاختبارات الموجودة (ملفات فقط) | ما يشترطه التوصيف ولا يغطيه دليل حالي |
|---|---|---|---|
| 01 لوحة الطالب | `core/home/home_hub.dart`, `core/learning/home_overview.dart`, `features/home/learner_dashboard_screen.dart` (يستمع لـ`revision`) | `home_overview_test`, `home_hub_test`, `home_phase01_layout_test`، **جديد:** `learner_dashboard_live_update_test` | **أُغلقت الفجوة البرمجية:** اختبار Widget يثبت تحديث العدادات بعد إكمال مهمة دون إعادة فتح الشاشة. متبقٍ تشغيله |
| 02 مؤشرات الأداء | `core/home/home_metric_evidence.dart`, `core/home/home_metrics_trends.dart` | `home_phase01_metrics_test`, `home_metrics_trends_phase01_test` | **الكود يطابق المواصفة:** لكل مؤشر مصدر ومعادلة ووصف، والتقييم الذاتي مُعلَّم، والمؤشر غير المتاح لا يظهر صفراً. المتبقي: تشغيل الاختبارات الموجودة |
| 03 متابعة التقدم | `core/learning/lesson_progress.dart`, `core/learning/unified_progress.dart` (دالة `lessonCounts`), `features/workspace/unified_progress_screen.dart` | `unified_progress_test` (3 حالات جديدة للحالات والتكرار والبيانات التالفة), `lesson_progress_test` | **أُغلقت الفجوة البرمجية:** الملخص يعد حالات الدروس من مصدر `LessonProgress` ويستبعد المكرر والتالف. متبقٍ: عرض العدادات في الواجهة كبطاقة، وهو لم يُضف بعد |
| 04 خطة اليوم | `core/home/home_hub.dart` (`tasksForDay`, `dailyStats`), `core/learning/study_plan.dart`, `core/home/home_plan_coordinator.dart`, `core/learning/plan_session_sync.dart` | `home_hub_test`، `study_plan_test`، `home_plan_calendar_sync_test`، `home_plan_coordinator_test`، `local_store_cas_test` (Hive حقيقي) | الكود موجود ومطابق للمواصفة؛ CAS الحقيقي مختبر. المتبقي تشغيل هذه الاختبارات وتكامل المنسق على جهاز |
| 05 المهام العاجلة | `core/home/home_hub.dart` (`urgent`, `validDate`), `core/home/home_recovery.dart` | `home_task_actions_phase01_test` | **تمت المراجعة:** التواريخ تُقبل بصيغة YYYY-MM-DD حقيقية فقط، والمنجزة مستبعدة، والترتيب حسب التاريخ. يبقى تشغيل الاختبارات |
| 06 آخر نشاط | `core/home/home_hub.dart` (`activity`)، `core/home/home_event_log.dart` | `dashboard_activity_test`, `home_activity_reference_phase01_test` | **تمت المراجعة:** ترتيب تنازلي بالوقت، حد `limit`، تجاهل الطوابع غير الصالحة، ووسم التقييم الذاتي كتذكر ذاتي. يبقى تشغيل الاختبارات |
| 07 توصيات التعلم | `core/home/home_hub.dart` (`recommendations`)، `core/learning/lesson_review_recommendations.dart` | `home_recommendation_controls_phase01_test`, `home_hub_test` | **فجوة مكتشفة:** `HomeHub.recommendations` لا تستدعيها الشاشة إطلاقاً (تُستخدم في الاختبار فقط)؛ بطاقة التوصيات في الرئيسية تعتمد `LessonReviewRecommendations`. وعتبة المادة الضعيفة وُحّدت على 60% مع `UnifiedProgress` (اختبار حدّي جديد). الدالة لا تزال غير موصولة بالشاشة، والقرار المفتوح: توصيلها أو حذفها |
| 08 اختصارات مخصصة | `core/home/home_layout.dart` (`setVisible`, `reorder`, `normalizeSavedLayouts`), `core/home/home_layout_service.dart` | `home_layout_v357_test`, `home_named_layouts_v357_test` | **تمت المراجعة:** الإخفاء والترتيب والتخطيطات المسماة مع تطبيع الإدخال، وحفظ بمقارنة النسخة (`compareAndSet`). يبقى تشغيل الاختبارات والتحقق من الأجهزة الصغيرة |

## ملاحظات عامة
- **الصلاحيات الخادمية:** لا يوجد تفويض خادمي للمؤسسات ضمن هذا القسم؛ تبقى هذه الشاشات محلية ولا تُعد متعددة المستخدمين.
- **الواجهات:** RTL والوصول (قارئ الشاشة، تكبير النص، Reduce Motion) تحتاج اختبار Widget لكل شاشة؛ لم يُنفَّذ أي منها في هذه الجلسة.
- **أولوية الإغلاق:** صف 01 (الحي للوحة) وصف 04 (CAS الحقيقي) هما أعلى المخاطر.
