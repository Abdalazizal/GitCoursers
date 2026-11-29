'use strict';const {test}=require('node:test'),A=require('node:assert/strict'),{cell}=require('../functions/safe_csv.cjs');
test('formula prefixes, whitespace and invisible characters are neutralized without deleting text',()=>{for(const text of ['=1+1',' +2','\tformula','\rtext','\ntext','\ufeff@x','\u200b=1','＝1','-2'])A.equal(cell(text),'"\''+text+'"');});
test('embedded delimiters and quotes preserved; Arabic and empty cells unaffected',()=>{A.equal(cell('أكاديمية'),'"أكاديمية"');A.equal(cell('a,"b"'),'"a,""b"""');A.equal(cell(null),'""');A.equal(cell(15),'"15"');});
