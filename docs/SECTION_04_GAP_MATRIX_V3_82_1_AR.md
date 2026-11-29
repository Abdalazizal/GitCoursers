# مصفوفة فجوات القسم 04 — استوديو الملخصات (V3.82.1)

**نوع الحالة:** الكود والربط موجودان، ولم يُشغَّل Flutter، فكل صف "غير مثبت" حتى تشغيل الاختبارات.

| النظام | الكود | الاختبارات | الحالة والفجوة |
|---|---|---|---|
| 01 ملخصاتي | `core/knowledge/knowledge_studio.dart` (`create`, `revise`, `restore`)، `features/knowledge/knowledge_studio_screen.dart` | `knowledge_studio_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 02 المحرر الغني | `features/knowledge/knowledge_editor_dialog.dart`، `core/knowledge/knowledge_editor_drafts.dart` | `knowledge_editor_drafts_v381_test` | موجود؛ يحتاج التحقق من تنسيق النص الغني على جهاز |
| 03 القوالب | `core/knowledge/knowledge_templates.dart` | `knowledge_templates_v373_test`، `knowledge_templates_backup_v373_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 04 مقتطفات الأكواد | `core/knowledge/code_snippets.dart` | `code_snippets_v373_test` | **تصحيح:** الاختبار موجود (كان سجلي السابق خاطئاً). يحتاج تشغيله |
| 05 الوسوم | `knowledge_studio.dart` (`cleanTags`)، والمحرر | `knowledge_studio_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 06 المجلدات | حقل المجلد في `knowledge_studio.dart` و`knowledge_editor_drafts.dart` | `knowledge_studio_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 07 البحث | `knowledge_studio.dart` (`search`) | `knowledge_studio_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 08 المشاركة | نسخ إلى الحافظة (زر "نسخ") | لا يوجد | **جزئي:** المشاركة مع الآخرين غير منفذة. تحتاج حزمة مشاركة أو خادماً ومنح صلاحيات، وهذا قرار منك |
| 09 الإصدارات | `knowledge_studio.dart` (`revise`, `restore`) | `knowledge_studio_test` | موجود بالكود؛ يحتاج تشغيل الاختبارات |
| 10 التصدير | `exportDocument`, `exportJson`, `readJson`, `previewImport`، وزر "حفظ كملف Markdown" الجديد عبر `FilePicker.platform.saveFile` | `knowledge_safe_import_v372_test` | **أُغلقت الفجوة:** حفظ ملف Markdown بنفس نمط حفظ الملفات في استوديو الوسائط. لم يُضف JSON كملف بعد، ويُضاف بالطريقة نفسها عند الطلب |

## ما يبقى في القسم 04
1. قرار المشاركة (08): نافذة النظام تحتاج `share_plus`، أو الاكتفاء بالنسخ حالياً.
2. اختبار حفظ الملف (زر Markdown) على جهاز، لأن نافذة الحفظ لا تُختبر في بيئة بلا واجهة.
3. تشغيل كل الاختبارات المذكورة.
