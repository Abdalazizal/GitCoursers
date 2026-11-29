'use strict';
const C=require('./contract.cjs'),{hashStream}=require('./hash.cjs');
// No writes, URL generation or raw data in the output. A live inventory is not a transactional snapshot.
async function audit({inst,rows,objects,open,byteLimit=C.MAX_READ}){
  const expected=C.expected(inst,rows),prefix=`academy_lesson_assets/${inst}/`;if(!Array.isArray(objects)||objects.length>C.MAX_OBJECTS||!Number.isSafeInteger(byteLimit)||byteLimit<0||byteLimit>C.MAX_READ)throw Error('media_limit');
  const seen=new Map(),results=[];let bytes=0;
  for(const o of objects){if(!o||typeof o.name!=='string'||!o.name.startsWith(prefix)||seen.has(o.name))throw Error('media_inventory_invalid');C.generation(o.generation);seen.set(o.name,o);}
  for(const [name,r] of expected){const o=seen.get(name),base={id:r.id,lessonId:r.lessonId};if(!o){results.push({...base,state:r.status==='reserved'?'pending_upload':'missing'});continue;}
    if(!Number.isSafeInteger(o.size)||o.size!==r.sizeBytes){results.push({...base,state:'size_mismatch'});continue;}
    if(bytes+o.size>byteLimit){results.push({...base,state:'budget_skipped'});continue;}
    // Charge the whole attempted object even if the stream fails. Never retry without a new budget.
    bytes+=o.size;try{const h=await hashStream(await open(name,o.generation),o.size);results.push({...base,state:h.size!==o.size?'size_mismatch':h.sha256===r.sha256?'verified_bytes':'hash_mismatch'});}catch{results.push({...base,state:'read_failed'});}
  }
  const orphanCount=[...seen.keys()].filter(k=>!expected.has(k)).length,counts={};for(const r of results)counts[r.state]=(counts[r.state]||0)+1;
  return {scope:'lesson_asset_byte_audit_read_only',institutionId:inst,counts,orphanCount,attemptedBytes:bytes,objectCount:objects.length,results,mutations:0,complete:!results.some(r=>['budget_skipped','read_failed'].includes(r.state))};
}
module.exports={audit};
