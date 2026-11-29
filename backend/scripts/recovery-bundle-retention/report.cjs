'use strict';
const {exclusiveReport}=require('../recovery-bundle-migration/report.cjs');
function write(o,file){return exclusiveReport([o.primary,o.replica,o.reportDirectory],file,require('./plan.cjs').preview(o));}
module.exports={write};
