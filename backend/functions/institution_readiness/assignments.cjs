'use strict';
const C=require('./contract.cjs'),A=require('../academy_training_assignments_logic.cjs');
function project(id,r,inst){const revision=C.scope(r,inst);A.identifier(id,A.HW);A.expectAssignment(r,id,inst);A.assignmentProfile(r);return {id:C.id(id),revision,lessonId:C.id(r.lessonId),status:C.text(r.status)};}
function audit(rows,ctx,issue){for(const r of rows)if(ctx.catalog.get(r.lessonId)?.type!=='lesson')issue('assignment_lesson_missing',r.id);}
module.exports={project,audit};
