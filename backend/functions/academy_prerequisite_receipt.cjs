'use strict';
/** Canonical hash for new prerequisite records, stable across Firestore's map
 * serialization order. Audit receipts include all domain fields, not timestamps.
 */
const {createHash}=require('node:crypto');
function canonical(x){
  if(Array.isArray(x))return x.map(canonical);
  if(x!==null&&typeof x==='object'&&Object.getPrototypeOf(x)===Object.prototype)
    return Object.fromEntries(Object.keys(x).sort().map(k=>[k,canonical(x[k])]));
  return x;
}
function digest(row){
  const {createdAt,updatedAt,...domain}=row;
  return createHash('sha256').update(JSON.stringify(canonical(domain))).digest('hex');
}
module.exports={digest,canonical};
