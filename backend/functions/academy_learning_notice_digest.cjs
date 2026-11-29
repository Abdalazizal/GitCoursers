'use strict';
const {createHash}=require('node:crypto');
const L=require('./academy_training_assignments_logic.cjs');
// Firestore may reorder map keys; v2 receipts bind the domain values, not serialization order.
const LEGACY_KEYS=['notificationId','institutionId','recipientUid','eventType','courseId','lessonId','cohortId','sourceRecordId','sourceRevision','status','revision','createdOn','readOn','assignmentId','dueOn'];
const domain=row=>Object.fromEntries(Object.entries(row).filter(([k])=>!['createdAt','updatedAt'].includes(k)));
function digest(row){const d=domain(row);return createHash('sha256').update(JSON.stringify(Object.fromEntries(Object.keys(d).sort().map(k=>[k,d[k]])))).digest('hex');}
function legacy(row){const d=domain(row);if(Object.keys(d).some(k=>!LEGACY_KEYS.includes(k)))return null;return L.digest(Object.fromEntries(LEGACY_KEYS.filter(k=>Object.hasOwn(d,k)).map(k=>[k,d[k]])));}
function matches(row,receipt){if(!receipt)return false;if(receipt.schemaVersion===2)return receipt.digest===digest(row);if(receipt.schemaVersion===1)return receipt.digest===L.digest(row)||receipt.digest===legacy(row);return false;}
module.exports={digest,matches};
