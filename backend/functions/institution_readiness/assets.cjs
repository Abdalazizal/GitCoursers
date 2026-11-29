'use strict';
const C=require('./contract.cjs'),A=require('../academy_lesson_assets_logic.cjs');
function project(id,r,inst){const revision=C.scope(r,inst);if(r.recordId!==id)throw Error('readiness_identity_mismatch');A.validateRequest({...r,assetId:id});return {id:C.id(id),revision,lessonId:C.id(r.lessonId),status:C.text(r.status),sizeBytes:r.sizeBytes,sha256:r.sha256};}
function audit(rows,ctx,issue){for(const r of rows){if(ctx.catalog.get(r.lessonId)?.type!=='lesson')issue('asset_lesson_missing',r.id);}}
module.exports={project,audit};
