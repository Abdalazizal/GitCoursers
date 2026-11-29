'use strict';
const P=require('./academy_assistant_policy.cjs');
const B=require('./academy_assistant_budget.cjs');
const {assertRoot}=require('./academy_foundation_admin_logic.cjs');
async function read({db,auth,input,now=new Date()}){assertRoot(auth);P.exact(input,['institutionId','days']);if(![7,14,30].includes(input.days))throw Error('invalid_assistant_usage_period');const root=P.rootFor(db,input.institutionId),day=B.dayOf(now);return db.runTransaction(async tx=>{const policy=await P.readPolicy(tx,root),items=[];for(let i=0;i<input.days;i++){const date=B.dayOf(new Date(now.getTime()-i*86400000));items.push(B.usage(await tx.get(root.collection('academy_assistant_daily_usage').doc(date)),date));}return {dayUtc:day,policy,items,scope:'reserved_requests_not_provider_billing',externalTotal:items.reduce((a,x)=>a+x.external,0),localTotal:items.reduce((a,x)=>a+x.local,0)};});}
module.exports={read};
