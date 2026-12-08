# تفعيل تسجيل الدخول على كل المنصات

تعمل الأكاديمية على أي جهاز دون حساب، وتُحفظ البيانات على الجهاز نفسه. أما تسجيل الدخول وإنشاء الحسابات والمزامنة فتحتاج **مشروع Firebase** يُربط بالنسخة وقت بنائها.

شاشة الدخول تميّز ثلاث حالات، ولا تعرض أي رسالة تقنية للمستخدم:

| الحالة | ما تقوله الشاشة | الأزرار |
|---|---|---|
| النسخة بُنيت دون ملف الإعداد | «الحسابات غير مفعّلة في هذه النسخة» | «متابعة محلية دون حساب» |
| نسخة لينكس سطح المكتب | «الحسابات غير متاحة على لينكس بعد» | «متابعة محلية دون حساب» |
| الإعداد موجود والاتصال تعذّر | «تعذّر الوصول إلى خدمة الحسابات» | «متابعة محلية دون حساب» و«إعادة الاتصال» |

في الحالتين الأوليين لا يظهر زر «إعادة الاتصال»، لأن إعادة المحاولة لا تفيد. وتحت قسم «معلومات لمسؤول النظام» المطوي يجد المسؤول السبب وأمر البناء الصحيح.

ملف إعداد واحد يكفي كل المنصات: أندرويد وiOS والويب وويندوز وmacOS.

## 1. أنشئ المشروع وسجّل التطبيقات

1. من <https://console.firebase.google.com> أنشئ مشروعًا جديدًا.
2. من **Authentication ← Sign-in method** فعّل **Email/Password**.
3. سجّل التطبيقات في المشروع:

   | المنصة | المعرّف |
   |---|---|
   | Android | الحزمة `com.siraj.networkacademy` |
   | iOS وmacOS | الحزمة `com.siraj.smartHorizonsAcademy` |
   | Web | تطبيق ويب، وتستخدمه نسختا ويندوز ولينكس أيضًا |

4. في **Authentication ← Settings ← Authorized domains** أضف النطاق الذي تُنشر عليه نسخة الويب.

## 2. املأ ملف الإعداد

انسخ الملف `config/firebase.example.json` باسم `config/firebase.json`، ثم املأ قيمه من **Project settings ← Your apps**:

| المفتاح | من أين تأخذه |
|---|---|
| `FIREBASE_API_KEY` | `apiKey` |
| `FIREBASE_PROJECT_ID` | `projectId` |
| `FIREBASE_MESSAGING_SENDER_ID` | `messagingSenderId` |
| `FIREBASE_AUTH_DOMAIN` | `authDomain` (مثل `xxx.firebaseapp.com`) |
| `FIREBASE_STORAGE_BUCKET` | `storageBucket` |
| `FIREBASE_APP_ID_ANDROID` | `appId` لتطبيق أندرويد |
| `FIREBASE_APP_ID_IOS` | `appId` لتطبيق iOS |
| `FIREBASE_APP_ID_WEB` | `appId` لتطبيق الويب |
| `FIREBASE_IOS_BUNDLE_ID` | `com.siraj.smartHorizonsAcademy` |
| `FIREBASE_APPCHECK_WEB_SITE_KEY` | مفتاح reCAPTCHA v3، للاختبارات المؤسسية على الويب فقط |
| `FIREBASE_WEB_VAPID_KEY` | مفتاح Web Push، لإشعارات الويب فقط |

هذه القيم معرّفات عامة للتطبيق، وليست كلمات مرور. مع ذلك لا يُرفع الملف `config/firebase.json` إلى المستودع، فهو في `.gitignore` مثل `google-services.json`.

حماية البيانات تأتي من قواعد الأمان (`firestore.rules` و`storage.rules`) ومن الخادم، وليس من إخفاء هذه القيم.

## 3. ابنِ النسخة بالملف

```bash
flutter build apk --release --split-per-abi --dart-define-from-file=config/firebase.json
flutter build web --release --dart-define-from-file=config/firebase.json
flutter build windows --release --dart-define-from-file=config/firebase.json   # على ويندوز
flutter build macos --release --dart-define-from-file=config/firebase.json     # على ماك
flutter build ios --release --dart-define-from-file=config/firebase.json       # على ماك
```

### البناء التلقائي من GitHub

يبني الملف `.github/workflows/shca_multiplatform_builds.yml` النسخ كلها عند كل رفع إلى المستودع. لتفعيل الحسابات فيها:

1. افتح المستودع على GitHub.
2. اذهب إلى **Settings ← Secrets and variables ← Actions**.
3. أضف سرًا باسم `FIREBASE_CONFIG_JSON`، وقيمته محتوى الملف `config/firebase.json` كاملًا.

### توقيع أندرويد للنشر

مفتاح النشر لا يدخل المستودع أبدًا. توجد طريقتان لاستخدامه:

- **على جهازك:** ضع الملف `android/key.properties` بالمفاتيح `storeFile` و`storePassword` و`keyAlias` و`keyPassword`.
- **في GitHub:** أضف الأسرار `ANDROID_KEYSTORE_BASE64` و`ANDROID_KEY_ALIAS` و`ANDROID_KEY_PASSWORD` و`ANDROID_STORE_PASSWORD`.

دون المفتاح، تُوقَّع النسخة بمفتاح تجريبي. هذه النسخة تُثبَّت للتجربة، لكنها لا تصلح للمتجر.

## ما يعمل على كل منصة

| المنصة | تسجيل الدخول والمزامنة | ملاحظات |
|---|---|---|
| أندرويد | نعم، بعد الإعداد | App Check وإشعارات الجهاز مدعومة |
| الويب | نعم، بعد الإعداد وإضافة النطاق | |
| ويندوز | نعم، بعد الإعداد | يدعم FlutterFire الحسابات وقاعدة البيانات والملفات والدوال؛ لا توجد إشعارات Firebase على ويندوز |
| iOS وmacOS | نعم، بعد الإعداد | يحتاج النشر حساب مطوّر من Apple لتوقيع التطبيق. على macOS فعّل **Keychain Sharing** في Xcode عند التوقيع بفريقك، فمكتبة الحسابات تحفظ الجلسة في سلسلة المفاتيح |
| لينكس | لا | لا يدعم FlutterFire لينكس، فتعمل النسخة على الجهاز فقط. لحساباتك على لينكس استخدم نسخة الويب في المتصفح |
