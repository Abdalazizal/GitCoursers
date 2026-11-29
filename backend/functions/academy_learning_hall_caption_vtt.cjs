'use strict';
const {validateTrack}=require('./academy_learning_hall_captions_logic.cjs');
function timestamp(ms){const h=Math.floor(ms/3600000),m=Math.floor(ms/60000)%60,s=Math.floor(ms/1000)%60,r=ms%1000;return `${String(h).padStart(2,'0')}:${String(m).padStart(2,'0')}:${String(s).padStart(2,'0')}.${String(r).padStart(3,'0')}`;}
function safeCueText(value){
 // Keep cue text on one line: a user-authored newline must not become a
 // second WebVTT cue, timing header, or rendering directive.
 return value.replace(/<[^>]*>/g,'').replace(/-->/g,'-- >')
  .replace(/[\r\n\u2028\u2029]+/g,' ').replace(/\s+/g,' ').trim();
}
function toWebVtt(track){validateTrack(track);return 'WEBVTT\n\n'+track.cues.map((c,i)=>`${i+1}\n${timestamp(c.startMs)} --> ${timestamp(c.endMs)}\n${safeCueText(c.text)}\n`).join('\n');}
module.exports={toWebVtt,safeCueText};
