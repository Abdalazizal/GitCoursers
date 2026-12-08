# حالة التنفيذ ونقطة الاستئناف

**آخر تحديث:** 2026-12-08.
**الفرع:** `claude/project-review-functions-7t1oak`.

## أين توقف التنفيذ

اكتملت المرحلة 8 فوق المرحلة 7، دون رجوع لأي نسخة سابقة: أول 50 نظامًا في المحفظة منجزة بأدلة قبول آلية تعرضها شاشة المحفظة، والقبول البشري منفصل كما هو (`PORTFOLIO_FIRST50_ACCEPTANCE_AR.md`). وشملت المرحلة 7 قبلها: راحة العين على الهاتف (شريط العنوان، والزر العائم، والشبكات المتساوية، ورسائل الخطأ العربية)، ومشاريع ويندوز ولينكس وmacOS وiOS مع بنائها في GitHub، وشاشة دخول تشرح حالتها على كل منصة. لا عمل نصف منجز في الكود، وكل التغييرات مودعة ومدفوعة. حالة كل محور من المحاور الـ45 في `D3_AXES_STATUS.md`.

| البند | الحالة |
|---|---|
| التحليل والتنسيق | نظيف |
| الاختبارات | Flutter 2838 نجح و0 فشل (وتخطٍّ مقصود لأداة التصوير)، منها 81 اختبار قبول للمحفظة. والخادم 2645/2645. والمحاكي 47/47 في المرحلة 7، والقواعد لم تتغير بعدها |
| عرض كل الشاشات القابلة للبناء | 193/193 في أربعة أوضاع (هاتف بنص كبير، ولوحي داكن، وإتاحة، وأكبر اختيارات المكونات)، وبلا أي نص خطأ تقني |
| ضغط الأزرار داخل كل شاشة | 193/193 شاشة بلا خطأ بعد ضغط 508 أزرار |
| نموذج الذكاء الاصطناعي على الجهاز | 86% أولًا، 96% ضمن ثلاثة، على جمل لم يرها (`AI_MODEL_REPORT.md`) |
| المراجعة الثابتة | 0 ملاحظة في كل القواعد |
| تغطية الخط | كل رمز ظاهر في الخط المضمَّن، عدا عشرة استثناءات مسماة (`tool/audit/glyph_coverage.py`) |
| أدلة قبول المحفظة | 50 نظامًا، و157 مرجع اختبار في 64 ملفًا، يحرسها `test/portfolio/acceptance_registry_test.dart` |
| بناء الويب | ناجح (المرحلة 8) |
| بناء لينكس سطح المكتب | ناجح هنا في المرحلة 8، وشُغّل على شاشة افتراضية حتى الرئيسية |
| بناء أندرويد | ناجح في المرحلة 8 (43.0 / 42.3 / 44.9 م.ب)، موقّع بمفتاح التصحيح للتجربة. صار المشروع يقرأ مفتاح النشر من `android/key.properties` أو من أسرار GitHub متى وُجد |
| تفقد المتصفح | 134/134 بالمقاسين بلا خطأ: `delivery/v6206/phase7/functional_sweep_p7/` |
| القائمة | 134/134 تفتح وظيفة أو مدخلًا حقيقيًا |
| المنصات الأخرى | في GitHub على `9e8ad31` نجح كل شيء: ويندوز، ولينكس، والويب، وأندرويد، وmacOS، وiOS دون توقيع، والتحليل والاختبارات (`TEST_RESULTS.md`) |
| تصوير الشاشات بمقاس الهاتف | 194 شاشة: `delivery/v6206/phase7/visual/` |

## خط الإيداعات

| المرحلة | من | إلى |
|---|---|---|
| النسخة الأصلية المستلمة (نقطة استعادة) | — | `a56709e` |
| الأمر الأول | `a56709e` | `8b92672` |
| الأمر الثاني (المرحلة 2) | `8b92672` | `b530d75` |
| استكمال المتبقي (المرحلة 3) | `b530d75` | `925cfad` |
| مراجعة الشاشات والأمر الثالث (المرحلة 4) | `925cfad` | `3173f70` |
| التوحيد والذكاء الاصطناعي (المرحلة 5) | `3173f70` | `0f1b2f7` |
| استوديو المكونات (المرحلة 6) | `0f1b2f7` | `891753d` |
| راحة العين وكل المنصات وتسجيل الدخول (المرحلة 7) | `891753d` | `455294a` |
| إنجاز أول 50 نظامًا في المحفظة بأدلة قبول آلية (المرحلة 8) | `455294a` | رأس الفرع |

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
13. لبناء أندرويد في بيئة لا يصل فيها Gradle إلى Maven Central مباشرة: سكربت تهيئة في `~/.gradle/init.d/` يضيف مرآة Google لكل المشاريع عدا `flutter_tools` (انظر `TEST_RESULTS.md`). لا يُضاف إلى المستودع. وإن رد Maven Central برمز 429 (تجاوز حد الطلبات) فأعد البناء بعد قليل دون تغيير شيء، كما حدث في المرحلة 8.
14. **شريط عنوان جديد:** `AcademyAppBar` بدل `AppBar`، بالمعاملات نفسها. الأيقونة التي يمكن نقلها إلى «المزيد» تحتاج `tooltip`، لأنه يصير نص العنصر في القائمة.
15. **قائمة جديدة فيها زر عائم:** `floatingActionButton: autoHideFab(...)`. وصف أزرار أو بطاقات: `HorizonFlow`، وبطاقة معلومة: `HorizonInfoChip`. شاشة قديمة: `python3 tool/audit/apply_phase7_layout.py`.
16. **خطأ يُعرض للمستخدم:** `describeError(e)` من `lib/core/errors/academy_error_text.dart`، لا `'$e'`. شاشة قديمة: `python3 tool/audit/apply_error_text.py` ثم `--whole`. اختبار العرض يفشل إن ظهر نص تقني.
17. **تصوير الشاشات بمقاس الهاتف:**
    ```
    flutter test test/visual_shots_test.dart --dart-define=SHOTS=ALL --dart-define=SHOTS_PAGES=1 --dart-define=SHOTS_OUT=build/shots/X
    ```
    ثم `python3 tool/audit/shots_sheet.py OUT.jpg IMG...` لوضع اللقطات جنبًا إلى جنب. لتصوير شاشات محددة: `SHOTS=Name1,Name2`.
18. **المنصات:** `config/README_AR.md` لملف الإعداد. والبناء لكل المنصات في `.github/workflows/shca_multiplatform_builds.yml`، ويأخذ الإعداد من السر `FIREBASE_CONFIG_JSON`، ومفتاح أندرويد من أسرار `ANDROID_*`.
19. **أدلة قبول المحفظة (المرحلة 8):** اختبار قبول جديد لنظام من الأنظمة الخمسين يُوضع في `test/portfolio/`، ثم يُضاف اسمه الحرفي إلى النظام في `tool/audit/build_portfolio_acceptance.py`، ثم `python3 tool/audit/build_portfolio_acceptance.py && flutter test test/portfolio/`. السجل الناتج `assets/data/portfolio_acceptance_first50.json` تقرؤه شاشة المحفظة. التقرير في `PORTFOLIO_FIRST50_ACCEPTANCE_AR.md`.
20. **رمز جديد في نص ظاهر:** شغّل `python3 tool/audit/glyph_coverage.py` (يحتاج `pip install fonttools`). الرمز الذي لا يحويه الخط المضمَّن يظهر مربعًا فارغًا حيث لا يوجد خط بديل، فاستعمل أيقونة بدلًا منه.

## الأعمال المتبقية (بالأولوية المقترحة)

1. **نشر تجريبي على Firebase:** مشروع staging، ونشر القواعد والدوال (منها إجراء `feature` في النقاش، ووضعا `summarize` و`practice` في المساعد، و`academyPrivateMessages`)، ثم اختبار E2E للطالب والمعلم والمدير.
2. **مزود Claude لمساعد الدرس** إن وافق صاحب المشروع (الملف الحالي مبني على مزود آخر).
3. **مزود الذكاء الاصطناعي:** السر `OPENAI_API_KEY` والنموذج `LEARNING_HALL_AI_MODEL`، ثم تجربة الإجابة والملخص والأسئلة المولّدة على درس حقيقي.
4. **تجارب جهاز:** قفل البصمة والوجه، والإشعارات، والأداء، وقارئ الشاشة (TalkBack).
5. **إعادة تصميم بصري يدوي** للشاشات الأكثر استخدامًا، بعد قياس استخدام حقيقي. الأساس الآلي (عرض بلا فيضان، وإتاحة، وحقول) مستوفى.
6. **محرر أدوار مخصصة:** قرار أمني، لأنه يغيّر نموذج الصلاحيات.
7. **مراجعة ترخيص Syncfusion** قبل أي نشر تجاري (`D3_TECHNOLOGY_EVALUATION.md`).
8. **توقيع النشر لأندرويد:** صار المشروع يقرأ مفتاح النشر من `android/key.properties` (خارج المستودع)، أو من أسرار `ANDROID_*` في GitHub. دون المفتاح تُوقَّع الحزم بمفتاح التصحيح، وهي للتجربة فقط. يبقى إنشاء مفتاح النشر وحفظه عند صاحب المشروع.
9. **ربط Firebase بكل المنصات:** ضع محتوى `config/firebase.json` في السر `FIREBASE_CONFIG_JSON` (الخطوات في `config/README_AR.md`)، ثم جرّب الدخول على كل منصة.
10. **لينكس سطح المكتب:** الحسابات غير متاحة عليه، لأن حزم Firebase لا تدعمه. يعمل التطبيق عليه محليًا. لدعم الحسابات يلزم مسار دخول عبر REST أو عبر المتصفح.
11. **ما بقي من المجموعات على `Wrap`:** المجموعات المختلطة (أزرار مع نص أو عناصر مخصصة). تُراجع يدويًا بلقطات الهاتف.
