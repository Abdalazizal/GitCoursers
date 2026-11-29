'use strict';
const Q=require('./academy_enterprise_report_query.cjs');
async function report(root,range,db){const col=db.collection('foundation_audit').where('institutionId','==',root.id).where('action','==','participation_wallet_backfill').where('administrative','==',true);const values=await Q.counts({total:col,inRange:Q.within(col,'createdAtMs',range)});return {values,inconsistent:values.inRange>values.total};}
module.exports={report};
