const { chromium } = require('playwright');
const fs = require('fs');
const { sleep, labels, tap, enableSemantics } = require('./lib_sweep.cjs');
const OUT = process.argv[2];
// Optional: SWEEP_ONLY=section_06_item_03,section_11_item_02 sweeps only those entries.
const ONLY = process.env.SWEEP_ONLY ? new Set(process.env.SWEEP_ONLY.split(',')) : null;
const sections = JSON.parse(fs.readFileSync(__dirname + '/sections.json', 'utf8'));
const ERR = /تعذر|خطأ|غير صالح|Exception|Error|فشل/;
const CLOUD = /سجّل الدخول|تسجيل الدخول|يتطلب حساب|تحتاج إلى تفعيل|السحابة غير|غير متاح في الوضع المحلي|خدمة الحسابات|Firebase|المصادقة/;
(async () => {
  const browser = await chromium.launch();
  const results = [];
  let page, consoleErrors = [];
  async function fresh() {
    if (page) await page.close();
    // SWEEP_VIEWPORT=390x844 sweeps at phone size (default: desktop 1366x900).
    const [w, h] = (process.env.SWEEP_VIEWPORT || '1366x900').split('x').map(Number);
    page = await browser.newPage({ viewport: { width: w, height: h } });
    page.on('pageerror', e => consoleErrors.push('PAGEERROR ' + e.message.slice(0, 200)));
    page.on('console', m => { const t = m.text(); if (m.type() === 'error' || /Exception|Another exception|Error:/.test(t)) consoleErrors.push(m.type() + ' ' + t.slice(0, 200)); });
    await page.goto('http://localhost:8765/', { waitUntil: 'load' });
    await sleep(6000); await enableSemantics(page);
    await tap(page, 'متابعة محلية دون حساب'); await sleep(4000);
  }
  await fresh();
  for (const s of sections) {
    for (const c of s.children) {
      if (ONLY && !ONLY.has(c.id)) continue;
      consoleErrors = [];
      const rec = { section: s.section, child: c.title, opened: false };
      try {
        if (!(await tap(page, 'البحث الشامل في الأقسام والأنظمة'))) { await fresh(); await tap(page, 'البحث الشامل في الأقسام والأنظمة'); }
        await sleep(900);
        await page.keyboard.type(c.title, { delay: 10 }); await sleep(900);
        const t0 = Date.now();
        rec.opened = await tap(page, `${c.title}\n${s.section}`);
        if (!rec.opened) rec.opened = await tap(page, c.title, { exact: false, last: true });
        await sleep(2500);
        rec.ms = Date.now() - t0;
        const L = await labels(page);
        rec.labelCount = L.length;
        // Keep the words around the match, not the start of a long block: a
        // merged block can put the matching words past any fixed prefix.
        rec.errorTexts = [...new Set(L.filter(x => ERR.test(x)).map(x => {
          const at = Math.max(0, x.search(ERR) - 60);
          return x.slice(at, at + 160);
        }))].slice(0, 5);
        rec.cloudTexts = [...new Set(L.filter(x => CLOUD.test(x)).map(x => x.slice(0, 120)))].slice(0, 3);
        rec.sample = L.slice(0, 40).filter(x => x.length > 3).slice(0, 8).map(x => x.slice(0, 60));
        rec.consoleErrors = [...new Set(consoleErrors)].slice(0, 5);
        await page.screenshot({ path: `${OUT}/${s.id}_${c.id || c.title}.jpg`, type: 'jpeg', quality: 55 });
        // Return to the shell: close dialogs / pop routes until the global search is reachable again.
        for (let i = 0; i < 4; i++) {
          const L2 = await labels(page);
          if (L2.includes('البحث الشامل في الأقسام والأنظمة') && !L2.includes('مربع حوار')) break;
          if (!(await tap(page, 'رجوع')) && !(await tap(page, 'إغلاق')) && !(await tap(page, 'Back'))) await page.keyboard.press('Escape');
          await sleep(900);
        }
      } catch (e) { rec.exception = String(e).slice(0, 200); await fresh(); }
      results.push(rec);
      console.log(JSON.stringify({ c: rec.child, s: rec.section, opened: rec.opened, ms: rec.ms, n: rec.labelCount, err: rec.errorTexts?.length, cloud: rec.cloudTexts?.length, con: rec.consoleErrors?.length }));
      fs.writeFileSync(`${OUT}/results.json`, JSON.stringify(results, null, 1));
    }
  }
  await browser.close();
})();
