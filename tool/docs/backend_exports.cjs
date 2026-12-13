'use strict';
// Lists every Cloud Function the backend exports, with its trigger, for
// tool/docs/build_master_prompt.py. Loading the modules only declares the
// functions; nothing is deployed and no network call is made.
//   node tool/docs/backend_exports.cjs > out.json
const fs = require('fs');
const path = require('path');

process.env.GCLOUD_PROJECT = process.env.GCLOUD_PROJECT || 'demo-shca-docs';
const dir = path.join(__dirname, '..', '..', 'backend', 'functions');
const index = fs.readFileSync(path.join(dir, 'index.cjs'), 'utf8');
const silence = console.warn;
console.warn = () => {};
const all = require(path.join(dir, 'index.cjs'));
const owner = {};
const re = /Object\.assign\(exports,\s*require\((['"])\.\/([\w./]+)\1\)\)\s*;?[ \t]*(?:\/\/\s*(.*))?/g;
let m;
while ((m = re.exec(index))) {
  const mod = require(path.join(dir, m[2]));
  for (const key of Object.keys(mod)) {
    if (!owner[key]) owner[key] = {module: m[2], note: (m[3] || '').trim()};
  }
}
console.warn = silence;
const out = {};
for (const [name, fn] of Object.entries(all)) {
  const e = (fn && fn.__endpoint) || {};
  const kind = e.callableTrigger ? 'callable'
    : e.scheduleTrigger ? 'schedule'
      : e.eventTrigger ? 'event'
        : e.httpsTrigger ? 'https' : 'other';
  out[name] = {
    kind,
    module: (owner[name] || {module: 'index.cjs'}).module,
    note: (owner[name] || {}).note || '',
    schedule: e.scheduleTrigger ? String(e.scheduleTrigger.schedule) : '',
    event: e.eventTrigger ? e.eventTrigger.eventType : '',
    filters: e.eventTrigger ? JSON.stringify(e.eventTrigger.eventFilterPathPatterns
      || e.eventTrigger.eventFilters || {}) : '',
    region: Array.isArray(e.region) ? e.region.join(',') : (e.region || ''),
    timeout: e.timeoutSeconds || '',
    memory: e.availableMemoryMb || '',
  };
}
process.stdout.write(JSON.stringify(out));
