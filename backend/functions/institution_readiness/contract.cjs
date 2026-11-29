'use strict';
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const INST=/^[A-Za-z0-9_-]{3,80}$/;
const LIMIT=1200, MAX_TOTAL=6000, MAX_BYTES=12*1024*1024;
function id(v){if(typeof v!=='string'||!ID.test(v)||/^__.*__$/.test(v))throw Error('readiness_invalid_id');return v;}
function institution(v){if(typeof v!=='string'||!INST.test(v))throw Error('readiness_invalid_institution');return id(v);}
function revision(v){if(!Number.isSafeInteger(v)||v<1)throw Error('readiness_invalid_revision');return v;}
function list(v,max=200){if(!Array.isArray(v)||v.length>max)throw Error('readiness_invalid_list');const a=v.map(id);if(new Set(a).size!==a.length)throw Error('readiness_duplicate_id');return a;}
function text(v,max=80){if(typeof v!=='string'||v.length>max||/[\u0000-\u001f]/.test(v))throw Error('readiness_invalid_text');return v;}
function optionalId(v){return v==null||v===''?null:id(v);}
function scope(row,inst){if(!row||row.institutionId!==inst)throw Error('readiness_scope_mismatch');return revision(row.revision);}
function type(v,allowed){if(!allowed.includes(v))throw Error('readiness_invalid_type');return v;}
function exact(v,keys){return v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));}
module.exports={id,institution,revision,list,text,optionalId,scope,type,exact,LIMIT,MAX_TOTAL,MAX_BYTES};
