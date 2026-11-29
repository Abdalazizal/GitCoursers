'use strict';
const crypto=require('node:crypto');
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const MAX_BYTES=650000,MAX_NODES=5000,MAX_LINKS=12000;
function validLocalId(id){return typeof id==='string'&&id.trim().length>0&&id.length<=120&&!/[\u0000-\u001f]/.test(id);}
function canonical(x){
  if(Array.isArray(x))return x.map(canonical);
  if(x&&typeof x==='object')return Object.fromEntries(Object.keys(x).sort().map(k=>[k,canonical(x[k])]));
  return x;
}
function digest(x){return crypto.createHash('sha256').update(JSON.stringify(canonical(x))).digest('hex');}
function validateBundle(value,{maxBytes=MAX_BYTES}={}){
  if(!value||Array.isArray(value)||typeof value!=='object'||value.kind!=='smart_horizons_academy_curriculum'||
    value.schemaVersion!==1||!Array.isArray(value.nodes)||!Array.isArray(value.links)||
    value.nodes.length>MAX_NODES||value.links.length>MAX_LINKS||
    Buffer.byteLength(JSON.stringify(value))>maxBytes)throw Error('workspace_invalid_bundle');
  const ids=new Set(),pairs=new Set(),linkIds=new Set(),nodes=new Map();
  const assets=new Map();
  const allowedTypes=new Set(['field','department','discipline','track','program','course','unit','week','lesson','skill']);
  const expected={field:null,department:'field',discipline:'field',track:'discipline',program:'track',course:'program',unit:'course',week:'unit',lesson:['unit','week'],skill:'lesson'};
  for(const n of value.nodes){
    if(!n||typeof n!=='object'||Array.isArray(n)||typeof n.id!=='string'||!validLocalId(n.id)||ids.has(n.id)||
       !allowedTypes.has(n.type)||typeof n.title!=='string'||!n.title.trim()||n.title.length>180||
       !['draft','in_review','approved','published'].includes(n.status)||typeof n.archived!=='boolean')throw Error('workspace_invalid_node');
    ids.add(n.id);nodes.set(n.id,n);
    for(const k of ['body','description','outcome','sourceRef'])if(n[k]!=null&&(typeof n[k]!=='string'||n[k].length>20000))throw Error('workspace_invalid_node');
    if(n.syncAssets!=null){
      if(!Array.isArray(n.syncAssets)||n.syncAssets.length>12)throw Error('workspace_invalid_asset_reference');
      const each=new Set();
      for(const media of n.syncAssets){
        if(!media||typeof media!=='object'||Array.isArray(media)||
          typeof media.assetId!=='string'||!ID.test(media.assetId)||each.has(media.assetId)||
          typeof media.sha256!=='string'||!/^[a-f0-9]{64}$/.test(media.sha256)||
          typeof media.fileName!=='string'||media.fileName.length>160||
          typeof media.mimeType!=='string'||media.mimeType.length>130)
          throw Error('workspace_invalid_asset_reference');
        each.add(media.assetId);
        const old=assets.get(media.assetId);
        if(old&&(old.sha256!==media.sha256||old.mimeType!==media.mimeType))throw Error('workspace_invalid_asset_reference');
        assets.set(media.assetId,media);
        if(assets.size>300)throw Error('workspace_too_many_asset_references');
      }
    }

    if(n.durationSeconds!=null&&(!Number.isInteger(n.durationSeconds)||n.durationSeconds<1||n.durationSeconds>86400))throw Error('workspace_invalid_node');
  }
  for(const n of value.nodes){
    const expect=expected[n.type];
    if(expect===null){if(n.parentId!=null)throw Error('workspace_invalid_parent');continue;}
    const p=nodes.get(n.parentId);
    if(!p||(Array.isArray(expect)?!expect.includes(p.type):p.type!==expect))throw Error('workspace_invalid_parent');
  }
  const graph=new Map();
  for(const l of value.links){
    if(!l||typeof l!=='object'||!validLocalId(l.id)||linkIds.has(l.id)||!ids.has(l.beforeId)||!ids.has(l.afterId)||
      l.beforeId===l.afterId||!['lesson','skill'].includes(nodes.get(l.beforeId).type)||
      !['lesson','skill'].includes(nodes.get(l.afterId).type)||pairs.has(l.beforeId+'->'+l.afterId))throw Error('workspace_invalid_link');
    linkIds.add(l.id);pairs.add(l.beforeId+'->'+l.afterId);
    if(!graph.has(l.beforeId))graph.set(l.beforeId,[]);
    graph.get(l.beforeId).push(l.afterId);
  }
  const visit=new Set(),visited=new Set();
  function walk(k){if(visit.has(k))throw Error('workspace_cycle');if(visited.has(k))return;
    visit.add(k);for(const next of graph.get(k)||[])walk(next);visit.delete(k);visited.add(k);}
  for(const k of graph.keys())walk(k);
  return structuredClone(value);
}
function verifyAuth(auth,inst){
  const token=auth?.token||{};
  if(!auth?.uid||!ID.test(auth.uid)||!/^[A-Za-z0-9_-]{3,80}$/.test(inst)||token.email_verified!==true||
    token.institutionId!==inst||!['admin','teacher'].includes(token.role))throw Error('permission_denied');
  return auth.uid;
}
module.exports={ID,MAX_BYTES,MAX_NODES,MAX_LINKS,validLocalId,canonical,digest,validateBundle,verifyAuth};
