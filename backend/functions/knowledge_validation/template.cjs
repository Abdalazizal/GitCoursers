'use strict';
const F=require('./fields.cjs');
const Fields=require('./template_fields.cjs');
const optional=(r,k,f)=>F.optional(r,k,f);
const priorities=['low','normal','high'],icons=['dashboard','book','science','code','compare','star'],colors=['default','teal','indigo','amber','rose','green'];
function template(t){if(!F.obj(t)||!F.text(t.id,120,1)||!F.text(t.title,120,1)||!F.text(t.markdown,20000,1)||!F.version(t.version)||!Array.isArray(t.changeLog)||t.changeLog.length>20)throw Error('invalid');
 if(!optional(t,'description',v=>F.text(v,350))||!optional(t,'archived',v=>typeof v==='boolean')||!optional(t,'priority',v=>v===null||priorities.includes(v))||!optional(t,'icon',v=>v===null||icons.includes(v))||!optional(t,'color',v=>v===null||colors.includes(v))||!optional(t,'createdAt',F.date)||!optional(t,'updatedAt',F.date)||(t.createdAt&&t.updatedAt&&Date.parse(t.updatedAt)<Date.parse(t.createdAt)))throw Error('invalid');
 if(!optional(t,'fieldRules',v=>Fields.rules(v,t.markdown)))throw Error('invalid');
 for(const e of t.changeLog)if(!F.obj(e)||!F.text(e.at,80,1)||!F.text(e.action,80,1)||!optional(e,'by',v=>F.text(v,120))||!optional(e,'reason',v=>F.text(v,200)))throw Error('invalid');
}
module.exports={template};
