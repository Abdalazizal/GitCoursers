'use strict';
const C=require('./contract.cjs'),E=require('../academy_examination_logic.cjs');
function project(id,r,inst){const revision=C.scope(r,inst);if(r.examId!==id)throw Error('readiness_identity_mismatch');const validated=E.buildExam(r);return {id:C.id(id),revision,departmentId:C.id(r.departmentId),trackId:C.id(r.courseId),status:C.type(r.status,['draft','submitted','approved','rejected','cancelled']),questionCount:validated.questions.length};}
function audit(rows,ctx,issue){for(const r of rows){const dep=ctx.catalog.get(r.departmentId),track=ctx.catalog.get(r.trackId);if(dep?.type!=='department')issue('exam_department_missing',r.id);if(track?.type!=='track')issue('exam_track_missing',r.id);else if(ctx.catalog.get(track.parentId)?.departmentId!==r.departmentId)issue('exam_department_track_mismatch',r.id);}}
module.exports={project,audit};
