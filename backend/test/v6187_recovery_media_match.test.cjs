'use strict';const {test}=require('node:test'),A=require('node:assert/strict'),F=require('./helpers/recovery_fixture.cjs'),M=require('../scripts/institution-recovery/manifest.cjs'),B=require('../scripts/institution-recovery/media-match.cjs');
const id='a_'+'x'.repeat(22),entry={id,lessonId:'lesson',sizeBytes:100,sha256:'a'.repeat(64)};
function manifest(extra={}){const rows=F.archive().records;return M.make(F.source,F.inst,[...rows,M.row('assets',id,{recordId:id,institutionId:F.inst,lessonId:'lesson',revision:1,filename:'secret.pdf',mimeType:'application/pdf',sizeBytes:100,sha256:'a'.repeat(64),status:'published',...extra},F.inst,F.types)],F.types);}
const match=(entries,m=manifest())=>B.match({manifest:m,inst:F.inst,types:F.types,entries});
test('matches published attachment metadata exactly and reports no content',()=>{const x=match([entry]);A.equal(x.consistent,true);A.equal(x.matched,1);A.ok(!JSON.stringify(x).includes('secret'));});
test('reports missing, changed and extra attachments separately',()=>{A.equal(match([]).missing,1);A.equal(match([{...entry,sha256:'b'.repeat(64)}]).changed,1);A.equal(match([{...entry,id:'a_'+'y'.repeat(22)}]).extra,1);});
test('rejects duplicate inventory and invalid source asset metadata',()=>{A.throws(()=>match([entry,entry]));A.throws(()=>match([],manifest({sha256:'bad'})),/invalid_asset_metadata/);});
test('unpublished records are outside published-media archive coverage',()=>{A.equal(match([],manifest({status:'reserved'})).consistent,true);});
