'use strict';
const test=require('node:test'),a=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../..');
const read=p=>fs.readFileSync(path.join(root,p),'utf8');
test('new services registered and direct data paths denied explicitly',()=>{const index=read('backend/functions/index.cjs'),rules=read('firestore.rules');for(const n of ['academy_report_trash_callable','academy_report_alert_callable','academy_recommendation_walk_callable'])a.ok(index.includes(`require('./${n}.cjs')`));for(const n of ['academy_enterprise_report_trash','academy_recommendation_walks','academy_report_schedules'])a.match(rules,new RegExp(`${n}/\\{document=\\*\\*\\} \\{ allow read, write: if false; \\}`));});
test('query indexes match trash and alert filters',()=>{const {indexes}=JSON.parse(read('firestore.indexes.json'));for(const [name,fields] of [['academy_enterprise_report_trash',['days','removedAtMs','__name__']],['report_schedule_alerts',['acknowledged','atMs','__name__']]])a.ok(indexes.some(i=>i.collectionGroup===name&&i.queryScope==='COLLECTION'&&JSON.stringify(i.fields.map(f=>f.fieldPath))===JSON.stringify(fields)));});
