'use strict';
const C=require('./contract.cjs'),Q=require('../academy_practice_quizzes_logic.cjs');
function project(id,r,inst){const revision=C.scope(r,inst);Q.quizId(id);Q.expectQuiz(r,id,inst);return {id:C.id(id),revision,lessonId:C.id(r.lessonId),status:C.text(r.status),questionCount:r.questions.length};}
function audit(rows,ctx,issue){for(const r of rows)if(ctx.catalog.get(r.lessonId)?.type!=='lesson')issue('quiz_lesson_missing',r.id);}
module.exports={project,audit};
