# بدء تشغيل وفحص الإصدار V5.76

## 1) التشغيل المحلي

افتح الطرفية في **جذر المشروع** (حيث `pubspec.yaml`) ثم نفّذ:

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
# أو على جهاز Android متصل:
flutter devices
flutter run -d <device_id>
```

على Windows افتح PowerShell في جذر المشروع وشغّل:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\VERIFY_V576_WINDOWS.ps1
```

على Linux/Mac وفي بيئة تحتوي على Python وNode وFlutter:

```bash
python3 tools/verify_v576_release.py
```

السكربت لا يعلن اعتماد الإنتاج عندما يكون Flutter أو Emulator أو اختبار الهاتف غير متاح؛ يُنتج `verification_logs/v576_release_gate.json` بحالات PASS / FAIL / BLOCKED.

## 2) اختبار محرك الخادم

```bash
cd backend
npm install --no-audit --no-fund
npm test
npm run check
```

لتجربة قواعد Firestore محليًا دون استخدام حساب حقيقي، ثبّت Firebase CLI وJava 17 أو أعلى ثم نفّذ من `backend`:

```bash
npm run test:rules
```

## 3) إمداد مؤشرات المؤسسة **ببيانات رسمية فقط**

تصدير مسؤول المدرسة الرسمي يكون ملف JSON لا يحتوي معلومات طالب أو اسم شخص في المصدر البرمجي. مثال بنيوي (لشرح الصيغة، وليس بيانات معدّة للنشر):

```json
{"schemaVersion":1,"institutionId":"school01","uid":"verifiedUser01","collection":"verified_tasks","records":[{"id":"task_A","done":true}]}
```

تشمل `collection` ثلاثة خيارات: `verified_tasks` و `verified_assessments` و `verified_enrollments`. `verified_assessments` تقبل `status:"verified"` و`percent` بين 0 و100، و`verified_enrollments` تتطلب `status:"active"` أو `inactive`.

افحص دون Credentials أو كتابة:

```bash
node backend/scripts/import-verified-records.cjs ./trusted-official-export.json
```

**الكتابة الإنتاجية محجوبة افتراضيًا.** تتطلب حساب خدمة مفوضًا خارج المستودع، وتذكرة SHCA معتمدة، ومطابقة `GOOGLE_CLOUD_PROJECT` مع `--project`، و`--sha256` يساوي ملخص النسخة التي راجعها مسؤول المدرسة، وصلاحيات Auth تؤكد أن UID عضو موثّق في المؤسسة. لا تضع أسرار Firebase أو كلمات السر في المحادثة أو المستودع.

## 4) تدقيق وسائط Firebase دون حذف

```bash
GOOGLE_CLOUD_PROJECT=<project-id> node backend/scripts/audit-media.cjs <verified-uid> --project=<project-id>
```

يتوقف إذا زاد الجرد على 500 ملف دون صفحات إضافية أو ظهرت اختلافات. لا ينفذ حذفًا ولا يصلح البيانات تلقائيًا.

## 5) منح الأدوار

عملية المدير تتطلب `SHCA_OPERATOR_ID` و`SHCA_SECOND_APPROVER` من شخصين مختلفين مع `SHCA_ROLE_PROVISIONING_APPROVED=SHCA-...` و`GOOGLE_CLOUD_PROJECT`. التشغيل افتراضيًا لمعاينة الأثر، و`--apply` لا يعمل إلا من جهاز إداري موثوق وبهوية خدمة مفوضة. تم حظر انتقال مؤسسة إلى أخرى بهذه الأداة.

## 6) شروط إغلاق القسم

1. نجاح `flutter analyze`, `flutter test`, `flutter build web` و`flutter build apk` على بيئة مجهزة.
2. نجاح Firebase Emulator واختبارات طالب/معلم/مدير ومحاولات الوصول المرفوضة.
3. تجربة الصور والصوت والفيديو وملف PDF على Android/Chrome وتحليل الروابط المؤقتة قبل ملفات حساسة.
4. تجربة نسخ مشفر ورفض تعارض إصدار من جهازين.
5. إدخال عينة رسمية موثقة عبر نظام الإدارة ثم التحقق من تحديث المؤشرات دون أي مدخلات مزورة.
6. مراجعة تخزين الوسائط والفوترة وخصوصية المستخدم قبل النشر.
7. رفع أدلة قبول فعلية قبل تغيير `productionApproved` إلى true.

**النتيجة الحالية:** لم تتم هذه البوابات هنا لعدم توفر SDK/Emulator/بيئة Firebase المفوضة؛ لا ادعاء بالاكتفاء الإنتاجي.
