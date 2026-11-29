'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {toWebVtt,safeCueText}=require('../functions/academy_learning_hall_caption_vtt.cjs');
const track={language:'ar',sourceSha256:'a'.repeat(64),durationMs:10000,reviewedBy:'reviewer',cues:[{startMs:0,endMs:5000,text:'مرحبا\n00:00:01.000 --> 00:00:02.000\nWEBVTT'}]};
test('cue text cannot inject extra WebVTT timing blocks',()=>{
 const vtt=toWebVtt(track);
 assert.equal((vtt.match(/-->/g)||[]).length,1);
 assert.equal((vtt.match(/WEBVTT/g)||[]).length,2); // header and harmless inline text
 assert.match(vtt,/مرحبا 00:00:01.000 -- > 00:00:02.000 WEBVTT/);
});
test('HTML-like markup and line separators do not become directives',()=>{
 assert.equal(safeCueText('نص <b>هام</b>\u2028مكمل\r\nثالث'),'نص هام مكمل ثالث');
});
test('track validation still rejects control characters',()=>{
 assert.throws(()=>toWebVtt({...track,cues:[{startMs:0,endMs:1000,text:'x\u0001y'}]}));
});
