'use strict';
const path=require('node:path'),IO=require('../institution-media-backup/io.cjs'),C=require('./contract.cjs'),{inspectContent}=require('./inspect.cjs'),{digest}=require('../../functions/institution_readiness/digest.cjs');
function verifyContent(o){const dir=IO.root(o.directory);IO.exactFiles(dir,['academic.shcaenc','media','receipt.json']);const raw=IO.read(dir,'receipt.json',512*1024);const receipt=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(raw));C.validate(receipt,o.inst,o.source);
 const actual=inspectContent({...o,academic:path.join(dir,'academic.shcaenc'),media:path.join(dir,'media')});
 if(digest(receipt)!==digest(actual.receipt))throw Error('recovery_bundle_receipt_mismatch');return actual;}
function verify(o){return verifyContent(o).summary;}
module.exports={verify,verifyContent};
