# تشغيل V6.65 — تحليلات قاعة التعلم

1. فك ZIP في مشروع Flutter مستقل وراجع إعدادات Firebase الحالية.
2. راجع الفهرس الجديد `firestore.indexes.json`، وانشره قبل استخدام التقرير.
3. انشر Firebase Functions بعد ضبط مشروع Firebase وApp Check، ولا تمنح أدوار المسؤول إلا بعد التحقق من الهوية.
4. افتح «مركز التحكم المؤسسي بقاعة التعلم» ثم «تقارير قاعة التعلم للمسؤول».
5. للتحقق محليًا: `cd backend && npm ci && npm run check:v665 && npm run test:v665 && npm test`.
6. قبل النشر يلزم `flutter analyze`, `flutter test`, Firebase Emulator, Android/Web builds، ومراجعة حدود تكلفة count aggregates وفهرس collectionGroup.

**القيود:** هذه أعداد سجلات تشغيلية وليست حضورًا أو درجات معتمدة. لم يُنفذ في هذا الإصدار البث أو DRM أو التنزيل الآمن أو محو البيانات.
