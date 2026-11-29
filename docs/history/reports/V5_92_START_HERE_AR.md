# تشغيل الإصدار V5.92
1. افتح المشروع باستخدام Flutter على Windows.
2. نفّذ `flutter pub get` ثم `flutter analyze` ثم `flutter test`.
3. في `backend` نفّذ `npm ci` ثم `npm test` و`npm run check`.
4. اختبر Cloud Functions وFirestore Rules في Firebase Emulator، مع مستخدمين من مؤسستين وأدوار طالب/معلم/مدير.
5. لا تنشر الوظائف قبل ضبط Firebase Auth custom claims والتأكد من App Check وفحص الاختبارات الأمنية.
6. شاشة حوكمة التخصصات تحتوي استيراد JSON محليًا وتصدير CSV. النشر ليس جزءًا من الاستيراد المحلي.
