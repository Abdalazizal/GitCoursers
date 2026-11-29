'use strict';
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../../lib');
function files(dir){return fs.readdirSync(dir,{withFileTypes:true}).flatMap(e=>e.isDirectory()?files(path.join(dir,e.name)):[path.join(dir,e.name)]);}
test('all direct Flutter callable sites pass through shared session guard',()=>{let guarded=0;for(const p of files(root).filter(p=>p.endsWith('.dart'))){const source=fs.readFileSync(p,'utf8');if(p.endsWith('/session_bound_callable.dart'))continue;assert.doesNotMatch(source,/\.httpsCallable\(/,p);if(source.includes('.sessionCallable(')){assert.match(source,/import ['"](?:\.\.\/)+core\/security\/session_bound_callable\.dart['"]|import ['"]\.\.\/security\/session_bound_callable\.dart['"]/ ,p);guarded++;}}assert.ok(guarded>=70);});
