'use strict';
const L=require('./knowledge_collaboration_logic.cjs'),R=require('./knowledge_share_revision.cjs');
function poll(row,uid,input){L.access(row,uid);const revision=R.revision(input.knownRevision);if(revision>row.revision)throw Error('conflict');const view=R.view(row,uid);return revision===row.revision?{changed:false,revision:view.revision,canEdit:view.canEdit,isOwner:view.isOwner,role:view.role,editExpiresAtMs:view.editExpiresAtMs??null}:{changed:true,...view};}
module.exports={poll};
