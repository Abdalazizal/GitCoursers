'use strict';
const C=require('../recovery-bundle-audit/catalog.cjs'),A=require('../recovery-bundle-audit/audit.cjs'),E=require('./evidence.cjs'),P=require('./policy.cjs'),I=require('../../functions/institution_readiness/contract.cjs'),M=require('../institution-recovery/manifest.cjs'),R=require('../recovery-replica/paths.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
function preview(o){I.institution(o.inst);M.project(o.source);const policy=P.parse(o.policy),now=o.now??Date.now();if(!Number.isSafeInteger(now)||now<0)throw Error('recovery_bundle_retention_clock');
 R.roots(o.primary,o.reportDirectory);R.roots(o.replica,o.reportDirectory);
 const catalog=C.catalog(o.primary,o.replica),ids=catalog.rows.map(r=>r.runId),reasons=[];let matched=0,unmatched=0,invalidReports=0,distinct=0,rows=[];
 if(ids.length===0)reasons.push('empty');else if(ids.length>C.MAX_RUNS)reasons.push('catalog_limit');
 else{
  const before=E.reports({directory:o.reportDirectory,inst:o.inst,source:o.source}),audit=A.audit({...o,ids}),after=E.reports({directory:o.reportDirectory,inst:o.inst,source:o.source});
  invalidReports=Math.max(before.invalid,after.invalid);const evidence=E.reconcile(audit,before.rows);matched=evidence.rows.length;unmatched=evidence.unmatched;
  if(invalidReports)reasons.push('invalid_reports');if(unmatched)reasons.push('unmatched_evidence');
  if(digest([...before.rows].sort())!==digest([...after.rows].sort())||digest(catalog)!==digest(C.catalog(o.primary,o.replica)))reasons.push('catalog_changed');
  const plan=P.select(evidence.rows,policy,now);distinct=plan.distinct;if(plan.hold)reasons.push('minimum_or_clock');
  rows=plan.rows.map(r=>reasons.length?{...r,decision:'hold'}:r);
 }
 const report={scope:'academic_media_bundle_retention_preview_v1',institutionId:o.inst,sourceProject:o.source,checkedAt:new Date(now).toISOString(),policy,catalogRuns:ids.length,matched,unmatched,invalidReports,distinct,reasons,rows,reviewCandidates:rows.filter(r=>r.decision==='review_candidate').length,hold:reasons.length>0,datesAuthenticated:false,remoteWrites:0,deleted:0};return {...report,planDigest:digest(report)};
}
module.exports={preview};
