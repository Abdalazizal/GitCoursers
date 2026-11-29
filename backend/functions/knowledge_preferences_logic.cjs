'use strict';
const {validateTree}=require('./knowledge_validation/tree.cjs'),{template}=require('./knowledge_validation/template.cjs');
function validate(data){if(!Number.isSafeInteger(data?.expectedRevision)||data.expectedRevision<0||typeof data.payload!=='string'||Buffer.byteLength(data.payload)>500000)throw Error('invalid');let p;try{p=validateTree(JSON.parse(data.payload));}catch{throw Error('invalid');}if(p?.format!=='knowledge_preferences_v1'||!Array.isArray(p.templates)||p.templates.length>300||!(p.view===null||typeof p.view==='string'&&p.view.length<=10000))throw Error('invalid');const ids=new Set();for(const t of p.templates){template(t);if(ids.has(t.id))throw Error('invalid');ids.add(t.id);}return {payload:data.payload,expectedRevision:data.expectedRevision};}
function next(row,input){const revision=row?.revision??0;if(!Number.isSafeInteger(revision)||revision<0||revision>=Number.MAX_SAFE_INTEGER||revision!==input.expectedRevision)throw Error('conflict');return {revision:revision+1,payload:input.payload};}
module.exports={validate,next};
// Validate stored payloads before returning or restoring them.
function checked(row){if(!row||!Number.isSafeInteger(row.revision)||row.revision<1)throw Error('invalid');validate({payload:row.payload,expectedRevision:row.revision});return {revision:row.revision,payload:row.payload};}
function historyRevision(data){if(!Number.isSafeInteger(data?.revision)||data.revision<1)throw Error('invalid');return data.revision;}
function restore(current,previous,expectedRevision){const old=checked(previous);return next(checked(current),validate({payload:old.payload,expectedRevision}));}
module.exports.checked=checked;module.exports.historyRevision=historyRevision;module.exports.restore=restore;
