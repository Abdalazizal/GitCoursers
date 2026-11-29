# تفقّد كل الأنظمة الفرعية في المتصفح

يفتح هذا السكربت كل عنصر من عناصر القائمة (134 عنصرًا) في نسخة الويب، بالوضع المحلي وعبر البحث الشامل، ثم يسجّل لكل شاشة: الأخطاء، والنصوص الظاهرة، ولقطة شاشة.

```bash
flutter build web --release
(cd build/web && python3 -m http.server 8765 &)
cd tool/functional_sweep && node sweep.cjs /path/to/output   # يحتاج Playwright وChromium
```

`sections.json` مستخرج من `assets/data/sections_seed.json`؛ أعد توليده إذا تغيّرت القائمة.
للكشف عن شاشات الخطأ الرمادية (Flutter في وضع الإصدار لا يكتب في الكونسول)، احسب نسبة البكسلات ذات اللون (196,196,196) في كل لقطة؛ أي نسبة فوق 2% تعني خطأ.
النتائج الأخيرة: `delivery/v6206/functional_sweep/` و`docs/V6_206_FUNCTIONAL_SWEEP_AR.md`.
