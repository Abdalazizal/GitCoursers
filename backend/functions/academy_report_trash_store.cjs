'use strict';
const C=require('./academy_report_trash_contract.cjs');
const A=require('./academy_report_archive_contract.cjs');
const archive=require('./academy_report_archive_store.cjs');
const collection=root=>root.collection('academy_enterprise_report_trash');
async function prepareMove({tx,root,items,auth,reason,now}){const out=[];for(const item of items){const source=archive.collection(root).doc(item.id),dest=collection(root).doc(item.id),s=await tx.get(source);if(!s.exists||(await tx.get(dest)).exists)throw Error('report_trash_conflict');const snapshot=A.validate(s.data(),root.id,item.id);if(snapshot.digest!==item.digest)throw Error('report_trash_conflict');const row=C.row(snapshot,auth,reason,now);C.validate(row,root.id,item.id);out.push({source,dest,row});}return out;}
function move(tx,prepared){for(const {source,dest,row} of prepared){tx.create(dest,row);tx.delete(source);}}
async function get(root,id,tx){const ref=collection(root).doc(id),s=await(tx?tx.get(ref):ref.get());if(!s.exists)throw Error('report_trash_not_found');return C.validate(s.data(),root.id,id);}
async function list(root,p,now){let q=collection(root).where('days','==',p.days).orderBy('removedAtMs','desc').orderBy('__name__','desc');if(p.cursor){const s=await collection(root).doc(p.cursor).get();if(!s.exists||C.validate(s.data(),root.id,p.cursor).days!==p.days)throw Error('invalid_report_trash_cursor');q=q.startAfter(s);}const s=await q.limit(C.PAGE+1).get(),docs=s.docs.slice(0,C.PAGE);return {items:docs.map(d=>C.summary(C.validate(d.data(),root.id,d.id),now)),nextCursor:s.docs.length>C.PAGE?docs.at(-1).id:null};}
module.exports={collection,prepareMove,move,get,list};
