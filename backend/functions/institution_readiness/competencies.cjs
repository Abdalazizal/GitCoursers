'use strict';
const C=require('./contract.cjs'),S=require('../academy_competencies_logic.cjs');
function project(id,r,inst){const revision=C.scope(r,inst);S.expect(r,id,inst,r.courseId);return {id:C.id(id),revision,courseId:C.id(r.courseId),status:C.text(r.status),lessonIds:C.list(r.lessonIds),prerequisiteIds:C.list(r.prerequisiteIds),quizIds:C.list(r.quizIds??[],6)};}
function audit(rows,ctx,issue){for(const r of rows){if(ctx.catalog.get(r.courseId)?.type!=='course')issue('competency_course_missing',r.id);for(const l of r.lessonIds){const x=ctx.catalog.get(l);if(x?.type!=='lesson'||x.parentId!==r.courseId)issue('competency_lesson_mismatch',r.id);}for(const q of (r.quizIds??[])){const quiz=ctx.quizzes.get(q);if(!quiz||ctx.catalog.get(quiz.lessonId)?.parentId!==r.courseId)issue('competency_quiz_mismatch',r.id);}for(const p of r.prerequisiteIds){if(ctx.skills.get(p)?.courseId!==r.courseId)issue('competency_prerequisite_missing',r.id);}}}
module.exports={project,audit};
