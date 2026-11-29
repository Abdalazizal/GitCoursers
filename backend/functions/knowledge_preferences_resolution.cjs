'use strict';
const {createHash}=require('node:crypto');
const L=require('./knowledge_preferences_logic.cjs');
const {canonical,equal}=require('./knowledge_preferences_merge.cjs');
const hash=value=>createHash('sha256').update(JSON.stringify(canonical(value))).digest('hex');
const decode=payload=>JSON.parse(L.validate({expectedRevision:0,payload}).payload);
// Explicit, deterministic keep-both plan. Never overwrite a cloud row; the
// conflicting local row is retained under a content-derived new identity.
function plan(current,data){
 const input=L.validate(data);
 if(!['local','remote'].includes(data.viewChoice))throw Error('invalid');
 const prior=current==null?null:L.checked(current);
 if((prior?.revision??0)!==input.expectedRevision)throw Error('conflict');
 const local=decode(input.payload),remote=prior?decode(prior.payload):{templates:[],view:null};
 const rows=new Map(remote.templates.map(t=>[t.id,t]));
 const reserved=new Map(local.templates.map(t=>[t.id,t]));
 const copies=[];let localOnly=0,identical=0;
 for(const row of local.templates){
  if(!rows.has(row.id)){rows.set(row.id,row);localOnly++;continue;}
  if(equal(rows.get(row.id),row)){identical++;continue;}
  const id='conflict_'+hash(row);
  const copy={...row,id};
  // Prevent even deliberately occupied derived IDs from losing a row.
  if((rows.has(id)&&!equal(rows.get(id),copy))||(reserved.has(id)&&!equal(reserved.get(id),copy)))throw Error('conflict');
  rows.set(id,copy);copies.push({originalId:row.id,copyId:id});
 }
 const view=data.viewChoice==='local'||!prior?local.view:remote.view;
 const payload=JSON.stringify({format:'knowledge_preferences_v1',templates:[...rows.values()],view});
 L.validate({expectedRevision:0,payload});
 const summary={copies,localOnly,identical,remoteOnly:remote.templates.filter(t=>!reserved.has(t.id)).length,viewDiffers:!equal(local.view,remote.view)};
 const token=hash({revision:input.expectedRevision,local,remote,viewChoice:data.viewChoice,payload:decode(payload),summary});
 return {revision:input.expectedRevision,payload,summary,token,unchanged:prior!==null&&equal(decode(prior.payload),decode(payload))};
}
function commitPlan(current,data){
 if(typeof data?.token!=='string'||!/^[a-f0-9]{64}$/.test(data.token))throw Error('invalid');
 const result=plan(current,data);
 if(result.token!==data.token)throw Error('conflict');
 return result;
}
module.exports={plan,commitPlan};
