# ابدأ هنا — أكاديمية الآفاق الذكية V6.18.0+220

هذا الإصدار مبني على V6.17.1+219 ويعالج مسارات أداء التمرير والتنقل مع الحفاظ على هوية الأكاديمية ومصدرها الكامل. **لا تستخدم PATCH على إصدار أقدم من V6.17.1**؛ استعمل ZIP الكامل عند الشك.

## اختيار الأداء من داخل التطبيق

- افتح **القائمة الذكية ← مركز الأداء والسلاسة**، واضغط «بدء القياس».
- اخرج إلى الأكاديمية، ومرّر داخل القسم الثقيل، وافتح عدة شاشات، ثم عد إلى المركز واضغط «إيقاف القياس».
- ابدأ بوضع **انسيابي** (افتراضي). لتبديله استخدم **القائمة الذكية ← تفعيل وضع الانسيابية/الانتقال إلى عرض متوازن** أو **استوديو المظهر والألوان ← تفاصيل العرض والأداء**.
- الهوية اللونية وبيانات الدراسة والصلاحيات لا تتغيّر عند تغيير مستوى الأداء.

## إعادة الفحص على Windows

```powershell
flutter pub get
flutter analyze
flutter test test/v618_performance_profile_test.dart test/v618_scroll_and_catalog_widget_test.dart
flutter test
flutter build web --release
flutter build apk --debug
```

أو استخدم أداة التجميع:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V618_PERFORMANCE_WINDOWS.ps1 -FullTests -Build
```

**قياس التمرير الحقيقي** (بعد عرض جهاز Android عبر `flutter devices`):

```powershell
flutter run --profile -d YOUR_DEVICE_ID
```

لا تجعل نجاح تحليلات Node بديلًا عن اختبار Android/Web. راجع `V6_18_PERFORMANCE_AND_LUXURY_ENGINEERING_REPORT_AR.md` للتفاصيل والحدود.
