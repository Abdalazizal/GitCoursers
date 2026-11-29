# مصفوفة فجوات القسم 02 — الأكاديمية (V3.82.1)

**نوع المراجعة:** فحص بالملفات والاختبارات فقط (وجود الكود وتسميته وتغطيته باختبارات). لم أقرأ كل ملف قراءة عميقة، ولم يُشغَّل Flutter، فكل صف "غير مثبت" حتى تشغيل الاختبارات.

**الهيكل المعتمد في الكود** (`core/academy/academy_curriculum.dart`): المجال ← التخصص ← المسار ← البرنامج ← الدورة ← الوحدة ← الأسبوع (اختياري) ← الدرس ← المهارة. الأسبوع اختياري، والدرس قد يتبع وحدة مباشرة.

| النظام | الكود | الاختبارات | الحالة |
|---|---|---|---|
| 01 المجالات | مستوى `field` في `academy_curriculum.dart` ومحرر `curriculum_studio_screen.dart` | `academy_curriculum_test`، `academy_brand_v368_widget_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 02 الأقسام التعليمية | مستوى `discipline` | `academy_curriculum_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 03 المسارات | مستوى `track` و`curriculum_learning_path.dart`، وشاشة `curriculum_learning_path_screen.dart` | `curriculum_learning_path_v374_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 04 البرامج | مستوى `program` | `academy_curriculum_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 05 الدورات | مستوى `course` | `academy_curriculum_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 06 الوحدات | مستوى `unit` | `academy_curriculum_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 07 الأسابيع | مستوى `week` (اختياري) | `optional_curriculum_weeks_v373_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 08 الدروس | `lesson_reading.dart`، `lesson_presentation.dart`، `lesson_attachments.dart`، وشاشاتها، و`curriculum_quality.dart` | `academy_lesson_progress_test`، `academy_reading_revisions_test`، `curriculum_quality_v373_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 09 المهارات | `curriculum_skill_evidence.dart` | `curriculum_skill_evidence_v375_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 10 المتطلبات السابقة | قواعد المتطلبات في منهج الأرشفة والمراجعة | `curriculum_archive_prerequisites_v376_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 11 استيراد المناهج | `academy_curriculum.dart` (`readBundle`, `previewMerge`, `merge`)، و`curriculum_revisions.dart` (`restore`) | `curriculum_import_preview_v372_test`، `curriculum_restore_guard_v382_test`، `curriculum_publication_v374_test` | موجود بالكود؛ معاينة الدمج والاستعادة مغطّاة باختبارات، يحتاج التشغيل |

## ملاحظات
- الاستيراد يعرض معاينة قبل الدمج، والاستعادة محمية بفحص متعلق بالبيانات المعتمدة (`curriculum_restore_guard_v382`).
- النشر والتحرير والإصدارات موجودة (`curriculum_publication`، `curriculum_revisions`)، لكن لم أتحقق بعد من أن كل زر في المحرر يعمل فعلياً.
- لم أتحقق من أن قيود الهرمية تُفرض في الخدمة وليس في الواجهة فقط؛ هذا يحتاج قراءة عميقة لملفات المنهج.
- القسم لا يحتوي خدمة خادمية؛ هو محلي بالكامل.
