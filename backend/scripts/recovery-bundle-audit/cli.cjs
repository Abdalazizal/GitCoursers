'use strict';
const A=require('./audit.cjs'),R=require('./report.cjs'),P=require('./repair.cjs');
function dispatch(cmd,o,args){const [primary,replica,...tail]=args,base={...o,primary,replica};
 if(cmd==='bundle-audit'&&tail.length>=1)return A.audit({...base,ids:tail});
 if(cmd==='bundle-audit-report'&&tail.length>=2)return R.writeReport({...base,ids:tail.slice(1)},tail[0]);
 if(cmd==='bundle-repair-preview'&&tail.length>=2)return P.preview({...base,direction:tail[0],ids:tail.slice(1)});
 if(cmd==='bundle-repair-copy'&&tail.length>=3)return P.repair({...base,direction:tail[0],ids:tail.slice(2)},tail[1]);
 throw Error('recovery_invalid_command');}
module.exports={dispatch};
