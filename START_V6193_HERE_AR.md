# بداية الإصدار V6.193
راجع V6_193_ENGINEERING_REPORT_AR.md قبل التشغيل، خاصة حدود حزمة البيانات والوسائط.
للتحقق على Windows من جذر المشروع:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6193_WINDOWS.ps1 -BuildApk
```
لا تستخدم أدوات الاستعادة على الإنتاج. الحزمة ليست جاهزة للإنتاج قبل اختبار Flutter/Firebase والتشغيل على بيئتك.
