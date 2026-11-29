'use strict';
const {createHash}=require('node:crypto');
const L=require('./knowledge_snapshot_logic.cjs'),{canonical,equal}=require('./knowledge_preferences_merge.cjs');
const hash=v=>createHash('sha256').update(JSON.stringify(canonical(v))).digest('hex');
const decode=p=>JSON.parse(L.validateSnapshot({payload:p,expectedRevision:0}).payload).documents;
// Remote retains its original identity. Local conflict is a deterministic copy.
// No deletion or last-writer-wins. A collision with a different document fails closed.
function plan(current,data){
  const input=L.validateSnapshot(data),prior=current?L.checkedHistory(current):null;
  if((prior?.revision??0)!==input.expectedRevision)throw Error('snapshot_conflict');
  const local=decode(input.payload),remote=prior?decode(prior.payload):[],rows=new Map(remote.map(d=>[d.id,d])),localIds=new Map(local.map(d=>[d.id,d])),remoteIds=new Map(remote.map(d=>[d.id,d]));
  const copies=[];let localOnly=0,identical=0;
  // Reserve all original IDs first, including local-only documents.
  for(const d of local)if(!rows.has(d.id)){rows.set(d.id,d);localOnly++;}
  for(const d of local){const cloud=remoteIds.get(d.id);if(!cloud)continue;if(equal(cloud,d)){identical++;continue;}
    const id='conflict_'+hash(d),copy={...d,id};
    if((rows.has(id)&&!equal(rows.get(id),copy))||(localIds.has(id)&&!equal(localIds.get(id),copy)))throw Error('snapshot_conflict');
    rows.set(id,copy);copies.push({originalId:d.id,copyId:id});
  }
  const payload=JSON.stringify({format:'smart_horizons_knowledge_v1',documents:[...rows.values()]});L.validateSnapshot({payload,expectedRevision:input.expectedRevision});
  const summary={copies,localOnly,identical,remoteOnly:remote.filter(d=>!localIds.has(d.id)).length,count:rows.size};
  const token=hash({revision:input.expectedRevision,local,remote,payload,summary});
  return {revision:input.expectedRevision,payload,summary,token,unchanged:prior!==null&&equal(decode(prior.payload),decode(payload))};
}
function commit(current,data){if(typeof data?.token!=='string'||!/^[a-f0-9]{64}$/.test(data.token))throw Error('invalid_snapshot');const result=plan(current,data);if(result.token!==data.token)throw Error('snapshot_conflict');return result;}
module.exports={plan,commit};
