# تشغيل وفحص V5.80

من مجلد المشروع:

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
flutter run
```

ومن مجلد `backend`:

```powershell
npm install
npm test
npm run check
```

لتشغيل اختبارات Firebase Emulator (تتطلب إعداد Firebase محليًا):

```powershell
cd backend
npm run test:rules
```

**لا تنشر قواعد Firebase أو خدماته قبل مراجعة إعدادات المشروع والتجربة على بيئة اختبار منفصلة.**
