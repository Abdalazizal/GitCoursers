'use strict';
/** Server provisioning guard. Only trusted Auth user records and explicit
 * change controls are allowed. The mobile client has no path to this module. */
const VALID_UID = /^[A-Za-z0-9_-]{1,128}$/;
const VALID_INSTITUTION = /^[A-Za-z0-9_-]{3,80}$/;
const VALID_ACTOR = /^[A-Za-z0-9_.@-]{3,128}$/;
const VALID_TICKET = /^SHCA-[A-Za-z0-9-]{8,80}$/;
function planRoleChange({uid,institutionId,role,user,operator,secondApprover,ticket}) {
  if (typeof uid !== 'string' || !VALID_UID.test(uid) ||
    typeof institutionId !== 'string' || !VALID_INSTITUTION.test(institutionId) ||
    !['student','teacher','admin'].includes(role) ||
    typeof operator !== 'string' || !VALID_ACTOR.test(operator) ||
    typeof ticket !== 'string' || !VALID_TICKET.test(ticket) ||
    !user || user.uid !== uid || user.disabled || user.emailVerified !== true) {
    throw new Error('Role provisioning requires valid identity and approved change ticket');
  }
  const previous = user.customClaims || {};
  if (previous.institutionId && previous.institutionId !== institutionId) {
    throw new Error('Cross-institution transfer is not a normal role update');
  }
  if (role === 'admin' && (typeof secondApprover !== 'string' ||
    !VALID_ACTOR.test(secondApprover) || secondApprover === operator)) {
    throw new Error('Admin role requires distinct second approver');
  }
  return {uid,institutionId,role,previousRole:previous.role || null,
    claims:{...previous,institutionId,role},operator,ticket,
    secondApprover:role === 'admin' ? secondApprover : null};
}
module.exports = {planRoleChange};
