# دليل تشغيل واستكمال V5.75

## تأكيدات قبل أي نشر
- افحص `firestore.rules` و`storage.rules` و`firebase.json` وقارنها بقواعد المشروع الحيّ قبل النشر؛ لا تستبدل قواعد الإنتاج دون دمج ومراجعة أمنية. لا توجد بيانات اعتماد أو مفاتيح خادم داخل الأرشيف.
- فعّل Firebase Authentication مع توثيق البريد، وFirestore وFirebase Storage وCloud Functions على مشروع Firebase الذي تملكه. راجع الفوترة والحصص؛ لا تعتمد على هذا الأرشيف لتهيئة مشروعك بالنيابة عنك.

## اختبارات المصدر
```bash
flutter pub get
flutter analyze
flutter test
flutter build web --release
flutter build apk --debug
cd backend
npm install
npm test
npm run check
cd ..
./backend/node_modules/.bin/firebase emulators:exec --only firestore --project demo-shca-rules 'node --test backend/emulator-tests/firestore_rules.test.cjs'
```

لا تنشر قبل معالجة أي خطأ تجميع أو اختبار. اختبارات Emulator تستلزم JDK 17+ والحزم المتصلة بالإنترنت.

## عقد البيانات الخادمية
عميل الطالب **لا يستطيع كتابة** المجاميع: `users/{uid}/studio_metrics/current`.
مصادر البيانات التي يقبلها منتِج المؤشرات:
- `users/{uid}/verified_tasks/{id}`: حقل `done` منطقي.
- `users/{uid}/verified_assessments/{id}`: حقلا `status=verified` و`percent` بين 0 و100.
- `users/{uid}/verified_enrollments/{id}`: `status=active` للدورة النشطة.

تكتب هذه المصادر من خدمة إدارية موثوقة فقط باستخدام Admin SDK؛ يجب ألا يُوثَق إدخال المستخدم وحده دون مراجعة المعلم/المدير. بعدها تنشط دوال `rebuildOnTask`, `rebuildOnAssessment`, `rebuildOnEnrollment` من المصدر الخادمي وتعيد كتابة الأرقام تلقائيًا. إذا كان المشروع لا يخزن تلك المجموعات بالفعل، فعليك إكمال ربط أنظمته الخلفية بها قبل اعتبار المؤشرات حية.

## التفعيل الأمني
أداة منح الأدوار هي إجراء إداري بالـ CLI بنمط **المعاينة افتراضيًا**:
```bash
# نفّذ من حاسوب/خادم الإدارة بعد إعداد ADC وI AM واستمارة اعتماد:
SHCA_ROLE_PROVISIONING_APPROVED=TICKET-123 node backend/scripts/set-role.cjs UID institution_1 teacher
# --apply لا يُستخدم إلا بعد الموافقة ومراجعة المستخدم والدور:
SHCA_ROLE_PROVISIONING_APPROVED=TICKET-123 node backend/scripts/set-role.cjs UID institution_1 teacher --apply
```

لا تُنشئ قيم claims من واجهة Flutter، ولا تضع مفاتيح حساب الخدمة أو كلمات المرور في Git.

## وسائط البطاقات
افتح الاستوديو ← «مكتبة الوسائط السحابية» ← «رفع ملف سحابي»؛ ثم بطاقة ← مكوّن «remote_media» ← «اختيار وسيط». يتطلب ذلك توثيق الحساب ونشر القواعد وربط SDK بـ Firebase. تشغيل الوسائط السحابية يتطلب الإنترنت؛ ملفات المكتبة المحلية القديمة منفصلة. لا تحفظ روابط التنزيل المعادة من Firebase؛ فهي رموز وصول.

## النسخ المشفر والتعارض
افتح «النسخ السحابي المشفر» ← «حفظ نسخة»، وراجع رقم الإصدار قبل الاعتماد. في حال تغيّر الإصدار من جهاز آخر، ترفض المعاملة الكتابة وتبقى النسخة الأخيرة محفوظة. هذه آلية حراسة **نسخ يدوية** وليست مزامنة دمج متزامنة.

## أصول الخطوط في حزمة التسليم
لم تُضمَّن ملفات الخطوط الثنائية ضمن هذه الحزمة. لا يوقف غيابها التشغيل الأساسي لأن `pubspec.yaml` لا يدرجها ضمن الأصول، لكنه يوقف بعض صادرات PDF العربية التي تعتمد عليها مباشرةً حتى يستعيد المطوّر هذه الموارد من نسخة مشروعه المرخصة السابقة ويربطها داخل `pubspec.yaml`. استخدم الأصول التي تملك حق استخدامها فقط.
