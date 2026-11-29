# بدء SHCA V6.202

فك ضغط الحزمة الكاملة إلى مجلد مستقل. راجع V6_202_ENGINEERING_REPORT_AR.md قبل تفعيل دورة النسخ أو أي استعادة.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6202_WINDOWS.ps1 -BuildApk
```

لا تشغّل الاستعادة إلا في محاكي اختبار معزول. لا تُفعّل جدول النسخ الثلاثية والجدول السابق بالتوازي.
