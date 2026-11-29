# ابدأ هنا — V6.187

الإصدار مبني على V6.186. راجع V6_187_ENGINEERING_REPORT_AR.md للنطاق والحدود والإجراءات المؤسسية والاختبارات. لا تستخدم أدوات التعافي في الإنتاج قبل اختبار Firebase في مشروع منفصل وتقييد IAM. من جذر مشروع Flutter نفّذ:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6187_WINDOWS.ps1 -BuildApk
```

اختبارات Node المحلية نجحت؛ Flutter وFirebase الحي لم يُختبرا في بيئة التسليم.
