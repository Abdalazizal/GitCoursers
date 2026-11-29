'use strict';
// Firestore document IDs cannot be paths, reserved names or control strings.
function identifier(value){
 if(typeof value!=='string'||!value.length||value.length>128||value.trim()!==value||/[\/\u0000-\u001f\u007f]/u.test(value)||value==='.'||value==='..'||/^__.*__$/u.test(value))throw Error('invalid');
 return value;
}
module.exports={identifier};
