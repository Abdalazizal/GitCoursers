'use strict';
// Validation of human-reviewed caption cue data; no transcription or translation is claimed.
const MAX_CUES=3000;
const LANG=/^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8}){0,3}$/;
function validateTrack(input){
 if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['language','sourceSha256','durationMs','cues','reviewedBy'].includes(k)))throw Error('invalid_caption_track');
 if(typeof input.language!=='string'||!LANG.test(input.language)||typeof input.sourceSha256!=='string'||!/^[a-f0-9]{64}$/.test(input.sourceSha256)||!Number.isSafeInteger(input.durationMs)||input.durationMs<=0||input.durationMs>86400000||typeof input.reviewedBy!=='string'||!/^[A-Za-z0-9_-]{1,120}$/.test(input.reviewedBy))throw Error('invalid_caption_metadata');
 if(!Array.isArray(input.cues)||input.cues.length===0||input.cues.length>MAX_CUES)throw Error('invalid_caption_cues');
 let end=0;
 for(const cue of input.cues){
  if(!cue||typeof cue!=='object'||Array.isArray(cue)||Object.keys(cue).some(k=>!['startMs','endMs','text'].includes(k))||!Number.isSafeInteger(cue.startMs)||!Number.isSafeInteger(cue.endMs)||cue.startMs<end||cue.endMs<=cue.startMs||cue.endMs>input.durationMs||typeof cue.text!=='string'||cue.text.trim().length===0||cue.text.length>500||/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/.test(cue.text))throw Error('invalid_caption_cue');
  end=cue.endMs;
 }
 return input;
}
function searchCues(track,query,limit=20){
 validateTrack(track);
 if(typeof query!=='string'||query.trim().length<2||query.length>100||!Number.isSafeInteger(limit)||limit<1||limit>50)throw Error('invalid_caption_query');
 const needle=query.trim().toLocaleLowerCase();
 return track.cues.filter(c=>c.text.toLocaleLowerCase().includes(needle)).slice(0,limit).map(c=>({startMs:c.startMs,endMs:c.endMs,text:c.text}));
}
module.exports={MAX_CUES,validateTrack,searchCues};
