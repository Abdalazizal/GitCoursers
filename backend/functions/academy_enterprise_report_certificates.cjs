'use strict';
const Q=require('./academy_enterprise_report_query.cjs');
async function report(root,range){
 const cert=root.collection('academy_completion_certificates'),grants=root.collection('academy_completion_certificate_grants');
 const active=grants.where('status','==','active');
 const values=await Q.counts({total:cert,active:cert.where('status','==','active'),revoked:cert.where('status','==','revoked'),issuedInRange:Q.within(cert,'issuedAtMs',range),grants,storedActiveGrants:active,expiredActiveGrants:active.where('expiresAtMs','<=',range.toMs).where('expiresAtMs','>',0),revokedGrants:grants.where('status','==','revoked')});
 const p=Q.partition(values.total,[values.active,values.revoked]),g=Q.partition(values.grants,[values.storedActiveGrants,values.revokedGrants]);
 return {values:{...values,unclassified:p.unclassified,unclassifiedGrants:g.unclassified},inconsistent:p.inconsistent||g.inconsistent||values.expiredActiveGrants>values.storedActiveGrants||values.issuedInRange>values.total};
}
module.exports={report};
