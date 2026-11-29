# إضافة تكامل التقويم والتنبيهات للأكاديمية — أساس V6.41.1+245

> **تنبيه إصدار:** هذا المصدر مبني على أرشيف V6.41 الرسمي الذي أمكن فتحه وفحصه من مكتبة الملفات. لا يَحتوي تلقائيًا تطويرات V6.42 أو V6.43 اللاحقة. لدمج الإضافة في V6.43 الحقيقية، احصل أولًا على أرشيف V6.43 وأعد ترحيل الملفات والاختبارات مع حل الاختلافات؛ **لا تستبدل مشروع V6.43 بهذا الأرشيف**.

## الوظائف التي أُضيفت

- ربط Google Calendar وMicrosoft Outlook من حساب الموظف المفوَّض عبر OAuth 2.0 Authorization Code + PKCE. تحفظ رموز التحديث مشفرة AES-256-GCM على الخادم؛ لا تُرسل إلى Flutter ولا إلى القواعد العامة.
- مزامنة أحداث الجدول **المُدارة بواسطة الأكاديمية فقط**: إنشاء/تعديل خارجي واستيراد تغييرات الأحداث المرتبطة. لا يمسّ النظام التقويم الشخصي بأكمله ولا يحذف أحداثًا خارجية دون مراجعة.
- التغييرات الخارجية لا تغيّر جدولًا معتمدًا مباشرة. خيار «تقديم التعديل الخارجي» ينتج مقترحًا يمر بمراجعة الإدارة الأصلية؛ «الاحتفاظ بموعد الأكاديمية» يحدّث الحدث الخارجي بشرط نسخة/ETag، مع رفض تعارض تعديل جديد.
- مزامنة عند الطلب ومهمة Cloud Scheduler كل 15 دقيقة مع حدود للعدد وإعادة فحص التفويض.
- إشعارات FCM اختيارية للويب وAndroid؛ إذن من المستخدم، تسجيل جهاز وتحديث رمزه، اشتراك/إلغاء، معالجة Cloud Scheduler كل ساعة للتجهيز وكل دقيقة للإرسال؛ إعادة المحاولة وتنقية الوظائف القديمة بعد تغيير الجدول أو سحب تسجيل الطالب.
- تحقق صارم لموعد UTC مقابل المنطقة الزمنية المعتمدة، مع رفض ساعة مفقودة أو مكررة عند تغيير التوقيت الصيفي، بدل تحويلها خطأً.
- CI في GitHub Actions لتشغيل الاختبارات والـ Emulator وFlutter وتحليل الكود والبناء؛ لم تُنفّذ CI في هذه البيئة.

## 1. تهيئة Firebase

1. انسخ مشروع المصدر إلى Windows وشغّل `flutter pub get`؛ لا تستخدم `pubspec.lock` القديم دون إعادة حل الاعتمادات بعد إضافة `firebase_messaging` و`url_launcher`.
2. فعّل Firebase Authentication / App Check / Firestore / Cloud Functions (Node.js 22) / Cloud Messaging / Cloud Scheduler. راجع منطقة الاستضافة `us-central1`.
3. لا تنشر الأسرار ضمن Dart أو `.env` المرفوعة. استخدم Firebase Functions Secret Manager.
4. أنشئ مفتاح تشفير AES بطول 32 بايت (64 حرف hex) محليًا — مثلًا `openssl rand -hex 32` — واحتفظ بنسخة آمنة منه؛ فقدان المفتاح يمنع فك تشفير اتصالات المستخدمين القديمة. لم يُنشأ أي مفتاح داخل الحزمة.
5. عيّن الأسرار التالية محليًا عبر الأوامر (ستطلب إدخال القيمة دون وضعها في المستودع):

```powershell
firebase functions:secrets:set SHCA_CALENDAR_CIPHER_KEY
firebase functions:secrets:set SHCA_GOOGLE_CLIENT_ID
firebase functions:secrets:set SHCA_GOOGLE_CLIENT_SECRET
firebase functions:secrets:set SHCA_MS_CLIENT_ID
firebase functions:secrets:set SHCA_MS_CLIENT_SECRET
```

ضبط عنوان HTTPS العام لمسار OAuth callback: `SHCA_CALENDAR_CALLBACK_URL`. استخدم إعداد Functions param عبر بيئة المشروع مثل `.env.<projectId>` المعتمدة في Firebase، بالقيمة التالية بعد نشر الدالة أو تحديد معرف المشروع:

```
SHCA_CALENDAR_CALLBACK_URL=https://us-central1-PROJECT_ID.cloudfunctions.net/academyCalendarOAuthCallback
```

عنوان callback ليس سرًا، لكنه يجب أن يطابق تمامًا المسجل في Google Cloud Console وMicrosoft Entra. لا تستخدم `localhost` للاختبار الحقيقي إلا ضمن بيئة OAuth محلية محددة وآمنة.

## 2. Google Cloud OAuth

- أنشئ OAuth Client من نوع **Web application** في Google Cloud Console مع شاشة موافقة OAuth والمستخدمين التجريبيين ونطاق `https://www.googleapis.com/auth/calendar.events`.
- Authorized redirect URI = `SHCA_CALENDAR_CALLBACK_URL` بالضبط، مع HTTPS.
- اتصل من داخل واجهة الأكاديمية بحساب المعلم/المدير المفوَّض. استخدم Google offline access. تسمح واجهة الفصل بمحاولة إلغاء رمز Google ثم حذف الرموز من Firebase.
- بعد تغيير أسرار أو إبطال موافقة Google، قد يلزم ربط الحساب مرة أخرى.

## 3. Microsoft Outlook / Graph

- أنشئ تطبيقًا في **Microsoft Entra ID** يطابق نوع المستخدمين المستهدفين (حسابات المؤسسة أو Microsoft الشخصية)، وفعل Redirect URI العام من نوع Web.
- امنح تفويض Delegated `Calendars.ReadWrite`, `offline_access`, `User.Read` وفق سياسة الإدارة. بعض المؤسسات تحتاج موافقة مسؤول Tenant.
- فصل Outlook داخل الأكاديمية يُحذف معه الاتصال الموثوق محليًا؛ **لا تدّعي الخدمة إلغاء Consent لدى Microsoft عالميًا**. المستخدم أو مديره يجب أن يزيل موافقة التطبيق من إعدادات Microsoft/Entra إذا أراد إبطالها من المزود أيضًا.
- استيراد التغييرات يتتبع الأحداث التي صدّرها نظام الأكاديمية نفسه؛ لا يقرأ تفاصيل مواعيد المستخدم الشخصية كلها.

## 4. Android وWeb Push

- على Android 13+ يجب الموافقة على إشعارات التطبيق (`POST_NOTIFICATIONS` موجود في Manifest). لا تحفظ رمز جهاز بلا موافقة صريحة.
- على Web يجب نشر التطبيق على HTTPS (أو localhost للتجريب) مع `firebase-messaging-sw.js` عند جذر الاستضافة. لا يوجد في الحزمة Worker مربوط بأسرار حقيقية؛ الملف `web/firebase-messaging-sw.example.js` مرجع فقط.
- أنشئ الـ Worker من بيانات Firebase العامة للويب من **جهاز التطوير أو CI**:

```powershell
$env:FIREBASE_API_KEY='PUBLIC_WEB_API_KEY'
$env:FIREBASE_AUTH_DOMAIN='PROJECT.firebaseapp.com'
$env:FIREBASE_PROJECT_ID='PROJECT'
$env:FIREBASE_MESSAGING_SENDER_ID='PUBLIC_SENDER_ID'
$env:FIREBASE_APP_ID='PUBLIC_APP_ID'
node tools/configure_fcm_web.cjs
flutter build web --dart-define=FIREBASE_WEB_VAPID_KEY=PUBLIC_WEB_VAPID_KEY
```

مفاتيح Firebase Web API وVAPID المشار إليها هنا **معرّفات عامة**، أما مفاتيح OAuth الخاصة ومفتاح AES فلا تُضمَّن بأي ملف ويب أو APK.

- اختبر إشعار الخلفية مع المتصفح مغلقًا/مُصغّرًا، وإشعار Android مع التطبيق بالخلفية، وتغير FCM token، وإلغاء الاشتراك بعد سحب التسجيل.
- **ملاحظة توصيل:** Cloud Scheduler قد يؤخر التنبيه دقائق؛ ويجوز حدوث رسالة مكررة عند فقد إقرار FCM بين إرسال الرسالة وتسجيل نتيجتها. الآلية الحالية at-least-once وليست ضمان إرسال مرة واحدة تمامًا.

## 5. تشغيل واختبارات الاعتماد

من `backend`:

```powershell
npm ci
npm run check
npm run postcheck
npm test
npm run bench:calendar
npm run test:rules
```

من جذر Flutter:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build web
flutter build apk
```

أو شغّل `VERIFY_CALENDAR_RELEASE_WINDOWS.ps1 -BuildWeb -BuildAndroid -TestFirebaseRules`.

**المتطلبات غير المتحققة هنا:** لا يوجد Flutter SDK أو Firebase CLI/Emulator في بيئة إنشاء الحزمة؛ لم يتم اختبار الربط مع حساب Google/Microsoft حقيقي، ولم يُرسل إشعار FCM لجهاز فعلي، ولم تُقَس فواتير Firestore أو الأداء الشبكي. احتفظ ببيئة مرحلية وابدأ اختبار صلاحيات المستخدمين قبل أي نشر إنتاجي.

## 6. حدود التشغيل

- 140 حدثًا مُدارًا لكل تقرير أسبوعي، 30 اتصالًا و24 دورة/أسبوع لكل حساب في دفعة المزامنة الدورية؛ تجاوز الحدود ينتج خطأ واضحًا بدل تقرير كامل زائف.
- 500 اشتراك لكل دورة تشغيل لمُجدول الإشعارات، 3,000 وظيفة كحد أعلى، وفحوص المستندات الحالية تمارس حدًا على تكلفة التشغيل؛ تحتاج ترقيم صفحات/عمال مستقلة للمؤسسات الكبيرة.
- تزامن مزود تقويمين من المستخدم نفسه لا يعني حلاً تلقائيًا لكل تعارضات الحجز أو دفع التعديلات إلى حصص رسمية قبل موافقة المؤسسة.
- لا يُقدَّم تكامل V6.43 المصدر غير المتاح؛ هذا **Add-on مستقل** يجب ترحيله إلى مشروعك الأحدث بعد توفير المصدر.

## 7. المسار نحو الإنتاج

نفّذ CI ثم Firebase Emulator، وارفع التطبيق إلى بيئة staging، وجرّب حسابين لكل مزود وصلاحيات الرفض والإلغاء، مع مقارنة الأحداث في تغير الوقت الصيفي، ثم Android 13+ والمتصفح وFCM الخلفي. راجع التكاليف وقيود Cloud Scheduler قبل تفعيل المزامنة للجميع.
