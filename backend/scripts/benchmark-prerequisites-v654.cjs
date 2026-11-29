'use strict';
/** Synthetic CPU-only benchmark. Never interpret as a Firebase/load/security test. */
const {performance}=require('node:perf_hooks');
const assert=require('node:assert/strict');
const S=require('../functions/academy_prerequisite_cohort_logic.cjs');
const Logic=require('../functions/academy_prerequisite_logic.cjs');
const count=10000;
let result={satisfied:0,blocked:0,waived:0,advisory:0};
const start=performance.now();
for(let i=0;i<count;i++){
  result=S.add(result,i%4===0?{allowed:true,satisfied:true,reason:'requirements_met'}:
    i%4===1?{allowed:false,satisfied:false,reason:'prerequisites_missing'}:
      i%4===2?{allowed:true,reason:'approved_exemption'}:
        {allowed:true,satisfied:false,reason:'advisory_only'});
}
const calcMs=Math.round((performance.now()-start)*100)/100;
assert.equal(Object.values(result).reduce((a,b)=>a+b,0),count);
const graph=[];
for(let i=0;i<80;i++)graph.push({status:'published',targetType:'lesson',
  targetId:`n_${i}`,conditions:[{type:'lesson',id:`n_${i+1}`} ]});
const gStart=performance.now();
assert.equal(Logic.cycles(graph),false);
const cycleMs=Math.round((performance.now()-gStart)*100)/100;
console.log(JSON.stringify({kind:'synthetic_cpu_only_not_firebase',records:count,
  rollup:result,calcMs,graphNodes:graph.length,cycleMs},null,2));
