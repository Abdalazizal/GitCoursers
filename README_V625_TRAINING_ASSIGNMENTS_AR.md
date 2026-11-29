# V6.25.0+228 — واجبات وأنشطة تدريبية محكومة داخل الدروس

## المسار التشغيلي

الأكاديمية ← البرامج ← الدورة ← الوحدة ← الدرس المنشور ← **الواجبات والتكليفات التدريبية**.

- **المعلم المؤلف للدرس** ينشئ واجبًا بمسمّى وتعليمات (15–6000 حرف)، حد أقصى للمحاولات (1–3) وتاريخ استحقاق اختياري بالتقويم الميلادي **UTC**. لكل درس حد أقصى **40 واجبًا** ضمن هذه الدفعة.
- تُحفظ **مسودة** `draft` ثم يرسلها المؤلف إلى `submitted`، ويعتمدها **مدير مفوّض للقسم ومختلف عن المؤلف** لمرحلة `published`. يمكن للمدير رفض المسودة بسبب موثق أو سحب المنشور مع سبب.
- **الطالب** يختار شعبة ثبت تسجيله الداخلي المستقل بها من خدمة `registrationCohorts`. لا يستطيع قراءة الواجب أو إرسال إجابته إلا بعد التحقق الحي من قبول البرنامج، والعضوية المعتمدة، والشعبة والفصل والمدخلات وسجلات التدقيق.
- **التسليم** نص و/أو رابط HTTPS خارجي إلى دليل؛ لا يوجد رفع مباشر لملفات الواجب في V6.25. عند التسليم تُحفظ نسخة ومراجعة قابلة للتدقيق مع منع التكرار؛ يجب أن تكون حالة الواجب منشورة ولم يتجاوز تاريخ الاستحقاق UTC.
- **معلم الواجب** أو **مدير القسم المفوّض** يعيد الإجابة `returned` لتصحيحها، أو يغلق المراجعة `reviewed` مع تغذية راجعة كتابية (10–2000 حرف). لا تُحوّل أي نتيجة هنا إلى علامة أو شهادة أو نتيجة امتحان رسمي.
- التطبيق يُظهر حالة التسليم وملاحظات المعلم لصاحبها فقط. الكشف الإداري يعرض حتى **100 تسليم لكل واجب**؛ عند تجاوز السعة يصدر خطأ صريح بدل عرض جزء منه صامتًا.

## من الناحية الأمنية

- جميع المستندات في مجموعات `academy_training_assignments`, `academy_training_submissions`, `academy_training_assignment_audit`, `academy_training_submission_audit` لا تقبل أي قراءة أو كتابة مباشرة من العميل، **حتى المدير**؛ الوصول يكون عبر Firebase Callable محمي بـ App Check.
- في الخادم تتم مطابقة هوية Firebase Auth الحالية، الدور، المؤسسة، وتوثيق البريد، وفحص تفويض القسم للمراجعة، وفصل المؤلف عن صاحب الاعتماد، وقفل نسخ `revision` المتفائلة.
- فحص سلسلة المنشور: الدرس والدورة والبرنامج والمسار والتخصص والمجال والقسم، مع تحقق علاقة الوحدة بالدورة.
- سجل الأحداث غير قابل للتعديل بمسارات العميل، لكل نسخة تدقيق مستقل باستخدام بصمة حالة (`SHA-256`، مع استبعاد طوابع الحفظ المتغيرة).
- الطلاب لا يرون المسودات، ولا يقرؤون إجابات طلاب آخرين، ولا يحصلون على صلاحيات أكاديمية بسبب إرسال واجب.

## الملفات المهمة

- `backend/functions/academy_training_assignments_logic.cjs`
- `backend/functions/academy_training_assignments_transaction.cjs`
- `backend/functions/academy_training_assignments.cjs`
- `backend/test/academy_training_assignments.test.cjs`
- `lib/core/academy/academy_training_cloud.dart`
- `lib/features/academy/academy_training_assignments_screen.dart`
- `test/academy_training_cloud_test.dart`
- `firestore.rules`, `backend/emulator-tests/firestore_rules.test.cjs`

## الفحص Windows (PowerShell)

من جذر المشروع:

```powershell
flutter pub get
flutter analyze
flutter test
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V625_WINDOWS.ps1 -BuildWeb -BuildAndroid
```

يتطلب البناء الأول تهيئة Flutter/Android/Firebase في الجهاز. لتشغيل محاكي القواعد:

```powershell
cd backend
npm ci
npm run check
npm test
cd ..
firebase emulators:exec --only firestore,storage --project demo-shca-rules "node --test backend/emulator-tests/firestore_rules.test.cjs backend/emulator-tests/storage_rules.test.cjs"
```

لم تُشغَّل أدوات Flutter ولا Firebase Emulator ولا جهاز حقيقي في بيئة إنشاء الإصدار؛ يمنع اعتماد الإنتاج دون ذلك.

## حدود معروفة وخطوة لاحقة

- الواجبات التدريبية لا تتكامل حتى الآن مع إحصاءات أو شهادات رسمية.
- لا رفع ملفات إجابات مباشرة، ولا تقارير تسليمات متعددة الصفحات بعد 100، ولا تنبيهات دفع، ولا سياسات منطقة زمنية مؤسسية للموعد؛ يتعامل الخادم مع تاريخ الاستحقاق UTC بصورة واضحة.
- يلزم اختبار قواعد Firestore بالـEmulator قبل نشرها، ثم مراجعة الحمل على واجهة قائمة الواجبات ذات الحد 40.
