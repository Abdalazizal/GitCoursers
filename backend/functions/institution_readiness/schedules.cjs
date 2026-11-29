'use strict';
const C=require('./contract.cjs'),D=require('../academy_daily_schedule_logic.cjs');
function project(id,r,inst){const revision=C.scope(r,inst);D.validateRow(r,inst,r.courseId,r.weekId);if(r.recordId!==id)throw Error('readiness_identity_mismatch');const slots=[...r.plan.days,...(r.plan.exceptions||[])].flatMap(d=>d.slots||[]);const lessonIds=[...new Set(slots.map(s=>s.lessonId).filter(Boolean))];return {id:C.id(id),revision,courseId:C.id(r.courseId),weekId:C.id(r.weekId),weekRevision:C.revision(r.weekRevision),lessonIds:C.list(lessonIds,200),slotCount:slots.length};}
function audit(rows,ctx,issue){for(const r of rows){const week=ctx.weeks.get(`${r.courseId}/${r.weekId}`);if(!week){issue('schedule_week_missing',r.id);continue;}if(week.revision!==r.weekRevision)issue('schedule_week_revision_changed',r.id);const allowed=new Set(week.lessonIds);if(r.lessonIds.some(l=>!allowed.has(l)))issue('schedule_lesson_not_in_week',r.id);}}
module.exports={project,audit};
