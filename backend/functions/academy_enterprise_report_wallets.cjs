'use strict';
const Q=require('./academy_enterprise_report_query.cjs');
async function report(root){
 const wallets=root.collection('academy_participation_wallets');
 const values=await Q.counts({wallets,large:wallets.where('revision','>',2000),empty:wallets.where('revision','==',0),extendedLimit:wallets.where('revision','>',100000)});
 return {values,inconsistent:values.large+values.empty>values.wallets||values.extendedLimit>values.large};
}
module.exports={report};
