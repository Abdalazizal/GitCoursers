'use strict';
function lineChanges(b,a){
 let start=0,end=b.length,tail=a.length;
 while(start<end&&start<tail&&b[start]===a[start])start++;
 while(end>start&&tail>start&&b[end-1]===a[tail-1]){end--;tail--;}
 const n=end-start,m=tail-start;
 if(!n&&!m)return [];
 if((n+1)*(m+1)>1000000)return [{start,end,lines:a.slice(start,tail)}];
 const w=m+1,d=new Uint32Array((n+1)*w);
 for(let i=n-1;i>=0;i--)for(let j=m-1;j>=0;j--)d[i*w+j]=b[start+i]===a[start+j]?1+d[(i+1)*w+j+1]:Math.max(d[(i+1)*w+j],d[i*w+j+1]);
 let i=0,j=0,h=null;const out=[];
 function flush(){if(h){out.push(h);h=null;}}
 while(i<n||j<m){
  if(i<n&&j<m&&b[start+i]===a[start+j]){flush();i++;j++;continue;}
  if(!h)h={start:start+i,end:start+i,lines:[]};
  if(j<m&&(i===n||d[i*w+j+1]>d[(i+1)*w+j]))h.lines.push(a[start+j++]);
  else {i++;h.end=start+i;}
 }flush();return out;
}

module.exports={lineChanges};
