# تقرير V6.175 — 6.175.0+381 (تسليم جزئي)

## المصدر وحجم العمل
المصدر المباشر SHCA_V6174.zip، بصمة SHA-256: `57e03d90d0449eeeb674cde281c103b39e3d09b60852f0f2d545276e716a182d`.
تعديل 11 ملفًا قائمًا وإضافة 16 ملفًا برمجيًا واختباريًا وأداة تحقق. لا حذف. لم يتحقق شرط 50 إضافة و70 تعديلًا من الاتفاقية 17، ولا يُعتبر الإصدار مستوفيًا للاتفاقيات التسع عشرة.

## المساعد التعليمي: البحث المحلي وحوكمة المزود
- إضافة سياسة مستقلة لكل مؤسسة، افتراضيًا يحافظ مسار المزود الخارجي على تمكينه السابق بشرط السماح في سياسة الدرس وموافقة الطالب وإعداد المفتاح. البحث المحلي مفعّل افتراضيًا تحت ضوابط الدرس والتسجيل نفسها. الحد الخارجي 8 يوميًا لكل طالب (1–30)، 1000 للمؤسسة (1–10000)، البحث المحلي 30 لكل طالب (1–100)، وسقف محلي مؤسسي ثابت 10000. لا تخزين للسؤال أو الإجابة أو المقاطع في عدادات الاستخدام. أيام UTC. عداد المؤسسة الخارجي الجديد لا يشمل الاستدعاءات التي سبقت نشره. الاستعلامات المرفوضة قبل الحجز لا تُحتسب، والحجز قبل اتصال المزود يحتسب حتى لو فشل الاتصال أو أُبطل الرد. الإحصاءات ليست فاتورة فعلية.
- حفظ السياسة ومراجعتها وسجل التدقيق ذريًا؛ تاريخ مراجعات بالبصمة واستعادة بمراجعة جديدة؛ لا تعديل مباشر من العميل. تظل سلطة التعديل لمدير المنصة، وليست تفويضًا مستقلًا لمدير المؤسسة. لم تُضف آلية تنظيف العدادات أو إدراج هذه السياسة في نسخ السياسات الموحدة. تحقق من المعرف والانتماء، لا تحقق مستقل من وجود مستند المؤسسة في خدمات الإدارة الجديدة.
- البحث المحلي مستقل عن مفتاح OpenAI ويعيد المقاطع المطابقة فقط، وليس إجابة مولدة. المسار الخارجي يعيد التحقق من الجلسة وسياسة المؤسسة ومراجعة الدرس والمقاطع قبل/بعد الاتصال بحسب المسار؛ لا يمكن إلغاء طلب وصل بالفعل للمزود ولا يوجد ضمان ذري بين Firestore وAuth والمزود. إعداد المفتاح `OPENAI_API_KEY` واسم النموذج `LEARNING_HALL_AI_MODEL` مطلوبان للخارجي؛ لم يُجر اتصال خارجي حي. لا يدعي النظام صحة الاستشهادات أو درجة رسمية.
- إعادة بناء شاشة المساعد بالتصميم الثلجي، اختيار الوضع المحلي أو الخارجي، موافقة صريحة، عرض الحصة والمصادر، إخفاء البيانات عند تغيير الحساب. شاشة إدارة جديدة للحصص وتاريخ السياسة والاستخدام 7/14/30 يومًا.

## الإفادات: توقيع حزمة مشاركة مؤقتة
- Ed25519 بتوقيع فعلي باستخدام Node crypto. الحزمة تحتوي حقول الإفادة الموثقة وبصمة رمز المشاركة وتاريخ التوقيع والانتهاء وبصمة المفتاح. تحمل الحزمة رمز مشاركة سريًا؛ لا تُعد إثبات هوية أو اعتمادًا رسميًا ولا توقيع PDF دائمًا أو توقيعًا قانونيًا. لا تخزين للمفتاح الخاص أو الرمز الخام أو الحزمة الموقعة في قاعدة البيانات. إنشاء الحزمة يستخدم حصة الرموز الحالية ومعاملة الإصدار نفسها. التحقق من الحزمة يتم في الخادم عبر التوقيع والمفتاح المكوّن ورمز المشاركة والسريان الحالي والأدلة. التجميد وإبطال الرمز وانتهاء صلاحيته تظل فعالة. مسار التحقق العادي القديم محفوظ. لا يوجد ماسح كاميرا أو بوابة عامة أو تحقق أوفلاين مستقل.
- التهيئة: على خادم موثوق، أنشئ مفتاح Ed25519 (مثل `openssl genpkey -algorithm ED25519 -out private.pem`) واحم المفتاح الخاص. اجعل سر Firebase `SHCA_CERTIFICATE_ED25519_PRIVATE_KEY` محتوى PEM، واجعل `SHCA_CERTIFICATE_ED25519_PUBLIC_KEY` بيئة الخادم هي SPKI DER public key مشفر base64، مثل `openssl pkey -in private.pem -pubout -outform DER | openssl base64 -A`. لا تضع المفتاح الخاص في التطبيق أو Git أو ZIP. لم تُنشأ مفاتيح إنتاج ضمن التسليم. مفتاح نشر واحد؛ تدويره يرفض التوقيعات السابقة، لا إدارة مفاتيح متعددة أو KMS حاليًا. التحقق من المفتاح الحي وتطابق العام/الخاص قبل الحجز. QR يبقى رمز المشاركة العادي وليس الحزمة الموقعة. نسخ الحزمة الموقعة منفصل.

## التحقق
- الاختبارات المركزة: 75 حالة ناجحة (12 جديدة)، صفر فشل، في بيئة محاكاة Firestore، مع اختبارات Ed25519 حقيقية. فحص صياغة 11 ملفًا خلفيًا متأثرًا ناجح. تشغيل المجموعة الكاملة انقطع بالمهلة بعد 1290 حالة ناجحة ظاهرة دون فشل ظاهر، ولا توجد خلاصة نهائية. إعادة المحاولة على جزء لاحق انتهت بالمهلة أيضًا. لا يجوز استنتاج نجاح المجموعة الكاملة من النتائج الجزئية. لم تُشغّل اختبارات Dart الأربعة الجديدة. Flutter وDart وFirebase CLI وPowerShell غير متوفرة؛ DNS لم يتمكن من حل عنوان تنزيل Flutter. لا APK ولا نشر ولا تشغيل مرئي أو اختبار Firebase حي. أداة Windows `tools/VERIFY_V6175_WINDOWS.ps1` تجمع سجلات Flutter وتوقف عند الخطأ وتتيح بناء APK وتشغيل جهاز اختياريًا؛ لم تُشغّل هنا. لا تتضمن مفاتيح أو إعدادات إنتاج. يلزم تحديث الخادم والتطبيق معًا.

## أوامر التحقق على Windows
من جذر المشروع: `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\VERIFY_V6175_WINDOWS.ps1 -BuildApk`؛ وللتشغيل على جهاز فعلي أضف `-RunDevice -DeviceId <DEVICE_ID>` بعد تحديد الجهاز عبر `flutter devices`. اختبر عرض الشاشات الجديدة، ورفض تبديل المؤسسة والحساب، والبحث المحلي دون مفتاح، وحجز الحصص، وإبطال الرمز الموقع، وأعد اختبار التنقل والتجاوب. البناء وحده لا يكفي لقبول الإنتاج.

## المتبقي المرتبط بهذه الدفعة
إدارة مفاتيح مؤسسية مستقلة، توقيع PDF/ماسح QR/بوابة عامة بضوابط خصوصية، تشغيل مزود AI حي، تقارير الاستخدام الفعلي وفوترة المزود واحتفاظ العدادات، والتفويض والاختبارات التشغيلية. لم أستكمل بقية مسارات الترحيل الشامل والإشعارات والنسخ الاحتياطي والتصميم الكامل. هذه الدفعة لا تحقق الحد العددي ولا التحقق التشغيلي في الاتفاقية.

## الملفات القائمة المعدلة (11)
- `backend/functions/academy_completion_certificate_registry.cjs`
- `backend/functions/academy_learning_hall_assistant.cjs`
- `backend/functions/academy_learning_hall_assistant_transaction.cjs`
- `backend/functions/index.cjs`
- `backend/test/academy_learning_hall_v664.test.cjs`
- `backend/test/phase_9_10_v6159.test.cjs`
- `firestore.rules`
- `lib/features/academy/academy_completion_certificate_screen.dart`
- `lib/features/academy/learning_hall_assistant_screen.dart`
- `lib/features/administration/foundation_operations_console.dart`
- `pubspec.yaml`

## الملفات الجديدة (16)
- `backend/functions/academy_assistant_budget.cjs`
- `backend/functions/academy_assistant_control_callable.cjs`
- `backend/functions/academy_assistant_policy.cjs`
- `backend/functions/academy_assistant_usage.cjs`
- `backend/functions/academy_certificate_signature.cjs`
- `backend/functions/academy_certificate_signature_callable.cjs`
- `lib/core/academy/academy_signed_certificate_payload.dart`
- `lib/features/academy/assistant/assistant_cloud_client.dart`
- `lib/features/academy/assistant/assistant_policy_model.dart`
- `lib/features/academy/assistant/assistant_result_model.dart`
- `lib/features/academy/assistant/assistant_result_panel.dart`
- `lib/features/administration/assistant/assistant_usage_panel.dart`
- `lib/features/administration/foundation_assistant_control_screen.dart`
- `test/v6175_assistant_policy_model_test.dart`
- `test/v6175_signed_certificate_payload_test.dart`
- `tools/VERIFY_V6175_WINDOWS.ps1`
