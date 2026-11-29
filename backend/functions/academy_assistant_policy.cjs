'use strict';
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const DEFAULT=Object.freeze({revision:0,externalEnabled:true,localEnabled:true,dailyLimit:8,institutionDailyLimit:1000,localDailyLimit:30});
const keys=Object.keys(DEFAULT);
const integer=(v,min,max)=>Number.isSafeInteger(v)&&v>=min&&v<=max;
function exact(x,fields){if(!x||typeof x!=='object'||Array.isArray(x)||Object.keys(x).length!==fields.length||!fields.every(k=>Object.hasOwn(x,k)))throw Error('invalid_assistant_policy_request');}
function validate(p){exact(p,keys);if(!integer(p.revision,0,Number.MAX_SAFE_INTEGER)||typeof p.externalEnabled!=='boolean'||typeof p.localEnabled!=='boolean'||!integer(p.dailyLimit,1,30)||!integer(p.institutionDailyLimit,1,10000)||!integer(p.localDailyLimit,1,100))throw Error('invalid_assistant_policy');return Object.fromEntries(keys.map(k=>[k,p[k]]));}
const rootFor=(db,id)=>db.collection('institutions').doc(L.identifier(id,L.INST));
const ref=root=>root.collection('academy_assistant_config').doc('current');
const readPolicy=async(tx,root)=>{const s=await tx.get(ref(root));return s.exists?validate(s.data()):{...DEFAULT};};
const hash=(inst,p,actor,reason)=>createHash('sha256').update(JSON.stringify([inst,validate(p),actor,reason])).digest('hex');
function reason(v){if(typeof v!=='string'||v.trim().length<12||v.length>500||/[\u0000-\u001f\u007f<>]/u.test(v))throw Error('invalid_assistant_policy_reason');return v.trim();}
async function get({db,auth,input,admin=false}){exact(input,['institutionId']);const root=rootFor(db,input.institutionId);if(admin)assertRoot(auth);else L.member(auth,root.id,['student']);return db.runTransaction(async tx=>({policy:await readPolicy(tx,root)}));}
async function historyInTx(tx,root,revision){if(!integer(revision,1,Number.MAX_SAFE_INTEGER))throw Error('invalid_assistant_policy_revision');const s=await tx.get(ref(root).collection('history').doc(String(revision)));if(!s.exists)throw Error('invalid_assistant_policy_revision');const r=s.data(),p=validate(r.policy);if(p.revision!==revision||!L.UID.test(r.actor||'')||reason(r.reason)!==r.reason||r.digest!==hash(root.id,p,r.actor,r.reason))throw Error('assistant_policy_history_integrity');return {policy:p,actor:r.actor,reason:r.reason};}
async function history({db,auth,input}){assertRoot(auth);exact(input,['institutionId','revision']);const root=rootFor(db,input.institutionId);return db.runTransaction(tx=>historyInTx(tx,root,input.revision));}
async function save({db,auth,input,timestamp,restore=false}){const actor=assertRoot(auth);exact(input,restore?['institutionId','expectedRevision','sourceRevision','reason']:['institutionId','policy','reason']);const root=rootFor(db,input.institutionId),why=reason(input.reason);return db.runTransaction(async tx=>{const cur=await readPolicy(tx,root),p=restore?(await historyInTx(tx,root,input.sourceRevision)).policy:validate(input.policy);if(cur.revision!==(restore?input.expectedRevision:p.revision)||cur.revision===Number.MAX_SAFE_INTEGER)throw Error('assistant_policy_revision_conflict');const next=write(tx,db,root,cur,p,actor,why,timestamp,restore?'assistant_policy_restored':'assistant_policy_saved');return {policy:next};});}
function write(tx,db,root,cur,p,actor,why,timestamp,action='assistant_policy_saved'){if(cur.revision===Number.MAX_SAFE_INTEGER)throw Error('assistant_policy_revision_conflict');const next=validate({...p,revision:cur.revision+1});tx.set(ref(root),next);tx.create(ref(root).collection('history').doc(String(next.revision)),{policy:next,actor,reason:why,digest:hash(root.id,next,actor,why)});tx.create(db.collection('foundation_audit').doc(),{actor,institutionId:root.id,action,before:cur,after:next,reason:why,createdAt:timestamp()});return next;}
module.exports={DEFAULT,validate,exact,rootFor,ref,readPolicy,get,history,save,write};
