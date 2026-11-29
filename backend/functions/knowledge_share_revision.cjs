'use strict';
const L = require('./knowledge_collaboration_logic.cjs');
const W = require('./knowledge_share_access_window.cjs');
function view(row, uid) {
  L.access(row, uid);
  return {title:row.title, markdown:row.markdown, revision:row.revision,
    canEdit:row.owner===uid||W.recipientCanEdit(row), lastEditor:row.lastEditor,
    ...(Object.hasOwn(row,'editExpiresAtMs')?{editExpiresAtMs:row.editExpiresAtMs}:{}),
    isOwner:row.owner===uid, role:row.role};
}
function revision(value) {
  if (!Number.isSafeInteger(value)||value<1||value>=Number.MAX_SAFE_INTEGER) throw Error('invalid');
  return value;
}
// A retry that already matches the stored content does not create a revision.
// No operation can use this shortcut to bypass live edit permission.
function update(current, data, uid, base) {
  L.access(current,uid,true);
  const expected=revision(data.expectedRevision);
  revision(current.revision);
  if(expected>current.revision) throw Error('conflict');
  // Validate input even on the no-op path.
  const proposal=L.edit(current,{...data,expectedRevision:current.revision},uid);
  if(proposal.title===current.title&&proposal.markdown===current.markdown) return {row:current,unchanged:true,merged:false};
  const merged=expected!==current.revision;
  const row=merged?L.mergeEdit(current,data,uid,base):proposal;
  if(row.title===current.title&&row.markdown===current.markdown) return {row:current,unchanged:true,merged};
  return {row,unchanged:false,merged};
}
module.exports={view,revision,update};
