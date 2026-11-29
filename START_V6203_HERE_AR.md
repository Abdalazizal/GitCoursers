# بدء تشغيل V6.203
هذه نسخة إصلاح مصدرية مبنية على V6.202 المرفقة، وليست APK جاهزًا. افصلها عن مجلد النسخة القديمة. افتح PowerShell في مجلد pubspec.yaml ونفذ:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6203_WINDOWS.ps1 -BuildApk
```

أو لتوليد تقرير التحليل فقط بعد flutter pub get:

```powershell
flutter analyze --no-pub --fatal-infos --fatal-warnings 2>&1 | Tee-Object -FilePath .\analyze_report_v6203.txt
```

راجع V6_203_ENGINEERING_REPORT_AR.md. إن بقي خطأ أرسل ملف analyze_report_v6203.txt أو سجل الخطوة من delivery. لا يوجد ادعاء بإجراء Flutter analyze داخل بيئة الإصلاح.
