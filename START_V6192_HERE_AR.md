# بداية تشغيل SHCA V6.192

اقرأ V6_192_ENGINEERING_REPORT_AR.md، خاصة نطاق النسخ والجدولة وحدودها، قبل تشغيل أدوات التعافي. لا تنشر إلى Firebase الإنتاجي قبل التحقق. من جذر Flutter:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6192_WINDOWS.ps1 -BuildApk
```

من backend: `npm run test:v6192` للمجموعة الجديدة، أو `node --test --test-concurrency=4 test/*.test.cjs` للمجموعة الكاملة.
