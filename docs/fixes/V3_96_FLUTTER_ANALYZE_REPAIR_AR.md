# أكاديمية الآفاق الذكية — V3.96 — إصلاح تقرير Flutter Analyze

## المصدر
الأساس: نسخة V3.95 المرفوعة في المحادثة. تم العمل مباشرة على **المشروع الأصلي** دون إعادة إنشاء Flutter project أو حذف أي من ملفاته، ودون تغيير بيانات المستخدم أو مفاتيح Hive.

## المشكلات التي عالجتها هذه النسخة

| الملف | نتيجة `flutter analyze` في V3.95 | العلاج |
|---|---|---|
| `lib/app/widgets/horizon_motion_list.dart` | `argument_type_not_assignable` | تحويل `EdgeInsetsGeometry?` إلى `EdgeInsets?` عبر `resolve(Directionality.of(context))` لعنصر `ReorderableListView` فقط. |
| الملف نفسه | `undefined_named_parameter` | إزالة `reverseTransitionDuration` غير المدعوم من `showGeneralDialog`؛ تبقى مدة الخروج الافتراضية مساوية لمدّة الانتقال. |
| الملف نفسه | `deprecated_member_use` | استخدام `onReorderItem` مع تكييف فهرس الوصول للحفاظ على واجهة `onReorder` القديمة التي تعتمد عليها الشاشات، بدل التسبب في انقلاب ترتيب البطاقات. |
| الملف نفسه | `unnecessary_import` | إزالة الاستيراد الزائد لـ `flutter/animation.dart`. |
| `lib/app/widgets/premium_stat_grid.dart` | `unused_import` | إزالة الاستيراد غير المستخدم فقط. |
| `lib/core/knowledge/knowledge_pdf.dart` | `undefined_method` | إزالة استدعاء `PdfTrueTypeFont.dispose` غير الموجود في Syncfusion. يظل `PdfDocument.dispose()` داخل `finally` مسؤولاً عن إغلاق المستند. |
| `lib/core/knowledge/knowledge_pdf.dart` و `knowledge_share.dart` | `unused_import` | حذف استيرادات غير مستخدمة فقط. |
| `lib/features/home/home_screen.dart` | `unused_import` | إزالة استيراد `home_overview.dart` غير المستخدم. |
| `lib/features/knowledge/knowledge_studio_screen.dart` | `return_of_invalid_type` | تحديث نوع سجل `get _summaryView` ليشمل `String? template` الذي تُرجعه `FolderViews.effective`. |
| الملف نفسه | `missing_identifier` / `expected_token` | حذف الفاصلة داخل بناء `if/else` بقائمة Slivers؛ لا يتغير تخطيط القائمة أو البطاقات. |
| `lib/features/library/library_studio_screen.dart` | `missing_identifier` / `expected_token` / `undefined_named_parameter` | حذف الفاصلة غير الصحيحة بين فرعي `?:` في معرض الرسوم. |
| `test/lab_workspace_widget_test.dart` | 14× `undefined_identifier CodeSolutions` | إضافة استيراد `core/labs/code_solutions.dart` بدل حذف الاختبارات. |
| `lib/features/knowledge/knowledge_editor_dialog.dart` | `onPopInvoked` deprecated | استخدام `onPopInvokedWithResult` مع نفس منطق حفظ المسودة. |
| `lib/features/labs/lab_workspace_screen.dart` | `RadioListTile` deprecated | نقل إدارة الاختيار إلى `RadioGroup<String>` مع الاحتفاظ بالاختيار الواحد. |

## نطاق محمي
- لا تغيير في مخططات قواعد البيانات، أسماء مفاتيح التخزين، أو سجل المستخدم.
- لا حذف للوظائف لمجرد إزالة أخطاء التحليل.
- لا إجراء `flutter create` أو `flutter clean` أو حذف مخزن متصفح/هاتف.
- لا تعديل للواجهات الأصلية خارج إصلاحات API المذكورة.

## الفحص المطلوب على جهاز المستخدم

```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test test/horizon_motion_list_test.dart
flutter test test/lab_workspace_widget_test.dart
flutter test
flutter build web --release
```

شغّل `flutter analyze` العادي إذا كنت تريد أيضًا رؤية تنبيهات API القديمة، وأرسل لي النتائج النصية.

## الحالة
فحوص المصدر المحلية والملفات البنيوية لا تعتبر بديلًا عن Flutter SDK. لا يوجد SDK في بيئة التعديل الحالية؛ لذلك **لم يتم إجراء تحليل Dart، أو اختبارات Widget، أو تشغيل Web/Android بالفعل**. تنبيهان معلوماتيان لم يُغيّرا لخطورة تعديل سلوكهما دون تجربة: `dart:html` في مصدر Web القديم و `WillPopScope` في شاشة الوسائط. لا أقول إنها صفر مشاكل إلى أن يثبت تشغيل `flutter analyze` بعد فك الحزمة.
