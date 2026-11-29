'use strict';
const {sections}=require('../../functions/institution_readiness/registry.cjs');
const inst='school_1';
function empty(){return Object.fromEntries(Object.keys(sections).map(k=>[k,[]]));}
function catalog(id,type,parentId,extra={}){return {recordId:id,institutionId:inst,revision:1,type,status:'published',parentId,...extra};}
function structure(){return [catalog('field','field',null),catalog('department','department','field'),catalog('discipline','discipline','field',{departmentId:'department'}),catalog('track','track','discipline'),catalog('program','program','track'),catalog('course','course','program',{outline:[{id:'u',title:'Unit',outcome:'Outcome',durationSeconds:100}]}),catalog('lesson','lesson','course',{unitId:'u'})];}
function data(){const d=empty();d.catalog=structure().map(r=>sections.catalog.project(r.recordId,r,inst));return d;}
function manifest(){return {schema:1,institutionId:inst,data:data(),invalid:[]};}
function db(rows,exists=true){const seen=[];const root={collection(name){return {orderBy(field){if(field!=='__name__')throw Error('order');return {name,cursor:null,startAfter(cursor){this.cursor=cursor;return this;},limit(n){this.n=n;return this;}};}};}};return {seen,collection(name){if(name!=='institutions')throw Error('scope');return {doc(id){if(id!==inst)throw Error('scope');return root;}};},async runTransaction(fn,options){if(!options.readOnly)throw Error('not read only');return fn({get:async q=>{if(q===root)return {exists};seen.push(q.name);const docs=(rows[q.name]||[]).filter(x=>q.cursor===null||x.id>q.cursor).slice(0,q.n).map(x=>({id:x.id,data:()=>x.row}));return {size:docs.length,docs};}});}};}
module.exports={inst,empty,catalog,structure,data,manifest,db};
