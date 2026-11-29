'use strict';
const {createHash}=require('node:crypto');
const {validateTree,canonical}=require('./knowledge_validation/tree.cjs'),{document}=require('./knowledge_validation/document.cjs');
function validateSnapshot(data){
 if(!data||typeof data.payload!=='string'||Buffer.byteLength(data.payload,'utf8')>700000||!Number.isSafeInteger(data.expectedRevision)||data.expectedRevision<0)throw Error('invalid_snapshot');
 let parsed;try{parsed=validateTree(JSON.parse(data.payload),'invalid_snapshot');}catch{throw Error('invalid_snapshot');}
 if(parsed?.format!=='smart_horizons_knowledge_v1'||!Array.isArray(parsed.documents)||parsed.documents.length>2000)throw Error('invalid_snapshot');
 const ids=new Set();for(const d of parsed.documents){document(d);if(ids.has(d.id))throw Error('invalid_snapshot');ids.add(d.id);}
 return {payload:data.payload,expectedRevision:data.expectedRevision,count:ids.size,digest:createHash('sha256').update(data.payload).digest('hex')};
}
function nextSnapshot(current,input){const revision=current?.revision??0;if(!Number.isSafeInteger(revision)||revision<0||revision>=Number.MAX_SAFE_INTEGER||revision!==input.expectedRevision)throw Error('snapshot_conflict');return {revision:revision+1,payload:input.payload,count:input.count,digest:input.digest};}
module.exports={validateSnapshot,nextSnapshot};

function validateHistoryRevision(data){if(!Number.isSafeInteger(data?.revision)||data.revision<1)throw Error('invalid_snapshot');return data.revision;}
function checkedHistory(row){const checked=validateSnapshot({payload:row.payload,expectedRevision:row.revision});if(checked.digest!==row.digest||checked.count!==row.count)throw Error('invalid_snapshot');return {revision:row.revision,payload:row.payload,count:row.count,digest:row.digest};}
module.exports.validateHistoryRevision=validateHistoryRevision;
module.exports.checkedHistory=checkedHistory;

// Compare document content without depending on JSON object key order.
function compareSnapshots(local,remote){
 const a=validateSnapshot({payload:local,expectedRevision:0}),b=validateSnapshot({payload:remote,expectedRevision:0});
 const map=p=>new Map(JSON.parse(p.payload).documents.map(d=>[d.id,JSON.stringify(canonical(d))]));
 const x=map(a),y=map(b),out={localOnly:0,remoteOnly:0,changed:0,identical:0};
 for(const [id,v] of x){if(!y.has(id))out.localOnly++;else if(y.get(id)===v)out.identical++;else out.changed++;}
 for(const id of y.keys())if(!x.has(id))out.remoteOnly++;
 return out;
}
module.exports.compareSnapshots=compareSnapshots;

// Non-destructive union: never silently overwrite a conflicting document.
function unionSnapshots(local,remote){
 const a=validateSnapshot({payload:local,expectedRevision:0});
 const b=validateSnapshot({payload:remote,expectedRevision:0});
 const docs=JSON.parse(b.payload).documents;
 const map=new Map(docs.map(d=>[d.id,d]));
 let added=0;
 for(const d of JSON.parse(a.payload).documents){
  if(map.has(d.id)){if(JSON.stringify(canonical(map.get(d.id)))!==JSON.stringify(canonical(d)))throw Error('snapshot_conflict');}
  else {map.set(d.id,d);added++;}
 }
 const result=validateSnapshot({payload:JSON.stringify({format:'smart_horizons_knowledge_v1',documents:[...map.values()]}),expectedRevision:0});
 return {...result,added};
}
module.exports.unionSnapshots=unionSnapshots;
