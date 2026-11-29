// Lists every function the backend actually exports, with its trigger kind,
// by loading backend/functions/index.cjs (no network, no credentials).
// Usage: node tool/audit/list_endpoints.cjs > endpoints.json
process.env.GCLOUD_PROJECT ||= 'demo-shca-audit';
process.env.FIREBASE_CONFIG ||= JSON.stringify({projectId: 'demo-shca-audit', storageBucket: 'demo-shca-audit.appspot.com'});
const path = require('path');
const m = require(path.join(__dirname, '..', '..', 'backend', 'functions', 'index.cjs'));
const out = {};
for (const [name, fn] of Object.entries(m)) {
  const e = fn && fn.__endpoint;
  out[name] = !e ? 'helper'
    : e.callableTrigger ? 'onCall'
    : e.scheduleTrigger ? 'onSchedule'
    : e.httpsTrigger ? 'onRequest'
    : e.eventTrigger ? e.eventTrigger.eventType
    : 'other';
}
process.stdout.write(JSON.stringify(out));
