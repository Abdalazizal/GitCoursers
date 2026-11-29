'use strict';
const M=require('../institution_readiness/manifest.cjs'),{digest}=require('../institution_readiness/digest.cjs'),{graph}=require('./dependencies.cjs'),{classify}=require('./classify.cjs'),{order}=require('./order.cjs');
function plan(source,target,inst){
  M.validate(source,inst);M.validate(target,inst);const s=M.summarize(source,inst),t=M.summarize(target,inst),nodes=graph(source.data),dest=graph(target.data),layout=order(nodes);
  const groups={},byKey=new Map();for(const [id,n] of nodes){const action=classify(n.row,dest.get(id)?.row);byKey.set(id,action);groups[action]=(groups[action]||0)+1;}
  const targetOnly=[...dest.keys()].filter(k=>!nodes.has(k)).sort();const conflicts=new Set(['target_newer','same_revision_conflict','review_update']);
  const rows=[],unresolved=new Set(layout.blocked);for(const wave of layout.waves){for(const id of wave){const n=nodes.get(id),action=byKey.get(id);const blockedBy=[...n.dependencies].filter(d=>unresolved.has(d));if(conflicts.has(action)||blockedBy.length)unresolved.add(id);rows.push({key:id,action,dependencies:[...n.dependencies].sort(),blockedBy,requiresReview:unresolved.has(id)});}}
  const result={schema:1,scope:'metadata_planning_only_no_write',institutionId:inst,sourceFingerprint:s.fingerprint,targetFingerprint:t.fingerprint,sourceIssueCount:s.issueCount,targetIssueCount:t.issueCount,counts:groups,targetOnlyPreserved:targetOnly,dependencyBlocked:layout.blocked,missing:layout.missing,waves:layout.waves,rows,unresolved:[...unresolved].sort(),mutations:0,canApply:false};
  result.planFingerprint=digest(result);return result;
}
module.exports={plan};
