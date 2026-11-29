const sleep = ms => new Promise(r => setTimeout(r, ms));
// Labels of semantics nodes (own label only).
async function labels(page) {
  return page.evaluate(() => [...document.querySelectorAll('flt-semantics')].map(e =>
    ((e.getAttribute('aria-label') || [...e.childNodes].filter(n => n.nodeType === 3).map(n => n.textContent).join('')) || '').trim()
  ).filter(Boolean));
}
// Tap via the semantics element (dispatches SemanticsAction.tap); nth among exact matches.
async function tap(page, text, { exact = true, nth = 0, last = false } = {}) {
  return page.evaluate(({ text, exact, nth, last }) => {
    const own = e => ((e.getAttribute('aria-label') || [...e.childNodes].filter(n => n.nodeType === 3).map(n => n.textContent).join('')) || '').trim();
    const all = [...document.querySelectorAll('flt-semantics')].filter(e => exact ? own(e) === text : own(e).includes(text));
    const el = last ? all[all.length - 1] : all[nth];
    if (!el) return false;
    el.click();
    return true;
  }, { text, exact, nth, last });
}
async function enableSemantics(page) {
  await page.evaluate(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); });
  await sleep(800);
}
module.exports = { sleep, labels, tap, enableSemantics };
