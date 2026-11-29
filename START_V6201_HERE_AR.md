# بدء العمل — V6.201

اقرأ V6_201_ENGINEERING_REPORT_AR.md قبل التشغيل. هذه حزمة مصدر كاملة، وليست APK جاهزًا. استخرجها إلى مجلد جديد ولا تستبدل نسخة عملك دون احتياط.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6201_WINDOWS.ps1 -BuildApk
```

داخل backend بعد تثبيت الاعتماديات:

```
npm run test:v6201
node --test --test-concurrency=4 test/*.test.cjs
```

راجع قواعد Firebase والدوال الجديدة واختبرها في مشروع معزول قبل النشر. لا تنفذ استعادة إنتاجية لأرشيف السياسات؛ راجع أوامر المحاكي في التقرير. لا تنقل أسرارًا إلى الملفات أو Git.
