'use strict';
const C=require('./academy_recommendation_archive_contract.cjs'),R=require('./academy_recommendation_archive_record.cjs');
const col=root=>root.collection('academy_recommendation_archive');
const ref=(root,uid,job)=>col(root).doc(R.key(uid,job));
const decode=(s,inst,uid)=>s.exists?R.validate(s.data(),inst,uid,s.id):null;
async function owned(tx,root,uid){const docs=(await tx.get(col(root).where('studentUid','==',uid).limit(C.LIMIT+1))).docs;if(docs.length>C.LIMIT)throw Error('invalid_recommendation_archive_capacity');return docs.map(d=>decode(d,root.id,uid));}
module.exports={col,ref,decode,owned};
