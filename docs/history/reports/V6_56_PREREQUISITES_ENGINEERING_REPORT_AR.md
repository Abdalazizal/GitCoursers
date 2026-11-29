# التقرير الهندسي — الإصدار V6.56.0+262
## أكاديمية الآفاق الذكية | الأكاديمية ← المتطلبات السابقة

**الإصدار السابق:** V6.55.0+261. **تاريخ التسليم:** 22 نوفمبر 2026.

### نطاق الإصدار

تم تطوير **خمسة بنود محددة طلبها المستخدم** داخل المصدر البرمجي؛ لا يعد الإصدار شهادة اكتمال إنتاجي قبل فحوص Flutter/Firebase. لم تُحذف وظائف الإصدارات السابقة؛ الإضافات تستعمل المدخل الرسمي `academyPrerequisites` وتثبت القفل عبر مسارات الخادم الموجودة.

| النظام | التنفيذ البرمجي | نتيجة التحقق |
|---|---|---|
| ربط الدورات السابقة | التحقق من إثبات إنجاز الدورة السابقة وتسجيل الطالب، مع دعم الدورات الطويلة عبر مجاميع تدقيق وإصدارات | اختبار منطقي وخادمي محلي |
| الشهادات والمعادلات | طلب وقرار واعتماد منفصل من مسؤول آخر، تدقيق وبصمة دليل وإلغاء/انتهاء صلاحية | اختبارات اعتماد وفصل أدوار وتلاعب بالإيصال |
| تنبيهات فتح المحتوى | اشتراك اختياري من الطالب، مراجعة أهلية الخادم، وظيفة مجدولة، إشعار خاص مرة واحدة | اختبار محلي لتجنب الإشعار الزائف والمكرر |
| استيراد XLSX | نموذج وسياسات وشروط + قارئ OOXML محمي + معاينة وموافقة ومسودات فقط | اختبارات ضد الماكرو والصيغ والفساد والحجم |
| رسم العلاقات الحر | سحب، تحريك، تكبير، ترتيب، تراجع/إعادة، تخزين شخصي مدقق | اختبار خادمي للتخطيط؛ واجهة Flutter بلا تشغيل فعلي |
| إبطال تقارير الاستيفاء | عهدا إصداري المؤسسة والشعبة في معاملة تغيير الدليل، فحص حراس التقرير عند القراءة والتصدير | اختبار مصدر ومنطق محلي؛ يحتاج Firebase Emulator |

### تغييرات أمن البيانات

- منع القراءة/الكتابة المباشرة للمجموعات الخاصة: `academy_prerequisite_recognitions`, `academy_prerequisite_recognition_audit`, `academy_prerequisite_evidence_epochs`, `academy_prerequisite_evidence_epoch_audit`, `academy_prerequisite_unlock_subscriptions`, `academy_prerequisite_unlock_audit`, `academy_prerequisite_graph_layouts`, `academy_prerequisite_graph_layout_audit`.
- إضافة فهرس المجموعة `academy_prerequisite_unlock_subscriptions` للخدمة المجدولة.
- توحيد بصمات التدقيق في الوحدات الجديدة حتى لا تختلف عند إعادة ترتيب حقول Firestore.
- لا تُقبل درجات اختبار من واجهة الطالب على أنها تحقق شروط، ولا تنشئ إدارة الشهادات درجة رسمية، ولا يفتح المصمم البصري محتوى بمجرد ربط عنصرين.
- تغييرات أدلة التدريب والرسم المعتمد ضمن المسارات الرسمية تُحدث عداد الإبطال في معاملة الحفظ نفسها؛ تقرير الاستيفاء يصبح غير صالح فور تغيّر عداده.

### الملفات الرئيسية

**Backend:**
- `backend/functions/academy_prerequisite_recognitions.cjs`
- `backend/functions/academy_prerequisite_evidence_epoch.cjs`
- `backend/functions/academy_prerequisite_receipt.cjs`
- `backend/functions/academy_prerequisite_xlsx_import.cjs`
- `backend/functions/academy_prerequisite_unlock_notifications.cjs`
- `backend/functions/academy_prerequisite_unlock_callable.cjs`
- `backend/functions/academy_prerequisite_graph_layout.cjs`
- تعديلات في `academy_prerequisite_access`, `academy_prerequisite_transaction`, تقارير الشعب، نتائج الامتحانات، نتائج التدريب، اعتماد الدروس والدورات، التدريب المجزّأ، وغيرها.

**Flutter:**
- `lib/features/academy/academy_prerequisite_graph.dart`
- `lib/features/academy/academy_prerequisites_screen.dart`
- `lib/features/academy/academy_course_progress_screen.dart`

**أمان واختبارات:**
- `firestore.rules`, `firestore.indexes.json`
- `backend/test/academy_prerequisite_v656.test.cjs`
- `backend/integration/academy_prerequisite_rules.emulator.cjs`
- `.github/workflows/academy-prerequisites-v656-quality.yml`

### النتائج والحدود

- `npm run check`: نجاح.
- `npm run postcheck`: نجاح.
- `npm run check:v656`: نجاح.
- `npm test`: **1039 اختبارًا ناجحًا**، منها **18 اختبارًا مخصصًا للإصدار V6.56**، دون فشل.
- حالات الاختبار الجديدة: إنشاء قالب XLSX، رفض الصيغ والماكرو والروابط والفساد، التحقق من بصمات الاعتراف المستقلة، إلغاء اعتماد الاعتراف، عدادات الإبطال، إحداثيات الرسم ومراجعاتها، الاشتراك والتنبيه بلا تكرار، والتحقق من دورة سابقة بعناصر كثيرة.
- التحليل الساكن لاستيرادات Dart والروابط المحلية: يذكر عدد النتائج بعد التحقق في Manifest.
- ملف ZIP وPatch: سلامة وأثر مقارنة بالمصدر السابق في Manifest.

**غير مختبر في هذه البيئة:** Flutter SDK (`flutter analyze`, `flutter test`, web/android build) وFirebase Emulator وCloud Scheduler الحقيقي وFilePicker على الأجهزة. إنشاء CI ليس تقرير نجاح تنفيذ CI.

### ما لم يُدّعَ ضمن هذا الإصدار

- التحقق الآلي من أصالة شهادة لدى جهة خارجية؛ الموجود سير مراجعة داخلية منفصل.
- رسائل Push/SMS فورية؛ الموجود إشعار **داخل التطبيق** بعد اشتراك الطالب ومعالجة مجدولة، قد يتأخر حتى نافذة الجدولة.
- تعديل تعاوني لحظي متعدد المشرفين للرسم، أو استرجاع سياسة منشورة عبر زر تراجع بصري؛ التراجع المضاف يخص توزيع البطاقات فقط.
- ضمان شمول تغييرات تتم خارج المعاملات الرسمية (مثل Admin SDK مخصص أو تعديل يدوي مباشر) في الإبطال؛ يجب حوكمة هذه المداخل وإرفاقها بعدادات الدليل.
- اختبار ضغط مؤسسي حقيقي أو نشر Firebase أو مصادقة إنتاجية مثبتة.

### القرار الهندسي

**V6.56 مصدر متقدم قابل للاختبار وليس إنتاجًا معتمدًا حتى الآن**. استكمال البنود الخمسة في المصدر يقتضي مرحلة إثبات التشغيل الفعلي، وإصلاح ما قد يظهر من تحليل Flutter/Emulator، والتحقق من متطلبات المؤسسة قبل إعلان اكتمال قسم المتطلبات السابقة.
