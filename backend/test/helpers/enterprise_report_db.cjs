'use strict';
// Minimal aggregate-query double; rejects all raw document queries except institution existence.
function database(rows,{failPaths=[]}={}){
 const reads=[];
 class Query{
  constructor(path,filters=[]){this.path=path;this.filters=filters;}
  doc(id){const path=`${this.path}/${id}`;return {id,path,collection:name=>new Query(`${path}/${name}`),get:async()=>{reads.push({path,kind:'existence'});if(!/^institutions\/[^/]+$/.test(path))throw Error('raw_read');return {exists:Object.hasOwn(rows,path)};}};}
  where(field,operator,value){return new Query(this.path,[...this.filters,[field,operator,value]]);}
  count(){return {get:async()=>{reads.push({path:this.path,kind:'count',filters:this.filters});if(failPaths.includes(this.path))throw Error('unavailable');const count=(rows[this.path]??[]).filter(r=>this.filters.every(([k,op,v])=>Object.hasOwn(r,k)&&(op==='=='?r[k]===v:op==='>'?typeof r[k]==='number'&&r[k]>v:op==='>='?typeof r[k]==='number'&&r[k]>=v:op==='<='?typeof r[k]==='number'&&r[k]<=v:false))).length;return {data:()=>({count})};}};}
 }
 return {reads,db:{collection:name=>new Query(name)}};
}
module.exports={database};
