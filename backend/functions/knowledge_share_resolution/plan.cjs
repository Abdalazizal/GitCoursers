'use strict';
const {regions}=require('./regions.cjs'),C=require('./contract.cjs');
const {merge}=require('../knowledge_grapheme_merge.cjs');
const eq=(a,b)=>a.length===b.length&&a.every((v,i)=>v===b[i]);
function plan(base,local,cloud,choices){
 const conflicts=[],used=new Set();
 function choose(id,kind,old,mine,theirs,start,end){
  if(eq(mine,theirs)||eq(old,theirs))return mine;
  if(eq(old,mine))return theirs;
  if(kind==='body'&&old.length===1&&mine.length===1&&theirs.length===1){try{return [merge(old[0],mine[0],theirs[0])];}catch(e){if(e.message!=='conflict')throw e;}}
  const pick=choices[id];if(pick)used.add(id);
  conflicts.push({id,kind,start,end,base:old.join('\n'),local:mine.join('\n'),cloud:theirs.join('\n'),choice:pick??null});
  return pick==='base'?old:pick==='cloud'?theirs:mine;
 }
 const title=choose('title','title',[base.title],[local.title],[cloud.title],0,0)[0];
 let markdown;
 if(local.markdown===cloud.markdown||cloud.markdown===base.markdown)markdown=local.markdown;
 else if(local.markdown===base.markdown)markdown=cloud.markdown;
 else{
  const lines=base.markdown.split('\n'),out=[];let at=0,n=0;
  for(const region of regions(base.markdown,local.markdown,cloud.markdown)){
   for(let i=at;i<region.start;i++)out.push(lines[i]);
   for(const line of choose(`body_${n++}`,'body',region.base,region.local,region.cloud,region.start,region.end))out.push(line);
   at=region.end;
  }
  for(let i=at;i<lines.length;i++)out.push(lines[i]);markdown=out.join('\n');
 }
 if(conflicts.length>C.maxConflicts||Object.keys(choices).some(k=>!used.has(k)))throw Error('invalid');
 const ready=conflicts.every(c=>c.choice!==null);
 if(ready&&(Buffer.byteLength(markdown)>300000||!title.trim()||title.length>180))throw Error('invalid');
 return {status:ready?'ready':'needs_choices',conflicts,proposed:ready?{title,markdown}:null};
}
module.exports={plan};
