'use strict';
const C=require('./academy_report_alert_contract.cjs'),S=require('./academy_report_alert_store.cjs');
async function run({db,auth,input,now=Date.now,timestamp,verifyActor}){const p=C.request(auth,input);await verifyActor(auth);if(!(await db.collection('institutions').doc(p.institutionId).get()).exists)throw Error('invalid_report_alert_institution');const result=p.action==='list'?await S.list(db,p):{item:await S.acknowledge({db,p,auth,now:now(),timestamp})};await verifyActor(auth);return {scope:'institution_report_alerts',institutionId:p.institutionId,days:p.days,...result};}
module.exports={run};
