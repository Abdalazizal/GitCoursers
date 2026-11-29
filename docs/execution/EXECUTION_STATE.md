# حالة التنفيذ ونقطة الاستئناف

**آخر تحديث:** 2026-11-29.
**الفرع:** `claude/project-review-functions-7t1oak`.

## أين توقف التنفيذ

اكتملت المرحلة 3 (استكمال المتبقي) فوق المرحلة 2 دون رجوع لأي نسخة سابقة. لا عمل نصف منجز في الكود، وكل التغييرات مودعة ومدفوعة.

| البند | الحالة |
|---|---|
| التحليل والتنسيق | نظيف |
| الاختبارات | Flutter 2701/2701، والخادم 2639/2639، والمحاكي 47/47 ×2 |
| بناء الويب | ناجح |
| بناء أندرويد | انظر `TEST_RESULTS.md` (خادم الحزم في البيئة يعيد 404 متقطعًا لملفات من Maven Central بعد إضافة `local_auth`) |
| تفقد المتصفح | `delivery/v6206/phase2/functional_sweep_p3/` |
| القائمة | 134/134 تفتح وظيفة أو مدخلًا حقيقيًا |
| التوثيق | الملفات الثلاثة عشر في `docs/execution/` محدّثة |

## خط الإيداعات

| المرحلة | من | إلى |
|---|---|---|
| النسخة الأصلية المستلمة (نقطة استعادة) | — | `a56709e` |
| الأمر الأول | `a56709e` | `8b92672` |
| الأمر الثاني (المرحلة 2) | `8b92672` | `b530d75` |
| استكمال المتبقي (المرحلة 3) | `b530d75` | رأس الفرع |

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
5. أعد توليد المصفوفات: `python3 tool/audit/generate_matrices.py` (يحتاج Node لتحميل وحدة الخادم).
6. أعد التفقد في المتصفح:
   - `flutter build web --release`
   - `(cd build/web && python3 -m http.server 8765 &)`
   - `cd tool/functional_sweep && node sweep.cjs OUT && python3 classify.py OUT`
7. داخل معاملات الخادم استخدم `txAll` من `backend/functions/tx_all.cjs` بدل `Promise.all`.
8. عنصر قائمة له شاشة حقيقية يُربط في `lib/features/home/home_section_links.dart` ثم في `_linkedScreen` داخل `home_screen.dart`، ويُضاف إلى اختبار `v6206_section_links_test.dart` بمعرّفه وعنوانه.

## الأعمال المتبقية (بالأولوية المقترحة)

1. **بناء أندرويد** في بيئة يصل فيها Gradle إلى Maven Central دون أعطال، ثم تجربة قفل البصمة والوجه على جهاز.
2. **نشر تجريبي على Firebase:** مشروع staging، ونشر القواعد والدوال (ومنها `academyPrivateMessages` و`foundationListAdminApprovals` و`labGetTemplate`)، ثم اختبار E2E للطالب والمعلم والمدير.
3. **مزود الذكاء الاصطناعي:** السر `OPENAI_API_KEY` والنموذج `LEARNING_HALL_AI_MODEL`، ثم قرار ببناء التلخيص وتوليد الأسئلة على الخادم.
4. **«إجابة معتمدة» في نقاش الدرس:** تعديل نموذج النقاش وقواعده واختباراته.
5. **محرر أدوار مخصصة:** قرار أمني، لأنه يغيّر نموذج الصلاحيات.
6. **حذف `LearningRoomScreen`** إن وافق صاحب المشروع.
