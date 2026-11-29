'use strict';
const {test}=require('node:test');const assert=require('node:assert/strict');const fs=require('node:fs');
const p=name=>fs.readFileSync(require('node:path').resolve(__dirname,'../..',name),'utf8');
test('calendar token and push collections are unreadable/unwritable by clients',()=>{
  const rules=p('firestore.rules');for(const coll of ['academy_calendar_oauth_pending',
    'academy_calendar_push_jobs','academy_calendar_connections','academy_calendar_managed_events',
    'academy_calendar_change_reviews','academy_calendar_sync_audit',
    'academy_calendar_push_devices','academy_calendar_push_subscriptions']){
    assert.ok(rules.includes('/'+coll+'/{'),coll);
    assert.match(rules,new RegExp(`${coll}[^\\n]*\\{\\s*allow read, write: if false;`));
  }
});
test('callables enforce App Check and scheduled sender uses Cloud Scheduler',()=>{
  assert.match(p('backend/functions/academy_calendar_connect.cjs'),/enforceAppCheck:true/);
  assert.match(p('backend/functions/academy_calendar_push.cjs'),/enforceAppCheck:true/);
  assert.match(p('backend/functions/academy_calendar_push.cjs'),/every 1 minutes/);
});
test('web service worker is a build template and cannot accidentally store OAuth secret',()=>{
  const source=p('tools/configure_fcm_web.cjs');
  assert.ok(source.includes('FIREBASE_API_KEY'));
  assert.ok(!source.includes('SHCA_CALENDAR_CIPHER_KEY'));
  assert.ok(!source.includes('SHCA_GOOGLE_CLIENT_SECRET'));
});
