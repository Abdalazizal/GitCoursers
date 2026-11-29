'use strict';
const {requireInstitutionSession}=require('./academy_institution_live_session.cjs'),{assertTrustedIdentity}=require('./academy_training_assignments_logic.cjs');
async function verifyActor(auth,inst){assertTrustedIdentity(await requireInstitutionSession(auth),auth,inst);}
module.exports={verifyActor};
