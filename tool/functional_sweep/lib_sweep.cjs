const sleep = ms => new Promise(r => setTimeout(r, ms));
// Labels of semantics nodes (own label only). Newer Flutter web builds put a
// node's text in a child <span> rather than a direct text node, so text from
// non-semantics children counts as the node's own (V6.206 phase 2).
async function labels(page) {
  return page.evaluate(() => [...document.querySelectorAll('flt-semantics')].map(e => {
    const direct = [...e.childNodes].filter(n => n.nodeType === 3).map(n => n.textContent).join('');
    const spans = [...e.children].filter(c => !/^FLT-SEMANTICS/.test(c.tagName)).map(c => c.textContent).join('');
    return ((e.getAttribute('aria-label') || direct || spans) || '').trim();
  }).filter(Boolean));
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
