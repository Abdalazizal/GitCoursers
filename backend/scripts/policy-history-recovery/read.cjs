'use strict';
const M=require('./manifest.cjs'),R=require('./registry.cjs'),C=require('../../functions/institution_readiness/contract.cjs'),{project}=require('../institution-recovery/manifest.cjs');
async function inspect(tx,root,inst,types){const rows=[];let bytes=0;
 function add(section,id,value){const row=M.record(section,id,value,inst,types);bytes+=Buffer.byteLength(JSON.stringify(row));if(rows.length>=M.MAX_ROWS||bytes>M.MAX_BYTES)throw Error('policy_archive_size');rows.push(row);}
 for(const section of M.all){const {ref,single}=R.location(root,section);if(single){const snap=await tx.get(ref);if(snap.exists)add(section,R.sections[section].at(-1),snap.data());continue;}
  let cursor=null,count=0;for(;;){let q=ref.orderBy('__name__');if(cursor!==null)q=q.startAfter(cursor);const limit=Math.min(100,M.PER_SECTION+1-count),page=await tx.get(q.limit(limit));if(!Array.isArray(page.docs)||page.docs.length>limit)throw Error('policy_archive_page');count+=page.docs.length;if(count>M.PER_SECTION)throw Error('policy_archive_section_limit');for(const d of page.docs)add(section,d.id,d.data());if(page.docs.length<limit)break;const next=page.docs.at(-1).id;if(cursor!==null&&next<=cursor)throw Error('policy_archive_cursor');cursor=next;}
 }return rows;
}
async function snapshot({db,inst,source,types}){C.institution(inst);project(source);const root=db.collection('institutions').doc(inst);return db.runTransaction(async tx=>{if(!(await tx.get(root)).exists)throw Error('policy_archive_institution_missing');return M.make(source,inst,await inspect(tx,root,inst,types),types);},{readOnly:true});}
module.exports={inspect,snapshot};
