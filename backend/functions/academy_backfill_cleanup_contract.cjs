'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const {exact}=require('./academy_enterprise_report_query.cjs');
const {inst}=require('./academy_report_delegation_contract.cjs');
const {hash}=require('./academy_backfill_plan_contract.cjs');
const PAGE=20,GRACE=7*86400000,PREVIEW_TTL=10*60000;
const hex=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
const natural=v=>Number.isSafeInteger(v)&&v>=0;
function request(auth,input){assertRoot(auth);if(!input||!['preview','delete'].includes(input.action))throw Error('invalid_backfill_cleanup_request');const fields=input.action==='preview'?['cursor']:['previewAtMs','items','digest','reason'];if(!exact(input,['institutionId','action',...fields]))throw Error('invalid_backfill_cleanup_request');const p={...input,institutionId:inst(input.institutionId)};if(p.action==='preview'){if(p.cursor!==null&&(!exact(p.cursor,['expiresAtMs','id'])||!Number.isFinite(p.cursor.expiresAtMs)||typeof p.cursor.id!=='string'||!p.cursor.id||Buffer.byteLength(p.cursor.id)>1500||p.cursor.id.includes('/')))throw Error('invalid_backfill_cleanup_cursor');}else{if(!natural(p.previewAtMs)||!hex(p.digest)||!Array.isArray(p.items)||!p.items.length||p.items.length>PAGE||new Set(p.items.map(x=>x?.id)).size!==p.items.length||!p.items.every(x=>exact(x,['id','digest'])&&hex(x.id)&&hex(x.digest))||typeof p.reason!=='string'||p.reason.trim().length<12||p.reason.length>500||/[\x00-\x1f\x7f]/.test(p.reason))throw Error('invalid_backfill_cleanup_confirmation');p.reason=p.reason.trim();}return p;}
function digest(inst,at,items){return hash([inst,at,items.map(x=>[x.id,x.digest])]);}
function verify(p,now){if(p.previewAtMs>now||now-p.previewAtMs>PREVIEW_TTL||p.digest!==digest(p.institutionId,p.previewAtMs,p.items))throw Error('backfill_cleanup_preview_changed');}
module.exports={PAGE,GRACE,PREVIEW_TTL,request,digest,verify,hex};
