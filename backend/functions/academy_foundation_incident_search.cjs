'use strict';
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
const L=require('./academy_foundation_incident_logic.cjs');
const G=require('./academy_foundation_governance_policy.cjs');
const OPTIONS={status:['open','in_review','resolved'],type:['incident','risk','decision'],severity:['low','medium','high','critical']};
async function list({db,auth,input,now=Date.now()}){
 assertRoot(auth);
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['limit','cursor','status','type','severity','overdueOnly','priorityOnly'].includes(k)))throw Error('invalid_incident_search');
 const {limit,cursor}=L.page(input),filters=Object.entries(OPTIONS).filter(([key])=>input[key]!==undefined);
 for(const [key,values] of filters)if(!values.includes(input[key]))throw Error('invalid_incident_search_filter');
 for(const k of ['overdueOnly','priorityOnly'])if(input[k]!==undefined&&typeof input[k]!=='boolean')throw Error('invalid_incident_search_filter');
 const derived=input.overdueOnly===true||input.priorityOnly===true;
 const policy=G.fromSnapshot(await G.ref(db).get()),threshold=policy.riskThreshold;
 const collection=db.collection('foundation_incidents');let q=collection;
 for(const [key] of filters)q=q.where(key,'==',input[key]);
 const scanLimit=derived?200:limit;
 let page=q.orderBy('createdAtMs','desc').limit(scanLimit+1);
 if(cursor){const snap=await collection.doc(cursor).get();if(!snap.exists||!Number.isSafeInteger(snap.data().createdAtMs)||filters.some(([key])=>snap.data()[key]!==input[key]))throw Error('invalid_incident_cursor');page=page.startAfter(snap);}
 const result=await page.get(),incidents=[];let scanned=0;
 for(const d of result.docs.slice(0,scanLimit)){
  scanned++;const row=L.publicRow(d.id,d.data(),now);row.riskScore=G.score(row,policy);
  if((!input.overdueOnly||row.overdue)&&(!input.priorityOnly||(row.status!=='resolved'&&row.riskScore!==null&&row.riskScore>=threshold)))incidents.push(row);
  if(incidents.length===limit)break;
 }
 return {incidents,nextCursor:result.size>scanned?result.docs[scanned-1].id:null,scanned,riskThreshold:threshold,policyRevision:policy.revision};
}
module.exports={list};
