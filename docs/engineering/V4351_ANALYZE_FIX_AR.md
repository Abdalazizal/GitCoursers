# V4.35.1 — إصلاح أخطاء flutter analyze الواردة من المستخدم

الأساس: V4.35 الأصلي. الإصلاحات محددة النطاق ولا تغيّر التخزين أو الواجهات الوظيفية.

| الموقع | المشكلة | المعالجة |
|---|---|---|
| `lib/app/appearance.dart:470` | `dropdownButtonTheme` و `DropdownButtonThemeData` غير معرفين | حذف الإعداد غير المدعوم؛ يحتفظ مكوّن `AcademySelectField` بثيمه الخاص، وتستخدم القوائم القديمة `canvasColor` و`colorScheme`. |
| `lib/app/appearance.dart:504` | `MenuStyle.foregroundColor` غير مدعوم | استخدام `MenuStyle.textStyle` مع لون النص. |
| `lib/app/widgets/academy_premium_menu.dart` | `PopupMenuItem.padding` يتوقع `EdgeInsets` | استخدام `EdgeInsets.fromLTRB` في الموضعين بدل `EdgeInsetsDirectional`. |
| `lib/features/home/widgets/student_customization_studio.dart:600` | تعبير `const Icon` بلون getter غير ثابت | إزالة `const` عن الـ Icon المعني. |
| `lib/features/home/catalog_manager_screen.dart` | استيراد مكرر | إزالة الاستيراد المكرر. |
| `lib/features/home/section_content_screen.dart` | استيراد مكرر | إزالة الاستيراد المكرر. |
| `lib/features/labs/network_topology_screen.dart` | المتغير `hostItems` غير مستخدم | حذفه دون تغيير منطق المختبر. |
| `test/v423_global_dropdown_theme_test.dart` | يعتمد على `ThemeData.dropdownButtonTheme` غير الموجود | التحقق من `canvasColor` المرتبط بالسطح بدل الخاصية غير المدعومة. |

## نطاق التحقق

- مقارنة الملفات السبعة مع الأصل: متاح وموثق في PATCH.
- سلامة أرشيف ZIP: اختبار CRC نجح.
- فحص غياب التعريفات المعروفة التي تسببت بالأخطاء: نجح.
- **`flutter analyze` و `flutter test` لم يُشغّلا هنا** لعدم توفر Flutter SDK. هذه نسخة مرشحة لإصلاح المشكلات الإحدى عشرة في التقرير، ولا تمثل اعتماد نجاح التحليل حتى يعاد تشغيله على جهازك.

في مجلد المشروع المستخرج:

```powershell
flutter pub get
flutter analyze
flutter test
```

