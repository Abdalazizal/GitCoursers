'use strict';
const L=require('./knowledge_preferences_logic.cjs');
const {canonical}=require('./knowledge_validation/tree.cjs');
const equal=(a,b)=>JSON.stringify(canonical(a))===JSON.stringify(canonical(b));
function decode(payload){return JSON.parse(L.validate({expectedRevision:0,payload}).payload);}
// Non-destructive union. Conflicting IDs block the entire transaction. Missing
// rows do not imply deletion. Display settings require an explicit selection.
function plan(localPayload, remotePayload, viewChoice='remote'){
 if(!['local','remote'].includes(viewChoice))throw Error('invalid');
 const local=decode(localPayload), remote=remotePayload===null?{templates:[],view:null}:decode(remotePayload);
 const rows=new Map(remote.templates.map(t=>[t.id,t]));
 const conflicts=[];let localOnly=0,remoteOnly=0,identical=0;
 for(const t of local.templates){
  if(!rows.has(t.id)){localOnly++;rows.set(t.id,t);}
  else if(equal(t,rows.get(t.id)))identical++;
  else conflicts.push(t.id);
 }
 const ids=new Set(local.templates.map(t=>t.id));
 for(const t of remote.templates)if(!ids.has(t.id))remoteOnly++;
 const summary={localOnly,remoteOnly,identical,conflicts,viewDiffers:!equal(local.view,remote.view)};
 if(conflicts.length)return {summary,payload:null};
 const view=viewChoice==='local'||remotePayload===null?local.view:remote.view;
 const payload=JSON.stringify({format:'knowledge_preferences_v1',templates:[...rows.values()],view});
 L.validate({expectedRevision:0,payload});
 return {summary,payload};
}
function prepare(current,data){
 const input=L.validate(data);
 const previous=current?L.checked(current):null;
 if((previous?.revision??0)!==input.expectedRevision)throw Error('conflict');
 const result=plan(input.payload,previous?.payload??null,data.viewChoice);
 return {...result,revision:input.expectedRevision,unchanged:result.payload!==null&&previous!==null&&equal(JSON.parse(result.payload),JSON.parse(previous.payload))};
}
module.exports={plan,prepare,canonical,equal};
