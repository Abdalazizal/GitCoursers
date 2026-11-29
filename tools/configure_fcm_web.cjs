'use strict';
/** Generates only public Firebase web identifiers. No private key or OAuth secret. */
const fs=require('node:fs');const path=require('node:path');
const keys={apiKey:'FIREBASE_API_KEY',authDomain:'FIREBASE_AUTH_DOMAIN',
  projectId:'FIREBASE_PROJECT_ID',storageBucket:'FIREBASE_STORAGE_BUCKET',
  messagingSenderId:'FIREBASE_MESSAGING_SENDER_ID',appId:'FIREBASE_APP_ID'};
const config=Object.fromEntries(Object.entries(keys).map(([name,env])=>[name,process.env[env]||'']));
for(const required of ['apiKey','authDomain','projectId','messagingSenderId','appId']){
  if(!config[required])throw Error(`missing_public_firebase_config_${required}`);
}
const content=`/* Public Firebase identifiers only. Generated; do not paste private OAuth keys here. */\n`+
  `importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');\n`+
  `importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');\n`+
  `firebase.initializeApp(${JSON.stringify(config)});\n`+
  `const messaging = firebase.messaging();\n`+
  `// FCM displays messages containing notification payloads while app is in background.\n`;
const output=path.resolve(__dirname,'../web/firebase-messaging-sw.js');
fs.writeFileSync(output,content,{mode:0o644});
process.stdout.write('Configured public Firebase Messaging service worker.\n');
