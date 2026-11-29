# مصفوفة فجوات القسم 03 — قاعة التعلم (V3.82.1)

**نوع المراجعة:** فحص بالملفات والاختبارات فقط. لم يُشغَّل Flutter، فكل صف "غير مثبت" حتى تشغيل الاختبارات.

| النظام | الكود | الاختبارات | الحالة والفجوة |
|---|---|---|---|
| 01 مشغل الفيديو | `video_player` في `pubspec.yaml`؛ `workspace/media_studio.dart`، `media_source_web.dart`، `media_source_stub.dart` | لا يوجد اختبار مخصص | **فجوة:** المشغل موجود في استوديو الوسائط، لكن لا توجد تجربة مشاهدة مرتبطة بالدرس نفسه ضمن قاعة التعلم، ولم يُثبت حفظ الموضع عند الإغلاق |
| 02 مشغل الصوت | `wav_audio_processor.dart` (معالجة WAV فقط، لا تشغيل) | `wav_audio_processor_test` | **فجوة حرجة:** لا يوجد مشغل صوت للمتعلم. لا توجد حزمة مشغل صوت في `pubspec.yaml`. إضافتها تحتاج قراراً منك لأنني لا أستطيع التحقق من تحميلها من pub.dev هنا |
| 03 قارئ PDF | `features/library/platform/pdf_view*.dart`، `academy/lesson_reading_screen.dart`، `core/content/book_file_importer.dart` | `pdf_reader_v380_widget_test`، `pdf_resume_v380_test`، `android_pdf_reader_v379_widget_test`، `book_file_importer_test` | موجود بالكود مع استئناف الموضع؛ يحتاج تشغيل الاختبارات |
| 04 العروض التفاعلية | `academy/lesson_presentation_screen.dart`، `core/academy/lesson_presentation.dart` | `lesson_presentation_v372_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 05 مرفقات الدروس | `academy/lesson_attachments_screen.dart`، `core/academy/lesson_attachments.dart` | `lesson_attachments_v374_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 06 تتبع المشاهدة | `core/academy/media_viewing_history.dart`، `academy/media_viewing_history_screen.dart` | `media_viewing_history_v378_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 07 الملاحظات الجانبية | `academy/lesson_reading_screen.dart` (دورة حياة الملاحظات) | `lesson_notes_lifecycle_v376_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 08 التعلم دون اتصال | `core/academy/offline_study_packs.dart`، `academy/offline_study_screen.dart` | `offline_study_packs_v377_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |

## القرار المطلوب منك
- **مشغل الصوت (02):** أحتاج أن تحدد هل نضيف حزمة مشغل صوت (مثل `just_audio`)، وأن تتحقق أنت من تحميلها، لأن pub.dev غير متاح هنا.

## ملاحظات
- الوسائط لا تُنسخ إلى التخزين، وهذا متوافق مع المواصفة.
- حفظ موضع الفيديو يحتاج تحققاً من أنه مربوط بسجل التقدم وليس فقط بالذاكرة المؤقتة.
