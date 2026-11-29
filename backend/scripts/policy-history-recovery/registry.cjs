'use strict';
// Explicit, reviewed scope. No Auth, signing keys, access grants, consent,
// emergency state, student data, jobs, or token stores are included.
const entries={
 catalog:['academy_recognition_config','catalog'],
 share:['academy_certificate_share_policies','current'],
 participation:['academy_participation_policies','current'],
 assistant:['academy_assistant_config','current'],
 calendarPush:['academy_calendar_push_policy','current'],
 recommendations:['academy_recommendation_policy','current'],
 catalogHistory:['academy_recognition_config','catalog','history'],
 shareHistory:['academy_certificate_share_policies','current','history'],
 participationHistory:['academy_participation_policies','current','history'],
 assistantHistory:['academy_assistant_config','current','history'],
 recommendationHistory:['academy_recommendation_policy_history'],
 policyBackups:['academy_institution_policy_bundles'],
 recognitionBackups:['academy_recognition_backups'],
};
const sections=Object.freeze(Object.fromEntries(Object.entries(entries).map(([key,segments])=>[key,Object.freeze(segments)])));
function location(root,section){const segments=sections[section];if(!segments||!Object.hasOwn(sections,section))throw Error('policy_archive_unknown_section');let ref=root;for(let i=0;i<segments.length;i++)ref=i%2===0?ref.collection(segments[i]):ref.doc(segments[i]);return {ref,single:segments.length%2===0};}
function document(root,section,id){const {ref,single}=location(root,section);if(single){if(id!==sections[section].at(-1))throw Error('policy_archive_document_scope');return ref;}return ref.doc(id);}
module.exports={sections,location,document};
