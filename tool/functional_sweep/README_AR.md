# تفقّد كل الأنظمة الفرعية في المتصفح

يفتح هذا السكربت كل عنصر من عناصر القائمة (134 عنصرًا) في نسخة الويب، بالوضع المحلي وعبر البحث الشامل، ثم يسجّل لكل شاشة: الأخطاء، والنصوص الظاهرة، ولقطة شاشة.

```bash
flutter build web --release
(cd build/web && python3 -m http.server 8765 &)
cd tool/functional_sweep && node sweep.cjs /path/to/output   # يحتاج Playwright وChromium
python3 classify.py /path/to/output    # المعرّفات، القالب العام، نسبة الشاشة الرمادية، المطابقات غير الخاطئة
SWEEP_ONLY=section_06_item_03,section_11_item_02 node sweep.cjs /path/to/out2   # عناصر محددة فقط
SWEEP_VIEWPORT=390x844 node sweep.cjs /path/to/phone   # بمقاس الهاتف
```

`classify.py` يقيس نسبة البكسلات الرمادية (196,196,196) في كل لقطة، ويستبعد مطابقات نمط الخطأ التي ثبت أنها ليست أخطاء: عدادات جودة صفرية مثل «تواريخ غير صالحة 0»، وتعليمات شاشة إعادة المحاولة. كل استثناء مضاف هناك تحقّق منه على لقطة الشاشة.

`sections.json` مستخرج من `assets/data/sections_seed.json`؛ أعد توليده إذا تغيّرت القائمة.
للكشف عن شاشات الخطأ الرمادية (Flutter في وضع الإصدار لا يكتب في الكونسول)، احسب نسبة البكسلات ذات اللون (196,196,196) في كل لقطة؛ أي نسبة فوق 2% تعني خطأ.
النتائج: المرحلة الأولى في `delivery/v6206/functional_sweep/` و`docs/V6_206_FUNCTIONAL_SWEEP_AR.md`؛ المرحلة الثانية في `delivery/v6206/phase2/functional_sweep/` (134 عنصرًا) و`delivery/v6206/phase2/functional_sweep_linked/` (38 عنصرًا مرتبطًا، بعد تحسين قراءة النصوص).
