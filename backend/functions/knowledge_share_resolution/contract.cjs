'use strict';
const L=require('../knowledge_collaboration_logic.cjs'),R=require('../knowledge_share_revision.cjs');
const maxConflicts=256;
function input(raw,commit=false){
 if(!raw||typeof raw!=='object'||Array.isArray(raw)||Object.keys(raw).some(k=>!['id','baseRevision','expectedCurrentRevision','title','markdown','choices',...(commit?['approval']:[])].includes(k)))throw Error('invalid');
 const id=L.identifier(raw.id),baseRevision=R.revision(raw.baseRevision),expectedCurrentRevision=R.revision(raw.expectedCurrentRevision);
 if(baseRevision>expectedCurrentRevision||typeof raw.title!=='string'||!raw.title.trim()||raw.title.length>180||typeof raw.markdown!=='string'||Buffer.byteLength(raw.markdown)>300000)throw Error('invalid');
 const choices=raw.choices??{};
 if(typeof choices!=='object'||Array.isArray(choices)||choices===null||Object.keys(choices).length>maxConflicts||Object.entries(choices).some(([k,v])=>! /^(title|body_[0-9]{1,3})$/.test(k)||!['base','local','cloud'].includes(v)))throw Error('invalid');
 if(commit&&(typeof raw.approval!=='string'||! /^[a-f0-9]{64}$/.test(raw.approval)))throw Error('invalid');
 return {id,baseRevision,expectedCurrentRevision,title:raw.title.trim(),markdown:raw.markdown,choices:Object.fromEntries(Object.entries(choices).sort(([a],[b])=>a.localeCompare(b))),...(commit?{approval:raw.approval}:{})};
}
function historical(row,revision){if(!row||row.revision!==revision||typeof row.title!=='string'||!row.title.trim()||row.title.length>180||typeof row.markdown!=='string'||Buffer.byteLength(row.markdown)>300000)throw Error('conflict');return row;}
module.exports={input,historical,maxConflicts};
