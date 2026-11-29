# بدء V6.194

1. احتفظ بنسخة من مشروعك وبياناتك الحالية. فك الحزمة الكاملة في مجلد جديد، أو استخدم حزمة التحديث على V6.193 المطابقة حصراً. سجل SHA-256 يوضح كل ملف متغير.
2. افتح PowerShell في جذر المشروع:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6194_WINDOWS.ps1 -BuildApk
```

بدون `-BuildApk` ينفذ التحليل والاختبارات فقط. لتشغيل الجهاز أضف `-RunDevice -DeviceId` مع معرف فعلي من `flutter devices`.

3. تحقق من الخادم:

```powershell
node --test --test-concurrency=4 backend/test/*.test.cjs
```

4. الأدوات المؤسسية (استبدل الرموز ببياناتك، واستعمل مجلدات اختبارية أولاً؛ بعض الأوامر تحتاج Firebase Admin SDK وبيئة اعتماد سرية وSHCA_RECOVERY_PASSWORD، لا تكتب السر في الملف):

```text
npm --prefix backend run recovery -- bundle-catalog PRIMARY REPLICA
npm --prefix backend run recovery -- bundle-cycle-summary INST SOURCE REPORT_DIR
npm --prefix backend run recovery -- bundle-audit INST SOURCE PRIMARY REPLICA RUN_ID
npm --prefix backend run recovery -- bundle-audit-report INST SOURCE PRIMARY REPLICA NEW_JSON_FILE RUN_ID
npm --prefix backend run recovery -- bundle-repair-preview INST SOURCE PRIMARY REPLICA primary-to-replica RUN_ID
npm --prefix backend run recovery -- bundle-repair-copy INST SOURCE PRIMARY REPLICA primary-to-replica APPROVAL RUN_ID
```

لا تنفذ الإصلاح قبل معاينة البصمة والوجهة. لا تستبدل الحزم الموجودة. حالة مراجعة CLI قد تعيد كود خروج 2. تقارير القراءة المحلية غير موقعة ولا تثبت حالة التخزين الحالية.

5. داخل التطبيق: مكتبة المعرفة ← القوالب ← استيراد/تصدير، البحث والتحديد؛ مركز التعافي المؤسسي ← تدقيق الحزم وتاريخ دورات الحزم. جرب الحسابات المختلفة والتصميم الثلجي على جهاز اختبار. راجع التقرير الهندسي قبل النشر.
