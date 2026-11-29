'use strict';
const {createHash}=require('node:crypto');
function approval(uid,current,base,request,proposed){return createHash('sha256').update(JSON.stringify(['knowledge-resolution-v1',uid,request.id,current.owner,current.recipient,current.role,current.revoked,current.editExpiresAtMs??null,current.revision,current.title,current.markdown,base.revision,base.title,base.markdown,request.title,request.markdown,request.choices,proposed])).digest('hex');}
module.exports={approval};
