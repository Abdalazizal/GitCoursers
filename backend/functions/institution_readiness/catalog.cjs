'use strict';
const C=require('./contract.cjs');
const W=require('../academy_workflow_logic.cjs');
const parents={field:null,department:'field',discipline:'field',track:'discipline',program:'track',course:'program',lesson:'course'};
function project(id,row,inst){const revision=C.scope(row,inst);if(row.recordId!==id)throw Error('readiness_identity_mismatch');const type=C.type(row.type,Object.keys(parents));const parentId=C.optionalId(row.parentId);if(Boolean(parents[type])!==Boolean(parentId))throw Error('readiness_invalid_parent');
 const unitIds=type==='course'?W.courseProfile(row).outline.map(u=>u.id):[];
 const lesson=type==='lesson'?W.lessonProfile(row):null;
 return {id:C.id(id),revision,type,status:C.type(row.status,['draft','submitted','published','rejected','archived','retired']),parentId,departmentId:type==='discipline'?C.optionalId(row.departmentId):null,unitIds,unitId:lesson?C.optionalId(lesson.unitId):null,prerequisites:lesson?C.list(lesson.prerequisites,8):[]};}
function audit(rows,ctx,issue){for(const r of rows){if(r.parentId){const parent=ctx.catalog.get(r.parentId);if(!parent||parent.type!==parents[r.type])issue('catalog_parent_missing',r.id);else if(r.status==='published'&&parent.status!=='published')issue('catalog_parent_unpublished',r.id);}
 if(r.departmentId){const dep=ctx.catalog.get(r.departmentId);if(!dep||dep.type!=='department'||dep.parentId!==r.parentId)issue('catalog_department_mismatch',r.id);}
 if(r.type==='lesson'){if(r.unitId&&!ctx.units.get(r.parentId)?.has(r.unitId))issue('lesson_unit_missing',r.id);for(const p of r.prerequisites){const target=ctx.catalog.get(p);if(!target||target.type!=='lesson'||target.parentId!==r.parentId)issue('lesson_prerequisite_missing',r.id);}}
 }}
module.exports={project,audit,parents};
