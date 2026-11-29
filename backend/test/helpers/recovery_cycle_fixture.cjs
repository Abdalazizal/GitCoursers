'use strict';
const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),F=require('./recovery_fixture.cjs');
function fixture(t){const root=fs.mkdtempSync(path.join(os.tmpdir(),'shca-cycle-'));t.after(()=>fs.rmSync(root,{recursive:true,force:true}));const dirs=['primary','replica','reports'].map(n=>{const d=path.join(root,n);fs.mkdirSync(d);return d;});return {root,raw:{version:1,institutionId:F.inst,sourceProject:F.source,primaryDirectory:dirs[0],replicaDirectory:dirs[1],reportDirectory:dirs[2],keep:2,days:30}};}
module.exports={fixture};
