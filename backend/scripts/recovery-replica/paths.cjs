'use strict';
const fs=require('node:fs'),path=require('node:path'),{parse}=require('../recovery-inventory/contract.cjs');
function root(value){const stat=fs.lstatSync(value);if(!stat.isDirectory()||stat.isSymbolicLink())throw Error('recovery_invalid_destination');return fs.realpathSync(value);}
function roots(source,destination){const from=root(source),to=root(destination);const inside=(a,b)=>{const r=path.relative(a,b);return r===''||(!path.isAbsolute(r)&&r!=='..'&&!r.startsWith('..'+path.sep));};if(inside(from,to)||inside(to,from))throw Error('recovery_replica_overlapping_directories');return {from,to};}
function names(list){if(!Array.isArray(list)||list.length<1||list.length>20||list.some(x=>typeof x!=='string'||!parse(x))||new Set(list).size!==list.length)throw Error('recovery_replica_invalid_selection');return [...list].sort();}
module.exports={roots,names};
