'use strict';
const {lineChanges}=require('./line_changes.cjs');
// Half-open edit intervals; insertions at the same start conflict. A change
// ending at a following insertion's start is independent, just as in mergeLines.
function overlap(a,b){return a.start===b.start||!(a.end<=b.start||b.end<=a.start);}
function apply(lines,start,end,changes){const out=[];let at=start;for(const h of changes){for(let i=at;i<h.start;i++)out.push(lines[i]);for(const line of h.lines)out.push(line);at=h.end;}for(let i=at;i<end;i++)out.push(lines[i]);return out;}
function regions(base,local,cloud){
 const b=base.split('\n'),l=lineChanges(b,local.split('\n')),r=lineChanges(b,cloud.split('\n'));
 // Keep the plan bounded even for highly fragmented content. A whole-body
 // explicit choice is safer than returning an incomplete merge.
 if(l.length+r.length>510)return [{start:0,end:b.length,base:b,local:local.split('\n'),cloud:cloud.split('\n')}];
 const sorted=[...l.map(h=>({...h,side:'local'})),...r.map(h=>({...h,side:'cloud'}))].sort((a,b)=>a.start-b.start||a.end-b.end);
 const groups=[];let g=null;
 for(const h of sorted){if(!g||!overlap(g,h)){g={start:h.start,end:h.end,local:[],cloud:[]};groups.push(g);}else g.end=Math.max(g.end,h.end);g[h.side].push(h);}
 return groups.map(g=>({start:g.start,end:g.end,base:b.slice(g.start,g.end),local:apply(b,g.start,g.end,g.local),cloud:apply(b,g.start,g.end,g.cloud)}));
}
module.exports={regions};
