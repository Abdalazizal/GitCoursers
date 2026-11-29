'use strict';
const C=require('./contract.cjs'),G=require('../academy_unit_availability_logic.cjs');
function project(id,r,inst){const revision=C.scope(r,inst);G.checkPolicy(r,r.courseId,r.unitId,inst);if(r.key!==id)throw Error('readiness_identity_mismatch');return {id:C.id(id),revision,courseId:C.id(r.courseId),unitId:C.id(r.unitId),previousUnitId:r.requiresPrevious?C.id(r.previousUnitId):null};}
function audit(rows,ctx,issue){for(const r of rows){const units=ctx.units.get(r.courseId);if(!units?.has(r.unitId))issue('unit_gate_target_missing',r.id);if(r.previousUnitId&&(!units?.has(r.previousUnitId)||r.previousUnitId===r.unitId))issue('unit_gate_previous_invalid',r.id);}}
module.exports={project,audit};
