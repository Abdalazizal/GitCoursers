'use strict';
const L=require('./institution_visual_profile_logic.cjs'),{digest}=require('./institution_readiness/digest.cjs');
function input(data,commit){
 const keys=['expectedRevision','revisions',...(commit?['approval']:[])];
 if(!L.exact(data,keys)||!Array.isArray(data.revisions)||data.revisions.length<1||data.revisions.length>20||new Set(data.revisions).size!==data.revisions.length||L.revision(data.expectedRevision)<2||data.revisions.some(n=>L.revision(n)<1||n>=data.expectedRevision)||(commit&&(typeof data.approval!=='string'||! /^[a-f0-9]{64}$/.test(data.approval))))throw Error('invalid');
 return {...data,revisions:[...data.revisions].sort((a,b)=>a-b)};
}
async function run({db,ref,data,authorize,commit=false}){
 const request=input(data,commit);
 return db.runTransaction(async tx=>{
  const current=L.current((await tx.get(ref)).data());if(current.revision!==request.expectedRevision)throw Error('conflict');
  const refs=request.revisions.map(r=>ref.collection('history').doc(String(r))),rows=[];
  for(let i=0;i<refs.length;i++){const snap=await tx.get(refs[i]);if(!snap.exists)throw Error('missing');const row=L.checked(snap.data());if(row.revision!==request.revisions[i])throw Error('corrupt');rows.push(row);}
  const approval=digest(['visual-history-prune-v1',ref.id,current.revision,current.digest,rows.map(r=>[r.revision,r.digest])]);
  await authorize();if(commit){if(request.approval!==approval)throw Error('conflict');for(const item of refs)tx.delete(item);}
  return {currentRevision:current.revision,revisions:request.revisions,approval,deleted:commit?refs.length:0};
 });
}
module.exports={run};
