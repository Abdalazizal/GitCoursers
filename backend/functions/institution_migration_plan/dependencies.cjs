'use strict';
// A unit is embedded in its course record, not an independent write operation.
const key=(section,id)=>`${section}:${id}`;
function graph(data){
  const nodes=new Map(),weeks=new Map();
  for(const [section,rows] of Object.entries(data))for(const row of rows){nodes.set(key(section,row.id),{section,row,dependencies:new Set(),unknown:[]});if(section==='weeks'){const k=`${row.courseId}/${row.weekId}`;if(weeks.has(k))throw Error('migration_duplicate_week_identity');weeks.set(k,row.id);}}
  for(const n of nodes.values()){
    const r=n.row,add=(section,id)=>{if(id!=null)n.dependencies.add(key(section,id));},cat=id=>add('catalog',id),week=(course,id)=>{if(id==null)return;const found=weeks.get(`${course}/${id}`);if(found==null)n.unknown.push('missing_week');else add('weeks',found);};
    const target=(type,id)=>{switch(type){case 'course':case 'lesson':cat(id);break;case 'unit':cat(r.courseId);break;case 'competency':add('competencies',id);break;case 'quiz':add('quizzes',id);break;case 'assignment':add('assignments',id);break;case 'official_exam':add('exams',id);break;default:n.unknown.push('unsupported_condition');}};
    switch(n.section){
      case 'catalog':cat(r.parentId);cat(r.departmentId);r.prerequisites.forEach(cat);break;
      case 'weeks':cat(r.courseId);r.lessonIds.forEach(cat);week(r.courseId,r.previousWeekId);break;
      case 'schedules':cat(r.courseId);week(r.courseId,r.weekId);r.lessonIds.forEach(cat);break;
      case 'competencies':cat(r.courseId);r.lessonIds.forEach(cat);r.prerequisiteIds.forEach(id=>add('competencies',id));r.quizIds.forEach(id=>add('quizzes',id));break;
      case 'prerequisites':cat(r.courseId);target(r.targetType,r.targetId);r.conditions.forEach(c=>target(c.type,c.id));break;
      case 'unitGates':cat(r.courseId);break;
      case 'assets':case 'quizzes':case 'assignments':cat(r.lessonId);break;
      case 'exams':cat(r.departmentId);cat(r.trackId);break;
      default:throw Error('migration_unknown_section');
    }
  }
  return nodes;
}
module.exports={graph,key};
