# حالة التنفيذ ونقطة الاستئناف

**آخر تحديث:** 2026-11-29.
**الفرع:** `claude/project-review-functions-7t1oak`.

## أين توقف التنفيذ

اكتملت المرحلة 6 (استوديو المكونات: التحكم الكامل في شكل كل زر وبطاقة وصف وحقل وشارة وخط في كل الشاشات) فوق المرحلة 5، دون رجوع لأي نسخة سابقة. لا عمل نصف منجز في الكود، وكل التغييرات مودعة ومدفوعة. حالة كل محور من المحاور الـ45 في `D3_AXES_STATUS.md`.

| البند | الحالة |
|---|---|
| التحليل والتنسيق | نظيف |
| الاختبارات | Flutter 2736/2736، والخادم 2645/2645، والمحاكي 47/47 |
| عرض كل الشاشات القابلة للبناء | 192/192 في أربعة أوضاع (هاتف بنص كبير، ولوحي داكن، وإتاحة، وأكبر اختيارات المكونات) |
| ضغط الأزرار داخل كل شاشة | 192/192 شاشة بلا خطأ بعد ضغط 516 زرًا |
| نموذج الذكاء الاصطناعي على الجهاز | 86% أولًا، 96% ضمن ثلاثة، على جمل لم يرها (`AI_MODEL_REPORT.md`) |
| المراجعة الثابتة | 0 ملاحظة في كل القواعد |
| بناء الويب | ناجح |
| بناء أندرويد | ناجح في المرحلة 5 (42.5 / 41.8 / 44.5 م.ب؛ حزم التسليم موقعة للتجربة؛ لا توقيع نشر في المشروع). قبلها: arm64-v8a ‏(41.9MB) وarmeabi-v7a ‏(41.2MB) وx86_64 ‏(43.8MB) في 3:44 دقيقة |
| تفقد المتصفح | `delivery/v6206/phase6/functional_sweep_p6/` (سطح المكتب والهاتف) |
| القائمة | 134/134 تفتح وظيفة أو مدخلًا حقيقيًا |

## خط الإيداعات

| المرحلة | من | إلى |
|---|---|---|
| النسخة الأصلية المستلمة (نقطة استعادة) | — | `a56709e` |
| الأمر الأول | `a56709e` | `8b92672` |
| الأمر الثاني (المرحلة 2) | `8b92672` | `b530d75` |
| استكمال المتبقي (المرحلة 3) | `b530d75` | `925cfad` |
| مراجعة الشاشات والأمر الثالث (المرحلة 4) | `925cfad` | `3173f70` |
| التوحيد والذكاء الاصطناعي (المرحلة 5) | `3173f70` | `0f1b2f7` |
| استوديو المكونات (المرحلة 6) | `0f1b2f7` | رأس الفرع |

التفاصيل في `CHANGE_MANIFEST.json`.

## كيف تُستأنف أي متابعة

1. `git checkout claude/project-review-functions-7t1oak && git pull`.
2. البيئة: Flutter 3.47 / Dart 3.13، وNode 22 للخادم، وfirebase-tools وJava لاختبارات المحاكي.
3. بعد أي تعديل:
   - `dart format lib test integration_test`
   - `flutter analyze`
   - `flutter test`
   - `cd backend && npm run check && npm run postcheck && npm test && npm run test:rules`
4. لا تشغّل `flutter test` و`flutter build` معًا: البناء المتزامن أفسد `GeneratedPluginRegistrant` في المرحلة الأولى.
5. أعد توليد المصفوفات:
   - `python3 tool/audit/generate_matrices.py` (يحتاج Node لتحميل وحدة الخادم)
   - `python3 tool/audit/screen_review.py` (المراجعة الثابتة)
   - `python3 tool/audit/gen_screen_smoke.py && flutter test test/v6207_screen_smoke_test.dart && python3 tool/audit/directive3_matrices.py` (اختبار العرض ومصفوفات الأمر الثالث)
6. أعد التفقد في المتصفح:
   - `flutter build web --release`
   - `(cd build/web && python3 -m http.server 8765 &)`
   - `cd tool/functional_sweep && node sweep.cjs OUT && python3 classify.py OUT`
7. داخل معاملات الخادم استخدم `txAll` من `backend/functions/tx_all.cjs` بدل `Promise.all`.
8. عنصر قائمة له شاشة حقيقية يُربط في `lib/features/home/home_section_links.dart` ثم في `_linkedScreen` داخل `home_screen.dart`، ويُضاف إلى اختبار `v6206_section_links_test.dart` بمعرّفه وعنوانه.

9. نموذج حوار جديد فيه حقول نص: لُفّه في `DiscardChangesGuard` (أو شغّل `python3 tool/audit/apply_discard_guard.py`). وشاشة جديدة تستدعي Firebase عند إنشائها: ضعها خلف `CloudRequired`، وإلا فشل اختبار العرض.
10. شاشة جديدة: تُضاف آليًا إلى اختباري العرض والضغط إذا كانت معاملاتها من الأنواع المعروفة في `tool/audit/gen_screen_smoke.py` (أضف نوعًا جديدًا إلى `VALUES` أو `FIELD_VALUES`). قائمة منسدلة جديدة: `AcademyDropdownFormField`. حالة فارغة: `HorizonInlineEmpty`. استدارة: `AcademyDesignMetrics.scaled(context, N)`.
11. لون أو شكل جديد لمكوّن: أضِفه إلى `ComponentStyle` (`lib/app/component_style.dart`) واقرأه في `_buildTheme` داخل `appearance.dart`، ثم أضف اختياره في `ComponentStudio`. شارات الأيقونات كلها عبر `HorizonIconBadge`.
12. لتحسين نموذج الذكاء الاصطناعي: أضف عبارات إلى `tool/ai/intent_data.py` (التدريب في `TRAIN`، ولا تلمس `FINAL_TEST`) ثم `python3 tool/ai/train_intent_model.py`، ثم `flutter test test/v6207_intent_model_test.dart`.
13. لبناء أندرويد في بيئة لا يصل فيها Gradle إلى Maven Central مباشرة: سكربت تهيئة في `~/.gradle/init.d/` يضيف مرآة Google لكل المشاريع عدا `flutter_tools` (انظر `TEST_RESULTS.md`). لا يُضاف إلى المستودع.

## الأعمال المتبقية (بالأولوية المقترحة)

1. **نشر تجريبي على Firebase:** مشروع staging، ونشر القواعد والدوال (منها إجراء `feature` في النقاش، ووضعا `summarize` و`practice` في المساعد، و`academyPrivateMessages`)، ثم اختبار E2E للطالب والمعلم والمدير.
2. **مزود Claude لمساعد الدرس** إن وافق صاحب المشروع (الملف الحالي مبني على مزود آخر).
3. **مزود الذكاء الاصطناعي:** السر `OPENAI_API_KEY` والنموذج `LEARNING_HALL_AI_MODEL`، ثم تجربة الإجابة والملخص والأسئلة المولّدة على درس حقيقي.
4. **تجارب جهاز:** قفل البصمة والوجه، والإشعارات، والأداء، وقارئ الشاشة (TalkBack).
5. **إعادة تصميم بصري يدوي** للشاشات الأكثر استخدامًا، بعد قياس استخدام حقيقي. الأساس الآلي (عرض بلا فيضان، وإتاحة، وحقول) مستوفى.
6. **محرر أدوار مخصصة:** قرار أمني، لأنه يغيّر نموذج الصلاحيات.
7. **مراجعة ترخيص Syncfusion** قبل أي نشر تجاري (`D3_TECHNOLOGY_EVALUATION.md`).
8. **توقيع النشر لأندرويد:** المشروع بلا `signingConfig` للإصدار، فحزم `--release` تخرج غير موقعة. أضف مفتاح النشر عبر `android/key.properties` (خارج المستودع). حزم التسليم الحالية موقعة بمفتاح التصحيح للتجربة فقط.
