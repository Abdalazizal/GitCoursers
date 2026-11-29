# بدء V6.185
فك الحزمة في مجلد جديد ولا تستبدل البيانات الحية. اقرأ V6_185_ENGINEERING_REPORT_AR.md. شغّل من جذر المشروع:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6185_WINDOWS.ps1 -BuildApk
```

اختبارات الخادم: `npm --prefix backend test`، الاختبارات الموجهة: `npm --prefix backend run test:v6185`. لا تنشر وظائف Firebase أو تشغّل الترحيل على بيانات حية قبل مراجعة الصلاحيات والاختبارات في بيئة معزولة. واجهة جاهزية الترحيل من مركز العمليات، للقراءة فقط، وليست استعادة أو نقل بيانات.
