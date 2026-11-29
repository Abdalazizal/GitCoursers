'use strict';
const F=require('./rehearsal_fixture.cjs'),{build}=require('../../scripts/institution-rehearsal-batch/plan.cjs'),B=require('../../scripts/institution-rehearsal-batch/run.cjs');
function large(n=205){return F.archive([...F.F.structure(),...Array.from({length:n},(_,i)=>F.F.catalog('extra'+i,'field',null))]);}
function args(m=large()){const a=F.args(m);return {...a,approval:build(m,a.inst,a.types).report.approval};}
module.exports={...F,large,args,build,...B};
