# التقرير الهندسي V6.177 — 6.177.0+383

## الحالة والاتفاقات
المصدر المباشر SHCA_V6176.zip، بصمة SHA-256: `4e002de328a4ef48d44e9a966d7240aeeee1914e9564ad6a8a65e415db0b5576`. 32 ملفًا جديدًا فعليًا (16 خدمة خلفية، 11 ملف Flutter، 3 ملفات اختبار خلفي ومحاكاة، ملف اختبار Dart، أداة تحقق Windows) و16 ملفًا قائمًا معدلًا. لا حذف لأي ملف سابق. ستة ملفات توثيق وتحقق إضافية لا تحتسب في حجم العمل البرمجي. لم يتحقق البند 17 (50 إضافة و70 تعديلًا). البنود 15 و16 و18 جزئية؛ البند 19 غير متحقق لغياب بيئة Flutter/Dart/Firebase CLI. هذا تطوير وظيفي تراكمي وليس إصدارًا جاهزًا للإنتاج.

## 1. صندوق الإشعارات الموحد
- تطوير الصندوق الحالي وإبقاء العقد السابق `page` (10 سجلات) للعميل القديم. عقد `filteredPage` الجديد 20 سجلًا، تصفية حسب النوع وحالة القراءة، مؤشر مقيد بالمرشحات، ترتيب معرفات الوثائق لا الزمن؛ لا ادعاء بأن الفهرسة زمنية. إجمالي/مقروء/غير مقروء من الاستعلامات التجميعية الخاصة بالمستخدم؛ العدادات غير ذرية ولا تفحص بصمة كل سجل؛ قائمة السجلات تتحقق من الإيصال. الحالات القديمة محفوظة، ومعاينة إقرار القراءة الجماعي حتى 20 سجلًا في معاملة واحدة؛ رفض التكرار والمراجعات القديمة والحساب الآخر، فلا يُعتمد جزء من مجموعة خاطئة.
- ربط تذكيرات التقويم بالصندوق الخاص بعد التحقق من الاشتراك والجدول وسياسة التقويم والحجز. حفظ إشعار واحد حتى دون جهاز FCM، ومع منع تكراره عند إعادة محاولة FCM، بمفتاح محدد من سجل المهمة. الاشتراك القديم هو أساس التذكير ولا يوجد استرجاع تاريخي للإشعارات المفقودة. لا يُلغي الإشعار المحفوظ إذا تغير الجدول لاحقًا؛ تعرض الشاشة وقتًا محفوظًا لا إثبات استمرار الموعد. التحقق من التسجيل الحي قبل المعاملة، وليس تحقق Auth/Firestore ذريًا. لا يجري إرسال التذكير عبر قائمة الإرسال العامة الثانية.
- إيصالات الإشعارات الجديدة v2 تعتمد ترتيب مفاتيح ثابتًا؛ التوافق مع v1 وترتيب الحقول السابق. إعادة استخدام المصدر الأصلي للواجبات والإنجازات والتنبيهات التدريبية والمتطلبات. تحديث اختبار الإيصال السابق ليتحقق من البصمة الجديدة، وليس إلغاء اختبار الأمان. لا حذف للتدقيق.
- واجهة صندوق RTL ثلجية بمكونات إحصاء وتصفية واختيار وقراءة جماعية، وربطها من التقويم وشاشة الإنجاز. حارس حساب وإلغاء نتائج الطلب عند تغيّر الحساب.

## 2. قنوات التعلم: الهاتف والبريد
- سياسة مؤسسة مستقلة عن التقويم، معطلة افتراضيًا لكل قناة. أدوار طالب ومعلم وإدارة، رقم مراجعة، سبب التعديل، تدقيق. الحفظ وإعادة التمكين لا يسمحان بالإشعارات التي سبقت بدء التمكين أو تغيير مجموعة الأدوار. لا تفويض إداري مستقل، مدير المنصة فقط.
- موافقة منفصلة لكل مستخدم وقناة، من حسابه الموثق. البريد هو البريد الموثق لدى Firebase Auth فقط، تحفظ بصمته لا العنوان في سجل الموافقة، وتغيير البريد يتطلب تأكيدًا جديدًا. لا يرسل شيء إن لم توجد موافقة سارية منذ إنشاء المهمة أو تغيرت المؤسسة/الدور أو تم تعطيل الحساب. قراءة الإشعار قبل الإرسال تمنع الإرسال. إيقاف القنوات لا يحذف الإشعارات الداخلية.
- سجلان محددا المعرف لكل إشعار تعليمي جديد غير تقويمي في معاملة إنشاء الإشعار (الهاتف والبريد)، حتى لو كانت القنوات غير مفعلة؛ يزيد ذلك تكلفة الكتابة ويحتاج تقييمًا تشغيليًا. لا ترحيل للإشعارات القديمة. القناة العامة لا ترسل نصوصًا أكاديمية أو نتائج أو معرفات دورات إلى المزود. لا يتلقى المستخدم سوى تنبيه عام لفتح التطبيق. لكل قناة عامل كل دقيقتين، 20 مهمة/دورة بأربع مهام متوازية، حجز دقيقتين، ثلاث محاولات بانتظار متزايد، صلاحية ست ساعات. إعادة تحقق من الهوية والسياسة والموافقة والحجز قبل الإرسال. ليست المعاملة ذرية مع المزود؛ قد يصل إشعار عام بعد سحب الموافقة بلحظات أو يتكرر FCM بعد انقطاع الرد، ولا ادعاء بوصوله النهائي.
- إعادة استخدام ربط FCM الآمن مع التقويم وسقف الأجهزة الحالي، السماح بالتسجيل بموافقة التعلم حتى لو أوقف التقويم، وإزالة جهاز تؤثر على النظامين. التحديث التلقائي للرمز في الشاشة المفتوحة فقط، وليس عاملًا عامًا دائمًا. لا مزامنة حية مُختبرة.
- البريد يستخدم `POST https://api.resend.com/emails` مع مفتاح idempotency ثابت حسب المهمة، ومهلة 10 ثوانٍ وبيانات عامة. مرجع المزود: https://resend.com/changelog/idempotency-keys . يحتاج تهيئة عنوان مرسل موثق ومفتاح API في Secret Manager باسم `SHCA_NOTIFICATION_EMAIL_API_KEY` وبيئة `SHCA_NOTIFICATION_EMAIL_FROM` على الخادم؛ لا تضع الأسرار في التطبيق أو ZIP. إن لم تهيئ البريد انشر الوظائف الأخرى انتقائيًا ولا تنشر عامل البريد حتى تتوفر التهيئة. قد تكون الخدمة مدفوعة. لا إرسال حي ولا ضمان التسليم إلى صندوق البريد؛ accepted يعني قبول المزود فقط. لا توجد معالجة Webhooks للارتداد أو الشكاوى. الموافقة على إرسال البريد تتضمن نقل عنوان البريد إلى المزود عند تنفيذ الإرسال؛ راجع الخصوصية والامتثال قبل النشر.
- تنظيف مجدول كل ساعة: إغلاق المهام المنتهية (حتى عند عدم نشر عامل إحدى القنوات) وحذف سجلات الإرسال النهائية بعد 30 يومًا، 100 سجل لكل مرحلة. لا حذف للإشعارات أو الأدلة. السجلات الفاسدة قد تعيق الطابور عند تراكمها؛ لا توجد مراجعة آلية لهذه السجلات. لا قياس للحمل المؤسسي الكبير.

## 3. الرقابة والواجهات
- شاشة تفضيلات المستخدم وإدارة الأجهزة (الموافقة، التسجيل، الإزالة). شاشة إدارية لسياسة القنوات وتقرير الحالات لكل مؤسسة. شاشة مراقبة التقويم (الطابور والمستحق والمتقادم والتذكيرات الداخلية). التجميع لا يكشف رموز الأجهزة أو البريد أو معرفات المستخدمين. تقارير القنوات لا تمثل أحداثًا ثابتة بعد التنظيف. عزل البيانات وقواعد منع الوصول المباشر إلى المجموعات الثلاث وفهارس الاستعلامات. لا اختبارات حية لقواعد Firestore.
- إضافة أربع حالات اختبار Dart (اثنتان Widget)، وأداة Windows `tools/VERIFY_V6177_WINDOWS.ps1`:
  `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6177_WINDOWS.ps1 -BuildApk`
  لإطلاقه على جهاز: أضف `-RunDevice -DeviceId <DEVICE_ID>` بعد `flutter devices`. لم تتوفر الأدوات في هذه البيئة، ولم تُنفذ الاختبارات أو البناء أو المراجعة البصرية. يجب تحديث الخادم والفهارس والتطبيق معًا؛ اختبر على مشروع Firebase تجريبي مع موافقة صريحة ومرسل اختبار.

## 4. نتائج التحقق الفعلية
- 1932 اختبار Node ناجحًا، صفر فشل أو إلغاء أو تخطٍ، 200 ملف اختبار مشغل منفردًا. 21 اختبارًا جديدًا مقارنة بـV6.176، 90 حالة مركزة ناجحة (تشمل 14 حالة إرسال جديدة). اختبار البريد عبر fetch محقون واختبار FCM بمحاكاة، لا إرسال خارجي فعلي. فحص صياغة 408 ملفات CJS في backend/functions ناجح. اختبارات الواجهة مكتوبة وغير منفذة. لا APK، لا Firebase Emulator، لا فحص أداء حي.

## 5. ما أُغلق وما بقي
تم دمج الصندوق الداخلي وتذكيرات التقويم وإقرار القراءة والتصفية، وبناء مسار برمجي لقنوات الإرسال العامة والتفضيلات والموافقة والاحتفاظ؛ تظل مرحلة التهيئة والتشغيل الفعلي للمزودين واختبار الواجهات غير منجزة. التنبيهات الخارجية الجديدة تقتصر على إشعارات التعلم الموثقة، وليست مركزًا لكل أحداث المنصة أو الحوادث الإدارية. لم تُنجز في هذه الدفعة الأنظمة الكبيرة الأخرى مثل الترحيل التاريخي المؤسسي، التفويض المستقل، توقيع PDF، النسخ الخارجية، واستوديو التصميم العام. لا ادعاء باستيفاء البنود التسعة عشر.

## الملفات القائمة المعدلة (16)
- `backend/functions/academy_calendar_device_binding.cjs`
- `backend/functions/academy_calendar_push.cjs`
- `backend/functions/academy_calendar_push_transaction.cjs`
- `backend/functions/academy_learning_inbox_logic.cjs`
- `backend/functions/academy_learning_inbox_transaction.cjs`
- `backend/functions/index.cjs`
- `backend/test/academy_calendar_push_transaction.test.cjs`
- `backend/test/academy_lesson_completion.test.cjs`
- `backend/test/academy_training_assignments.test.cjs`
- `firestore.indexes.json`
- `firestore.rules`
- `lib/features/academy/academy_calendar_connect_screen.dart`
- `lib/features/academy/academy_learning_completion_screen.dart`
- `lib/features/academy/academy_learning_inbox_screen.dart`
- `lib/features/administration/foundation_operations_console.dart`
- `pubspec.yaml`

## الملفات الجديدة (32)
- `backend/functions/academy_calendar_delivery_monitor.cjs`
- `backend/functions/academy_calendar_inbox_bridge.cjs`
- `backend/functions/academy_learning_delivery_authorize.cjs`
- `backend/functions/academy_learning_delivery_callable.cjs`
- `backend/functions/academy_learning_delivery_channels.cjs`
- `backend/functions/academy_learning_delivery_cleanup.cjs`
- `backend/functions/academy_learning_delivery_devices.cjs`
- `backend/functions/academy_learning_delivery_lease.cjs`
- `backend/functions/academy_learning_delivery_policy.cjs`
- `backend/functions/academy_learning_delivery_preferences.cjs`
- `backend/functions/academy_learning_delivery_record.cjs`
- `backend/functions/academy_learning_delivery_report.cjs`
- `backend/functions/academy_learning_delivery_worker.cjs`
- `backend/functions/academy_learning_inbox_batch.cjs`
- `backend/functions/academy_learning_inbox_filters.cjs`
- `backend/functions/academy_learning_notice_digest.cjs`
- `backend/test/academy_calendar_delivery_monitor.test.cjs`
- `backend/test/academy_learning_delivery.test.cjs`
- `backend/test/helpers/learning_delivery_fixture.cjs`
- `lib/features/academy/academy_learning_delivery_settings_screen.dart`
- `lib/features/academy/inbox/learning_delivery_devices_card.dart`
- `lib/features/academy/inbox/learning_delivery_preferences_card.dart`
- `lib/features/academy/inbox/learning_delivery_preferences_model.dart`
- `lib/features/academy/inbox/learning_delivery_settings_client.dart`
- `lib/features/academy/inbox/learning_inbox_client.dart`
- `lib/features/academy/inbox/learning_inbox_model.dart`
- `lib/features/academy/inbox/learning_inbox_summary.dart`
- `lib/features/academy/inbox/learning_inbox_tile.dart`
- `lib/features/administration/foundation_calendar_delivery_monitor_screen.dart`
- `lib/features/administration/foundation_learning_delivery_screen.dart`
- `test/v6177_learning_delivery_test.dart`
- `tools/VERIFY_V6177_WINDOWS.ps1`
