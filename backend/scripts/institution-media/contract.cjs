'use strict';
const C=require('../../functions/institution_readiness/contract.cjs'),A=require('../../functions/academy_lesson_assets_logic.cjs');
const MAX_OBJECTS=1200, MAX_READ=128*1024*1024;
function path(inst,row){return A.storagePath({institutionId:C.institution(inst),lessonId:row.lessonId,recordId:row.id});}
function expected(inst,rows){if(!Array.isArray(rows)||rows.length>MAX_OBJECTS)throw Error('media_limit');const out=new Map();for(const r of rows){const p=path(inst,r);if(out.has(p)||!Number.isSafeInteger(r.sizeBytes)||r.sizeBytes<12||r.sizeBytes>A.MAX_BYTES||! /^[a-f0-9]{64}$/.test(r.sha256)||!['reserved','submitted','published','rejected','revoked'].includes(r.status))throw Error('media_invalid_record');out.set(p,r);}return out;}
function generation(v){if(typeof v!=='string'||!/^[1-9][0-9]{0,30}$/.test(v))throw Error('media_invalid_generation');return v;}
module.exports={path,expected,generation,MAX_OBJECTS,MAX_READ};
