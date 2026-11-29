'use strict';
const {randomBytes}=require('node:crypto');
const C=require('./academy_report_archive_contract.cjs');
const COOLDOWN=5*60000;
const collection=root=>root.collection('academy_enterprise_report_archive');
const gateRef=(root,days)=>root.collection('academy_enterprise_report_archive_control').doc(String(days));
function assertCooldown(s,now){if(s.exists){const t=s.data().lastSavedAtMs;if(!Number.isSafeInteger(t)||t<0||now-t<COOLDOWN)throw Error('report_archive_cooldown');}}
async function preflight(root,days,now){assertCooldown(await gateRef(root,days).get(),now);}
async function save({db,root,auth,p,report,now,timestamp,guard,afterWrite}){const body={schema:C.SCHEMA,id:'r_'+randomBytes(16).toString('hex'),institutionId:root.id,days:p.days,createdAtMs:now,actor:auth.uid,reason:p.reason,report:C.normalizeReport(report,root.id,p.days)};const row={...body,digest:C.digest(body)};C.validate(row,root.id,row.id);return db.runTransaction(async tx=>{const gate=gateRef(root,p.days);assertCooldown(await tx.get(gate),now);const context=guard?await guard(tx):null;tx.create(collection(root).doc(row.id),row);tx.set(gate,{lastSavedAtMs:now,lastId:row.id});tx.create(db.collection('foundation_audit').doc(),{actor:auth.uid,action:'enterprise_report_archived',institutionId:root.id,recordId:row.id,days:p.days,digest:row.digest,createdAtMs:now,createdAt:timestamp()});if(afterWrite)afterWrite(tx,context,row);return row;});}
async function get(root,id){const s=await collection(root).doc(id).get();if(!s.exists)throw Error('report_archive_not_found');return C.validate(s.data(),root.id,id);}
async function list(root,p){let q=collection(root).where('days','==',p.days).orderBy('createdAtMs','desc').orderBy('__name__','desc');if(p.cursor){const s=await collection(root).doc(p.cursor).get();if(!s.exists||C.validate(s.data(),root.id,p.cursor).days!==p.days)throw Error('invalid_report_archive_cursor');q=q.startAfter(s);}const s=await q.limit(C.PAGE+1).get();const docs=s.docs.slice(0,C.PAGE),items=docs.map(d=>{const r=C.validate(d.data(),root.id,d.id);return {id:r.id,days:r.days,createdAtMs:r.createdAtMs,toMs:r.report.toMs,partial:r.report.partial,digest:r.digest,reason:r.reason};});return {items,nextCursor:s.docs.length>C.PAGE?docs.at(-1).id:null};}
module.exports={collection,COOLDOWN,preflight,save,get,list};
