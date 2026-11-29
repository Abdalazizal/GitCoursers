'use strict';
/** Student-owned, UNVERIFIED learning positions and annotations only.
 * Never use these records for attendance, grades, unlock, mastery or completion.
 */
const {createHash}=require('node:crypto');
const TYPES=new Set(['reading','video','audio','pdf']);
const ID=/^[A-Za-z0-9_-]{1,120}$/;
const SHA=/^[a-f0-9]{64}$/;
const PUBLIC_SCOPE='private_student_notes_not_official_evidence';
const MAX_ANCHORS=24;
const MAX_NOTE=1500;
const MAX_REQUEST=7000;
const keys={
  read:new Set(['institutionId','action','lessonId','cohortId','mediaKind','sourceHash']),
  save:new Set(['institutionId','action','lessonId','cohortId','mediaKind','sourceHash',
    'expectedRevision','positionMs','durationMs','page','note','anchors','consent','acknowledgeSourceChange']),
  remove:new Set(['institutionId','action','lessonId','cohortId','mediaKind','sourceHash','expectedRevision']),
};
const hash=(s)=>createHash('sha256').update(s).digest('hex');
function requireId(value){if(typeof value!=='string'||!ID.test(value))throw Error('invalid_learning_hall_id');return value;}
function boundedInt(value,max){return Number.isSafeInteger(value)&&value>=0&&value<=max;}
function canonical(value){if(Array.isArray(value))return `[${value.map(canonical).join(',')}]`;if(value&&typeof value==='object')return `{${Object.keys(value).sort().map(k=>JSON.stringify(k)+':'+canonical(value[k])).join(',')}}`;return JSON.stringify(value);}
function recordId(uid,cohort,lesson,kind,source){return `hj_${hash([uid,cohort,lesson,kind,source].join('|')).slice(0,48)}`;}
function validateRequest(input){
  if(!input||typeof input!=='object'||Array.isArray(input)||
    JSON.stringify(input).length>MAX_REQUEST||!keys[input.action])throw Error('invalid_learning_hall_request');
  if(Object.keys(input).some(k=>!keys[input.action].has(k)))throw Error('unexpected_learning_hall_field');
  requireId(input.institutionId);requireId(input.lessonId);requireId(input.cohortId);
  if(!TYPES.has(input.mediaKind)||typeof input.sourceHash!=='string'||!SHA.test(input.sourceHash))
    throw Error('invalid_learning_hall_source');
  if(input.action!=='read'&&(!boundedInt(input.expectedRevision,100000)))throw Error('invalid_learning_hall_revision');
  if(input.action==='save'){
    if(input.consent!==true)throw Error('learning_hall_consent_required');
    if(typeof input.note!=='string'||input.note.length>MAX_NOTE||
      input.note.includes('\u0000'))throw Error('invalid_learning_hall_note');
    if(!boundedInt(input.positionMs,86400000)||!boundedInt(input.durationMs,86400000)||
      input.durationMs>0&&input.positionMs>input.durationMs||
      !boundedInt(input.page,50000))throw Error('invalid_learning_hall_position');
    if(input.mediaKind!=='pdf'&&input.page!==0)throw Error('invalid_learning_hall_page');
    if(input.mediaKind==='pdf'&&input.positionMs!==0)throw Error('invalid_learning_hall_position');
    if(!Array.isArray(input.anchors)||input.anchors.length>MAX_ANCHORS)throw Error('invalid_learning_hall_anchors');
    const seen=new Set();
    for(const a of input.anchors){
      if(!a||typeof a!=='object'||Array.isArray(a)||Object.keys(a).some(k=>!['at','label'].includes(k))||
        !boundedInt(a.at,input.mediaKind==='pdf'?50000:86400000)||
        typeof a.label!=='string'||a.label.trim().length<1||a.label.length>100||
        seen.has(`${a.at}|${a.label.trim()}`))throw Error('invalid_learning_hall_anchor');
      seen.add(`${a.at}|${a.label.trim()}`);
      if(input.mediaKind!=='pdf'&&input.durationMs>0&&a.at>input.durationMs)
        throw Error('invalid_learning_hall_anchor');
    }
    if(input.acknowledgeSourceChange!=null&&typeof input.acknowledgeSourceChange!=='boolean')
      throw Error('invalid_learning_hall_acknowledgement');
  }
  return input;
}
function validateRecord(row,id,uid,institutionId,cohortId,lessonId,mediaKind,sourceHash){
  if(!row)return null;
  if(row.schemaVersion!==1||row.id!==id||row.ownerUid!==uid||
    row.institutionId!==institutionId||row.cohortId!==cohortId||
    row.lessonId!==lessonId||row.mediaKind!==mediaKind||row.sourceHash!==sourceHash||
    row.scope!==PUBLIC_SCOPE||!boundedInt(row.revision,100000)||row.revision===0||
    row.deleted!==false&&row.deleted!==true||typeof row.sourceVersion!=='string'||
    row.sourceVersion.length>120||typeof row.note!=='string'||row.note.length>MAX_NOTE||
    !boundedInt(row.positionMs,86400000)||!boundedInt(row.durationMs,86400000)||
    !boundedInt(row.page,50000)||!Array.isArray(row.anchors)||row.anchors.length>MAX_ANCHORS||
    typeof row.updatedAt!=='string'||!Number.isFinite(Date.parse(row.updatedAt))||
    typeof row.enrollmentRecordId!=='string'||row.enrollmentRecordId.length>160)
    throw Error('learning_hall_record_integrity_failed');
  return row;
}
function digest(row){return hash(canonical(row));}
function view(row,sourceVersion){if(!row)return {revision:0,item:null,sourceChanged:false,scope:PUBLIC_SCOPE};
  const {revision,mediaKind,sourceHash,positionMs,durationMs,page,note,anchors,updatedAt,deleted}=row;
  return {revision,item:deleted?null:{mediaKind,sourceHash,positionMs,durationMs,page,note,anchors,updatedAt},
    sourceChanged:!deleted&&sourceVersion!==row.sourceVersion,scope:PUBLIC_SCOPE};}
module.exports={TYPES,PUBLIC_SCOPE,MAX_ANCHORS,MAX_NOTE,validateRequest,validateRecord,
  recordId,digest,view,hash,requireId};
