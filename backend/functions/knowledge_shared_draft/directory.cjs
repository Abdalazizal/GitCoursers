'use strict';
const C=require('./contract.cjs'),L=require('../knowledge_collaboration_logic.cjs');
async function page({db,uid,input,authorize}){
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['cursor','limit'].includes(k)))throw Error('invalid');
 const limit=input.limit??25;if(!Number.isInteger(limit)||limit<1||limit>25)throw Error('invalid');
 const cursor=input.cursor==null?null:L.identifier(input.cursor);
 let q=C.collection(db,uid).where('deleted','==',false).orderBy('__name__');if(cursor)q=q.startAfter(cursor);
 const snap=await q.limit(limit+1).get(),docs=snap.docs.slice(0,limit);
 const items=docs.map(doc=>{const row=C.stored(doc.data(),uid);if(row.deleted)throw Error('invalid');return {id:L.identifier(doc.id),version:row.version,baseRevision:row.baseRevision,updatedAtMs:row.updatedAtMs};});
 await authorize();return {items,nextCursor:snap.docs.length>limit?docs.at(-1).id:null};
}
module.exports={page};
