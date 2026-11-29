# بدء تشغيل V6.199

احتفظ بنسخة V6.198 كاملة، ثم فك حزمة V6.199 في مجلد مستقل. لا تنشر قواعد Firebase أو دوال الخادم قبل تشغيل الفحوصات على بيئة اختبار معزولة. لا تتضمن الحزمة APK مبنيًا أو إعدادات إنتاج معتمدة.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6199_WINDOWS.ps1 -BuildApk
```

لتشغيل اختبارات الخادم من مجلد backend:

```powershell
npm ci
npm run test:v6199
npm test
```

## جدولة النسخ الموحد (Windows فقط)

انسخ `tools/recovery-bundle-cycle-config.example.json` إلى ملف إعداد خاص خارج المشروع، وحدد المؤسسة ومشروع Firebase والحاوية والمجلدات الأربعة المستقلة الموجودة بالفعل. راجع صلاحيات ADC وحقوق القراءة فقط للمصدر، ومساحات التخزين والأذونات. لا تستخدم مجلدًا عامًا للأسرار. استخدم حساب Windows المحدود نفسه لجميع الخطوات. من جذر المشروع:

```powershell
$cfg = 'C:\SHCA-Private\bundle-cycle.json'
$secret = 'C:\SHCA-Private\academic.dpapi'
$media = 'C:\SHCA-Private\media.dpapi'
$node = (Get-Command node.exe).Source
$cli = '.\backend\scripts\institution-recovery.cjs'
& $node $cli bundle-cycle-preview $cfg
```

راجع JSON الناتج وانقل بصمة الموافقة كاملة إلى `$approval`؛ لا تعتمدها دون مراجعة. أنشئ ملفي أسرار بكلمتي مرور مناسبتين للأرشيفين (12–128 حرفًا) عبر `SET_RECOVERY_CYCLE_SECRET_WINDOWS.ps1`:

```powershell
& .\tools\SET_RECOVERY_CYCLE_SECRET_WINDOWS.ps1 -SecretPath $secret
& .\tools\SET_RECOVERY_CYCLE_SECRET_WINDOWS.ps1 -SecretPath $media
& .\tools\REGISTER_BUNDLE_CYCLE_WINDOWS.ps1 -ConfigPath $cfg -Approval $approval -SecretPath $secret -MediaSecretPath $media -At '02:00'
```

الأمر الأخير معاينة فقط. بعد مراجعة الإعدادات والموافقة وإجراء اختبار يدوي في بيئة معزولة، أضف `-Install` صراحةً إلى أمر التسجيل. يعمل للمستخدم الحالي أثناء تسجيل الدخول، دون رفع صلاحيات أو استبدال مهمة موجودة. لا يُنفذ النسخ عند التسجيل. أوقف المهمة من Task Scheduler عند الحاجة. لم تُشغّل أدوات PowerShell في بيئة التسليم؛ تحقق من المسارات وACL وADC محليًا. كلمات المرور تظهر مؤقتًا في ذاكرة وبيئة عملية Node التابعة، وليست ضمن وسيطات المهمة.

## إنشاء اتحاد مشفر محلي (لا ترحيل إنتاجي)

راجع قسم الترحيل داخل مركز التعافي. جهز حزمتين سليمتين لنفس المؤسسة، واضبط كلمات المرور الخاصة بالمصدر (`SHCA_RECOVERY_PASSWORD`, `SHCA_MEDIA_BACKUP_PASSWORD`)، والوجهة عند اختلافها (`SHCA_TARGET_RECOVERY_PASSWORD`, `SHCA_TARGET_MEDIA_PASSWORD`)، والناتج (`SHCA_STAGE_RECOVERY_PASSWORD`, `SHCA_STAGE_MEDIA_PASSWORD`) بطريقة آمنة في بيئة العملية، لا في سطر الأوامر. استبدل القيم الرمزية في الأمثلة التالية:

```text
node backend/scripts/institution-recovery.cjs bundle-stage-preview INST SOURCE SOURCE_DIR TARGET TARGET_DIR NEW_STAGE_DIR
node backend/scripts/institution-recovery.cjs bundle-stage-create INST SOURCE SOURCE_DIR TARGET TARGET_DIR NEW_STAGE_DIR APPROVAL
node backend/scripts/institution-recovery.cjs bundle-stage-verify INST SOURCE TARGET NEW_STAGE_DIR
```

الموافقة مرتبطة بالمسارات والحزمتين. لا تستخدم وجهة موجودة؛ ولا تستأنف ناتجًا جزئيًا. الأمر الأخير يحتاج كلمات مرور الناتج فقط. استورد `stage_report.json` في شاشة الترحيل للمقارنة مع تقرير المعاينة. البصمات لا تشكل توقيعًا مستقلاً ولا إثباتًا لإذن استعادة إنتاجية. لا تدخل مجلد المرحلة الناتج ضمن دورات النسخ العادية.
