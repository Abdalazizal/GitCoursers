'use strict';
const {exact,integer}=require('./academy_enterprise_report_query.cjs');
const C=require('./academy_report_schedule_contract.cjs');
const LIMIT=3,KEYS=['scanned','saved','partial','failed','stale','skipped','invalid'];
const ref=db=>db.collection('academy_report_scheduler_control').doc('current');
const zero=()=>Object.fromEntries(KEYS.map(k=>[k,0]));
function decode(s){if(!s.exists)return {revision:0,cursor:null,lastTickMs:null,stats:zero()};const r=s.data();if(!exact(r,['revision','cursor','lastTickMs','stats'])||!integer(r.revision)||r.revision<1||!integer(r.lastTickMs)||!exact(r.stats,KEYS)||!KEYS.every(k=>integer(r.stats[k])&&r.stats[k]<=LIMIT)||KEYS.slice(1).reduce((n,k)=>n+r.stats[k],0)!==r.stats.scanned)throw Error('invalid_report_scheduler_monitor');if(r.cursor!==null&&(!exact(r.cursor,['nextRunMs','id'])||!integer(r.cursor.nextRunMs)||typeof r.cursor.id!=='string'||r.cursor.id.length>150||!r.cursor.id||r.cursor.id.includes('/')))throw Error('invalid_report_scheduler_cursor');return r;}
async function read(db){return decode(await ref(db).get());}
async function page(db,now,cursor){const base=db.collection('academy_report_schedules').where('enabled','==',true).where('nextRunMs','<=',now).orderBy('nextRunMs','asc').orderBy('__name__','asc');let q=cursor?base.startAfter(cursor.nextRunMs,cursor.id):base;let s=await q.limit(LIMIT).get();if(cursor&&!s.docs.length)s=await base.limit(LIMIT).get();return s.docs;}
async function record(db,before,docs,stats,now){const last=docs.at(-1);const at=last?.data().nextRunMs;const cursor=docs.length===LIMIT&&integer(at)&&typeof last.id==='string'&&last.id.length<=150?{nextRunMs:at,id:last.id}:null;return db.runTransaction(async tx=>{const current=decode(await tx.get(ref(db)));if(current.revision!==before.revision)return false;const next={revision:current.revision+1,cursor,lastTickMs:now,stats};decode({exists:true,data:()=>next});tx.set(ref(db),next);return true;});}
function publicRow(r){return {lastTickMs:r.lastTickMs,stats:r.stats};}
module.exports={LIMIT,zero,read,page,record,publicRow};
