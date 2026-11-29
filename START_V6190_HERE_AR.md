# بدء الإصدار V6.190
1. فك الحزمة في مجلد مستقل، ولا تستبدل نسختك العاملة قبل التحقق.
2. افتح PowerShell في جذر المشروع ونفذ `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6190_WINDOWS.ps1 -BuildApk`.
3. اقرأ V6_190_ENGINEERING_REPORT_AR.md. اختبر التفويضات وسياسات الاحتفاظ والمظهر ومعاينة الدمج في بيئة تجريبية، وليس الإنتاج.
4. لتشغيل اختبارات الخادم: `cd backend` ثم `node --test test/*.test.cjs`.
