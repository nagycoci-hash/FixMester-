'use strict';

// FixMester - szerveroldali értesítő.
//  - Minden új szakember-regisztrációról Telegram-üzenet megy az adminnak,
//    az AI (Google Gemini) rövid véleményével.
//  - Új értékelésnél csak akkor megy üzenet, ha az AI szerint gyanús
//    (trágár, sértő, fenyegető stb.); ilyenkor az értékelés "flagged" jelölést kap.
//  - Ha egy szakember megváltoztatja a nevét, szakmáját vagy bemutatkozását,
//    és az gyanús, szintén üzenet megy.
// Az AI csak jelez, semmit nem töröl.

const {onDocumentCreated, onDocumentUpdated} = require('firebase-functions/v2/firestore');
const {setGlobalOptions} = require('firebase-functions/v2');
const {defineSecret} = require('firebase-functions/params');
const logger = require('firebase-functions/logger');
const {initializeApp, getApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {GoogleGenAI} = require('@google/genai');
const L = require('./logic');

// A függvények helye. Legyen azonos a Firestore adatbázis helyével:
//  - Firestore: nam5 (United States)  ->  'us-central1'
//  - Firestore: eur3 (Europe)         ->  'europe-west1'
//  - Firestore: europe-west3 (Frankfurt) -> 'europe-west3'
const REGION = 'us-central1';

// Az AI-modell. Ha a Google kivezeti, csak ezt az egy sort kell cserélni.
const MODEL = 'gemini-3.5-flash-lite';

setGlobalOptions({region: REGION, maxInstances: 3});

// Titkok: a Secret Managerben vannak, nem a kódban.
const TG_TOKEN = defineSecret('TELEGRAM_BOT_TOKEN');
const TG_CHAT = defineSecret('TELEGRAM_CHAT_ID');

initializeApp();
const db = getFirestore();

function projectId() {
  try {
    if (getApp().options.projectId) return getApp().options.projectId;
  } catch (e) {
    // tovább
  }
  if (process.env.GCLOUD_PROJECT) return process.env.GCLOUD_PROJECT;
  try {
    return JSON.parse(process.env.FIREBASE_CONFIG || '{}').projectId || 'fixmester-d5007';
  } catch (e) {
    return 'fixmester-d5007';
  }
}

let ai;
function getAi() {
  if (!ai) ai = new GoogleGenAI({vertexai: true, project: projectId(), location: 'global'});
  return ai;
}

async function check(kind, fields) {
  const res = await getAi().models.generateContent({
    model: MODEL,
    contents: L.buildCheckInput(kind, fields),
    config: {
      systemInstruction: L.SYSTEM_PROMPT,
      responseMimeType: 'application/json',
      responseSchema: L.RESPONSE_SCHEMA,
      maxOutputTokens: 2048,
    },
  });
  return L.parseVerdict(res.text);
}

async function send(text) {
  const res = await fetch('https://api.telegram.org/bot' + TG_TOKEN.value().trim() + '/sendMessage', {
    method: 'POST',
    headers: {'Content-Type': 'application/json'},
    body: JSON.stringify({
      chat_id: TG_CHAT.value().trim(),
      text,
      disable_web_page_preview: true,
    }),
  });
  if (!res.ok) {
    const body = await res.text();
    throw new Error('Telegram hiba ' + res.status + ': ' + body.slice(0, 200));
  }
}

function handlers() {
  return L.makeHandlers({check, send, db, projectId: projectId(), log: logger});
}

const runOpts = {secrets: [TG_TOKEN, TG_CHAT], timeoutSeconds: 120, memory: '256MiB'};

exports.onNewExpert = onDocumentCreated(
  Object.assign({document: 'experts/{expertId}'}, runOpts),
  async (event) => {
    if (!event.data) return;
    await handlers().newExpert(event.params.expertId, event.data.data());
  },
);

exports.onNewReview = onDocumentCreated(
  Object.assign({document: 'experts/{expertId}/reviews/{reviewId}'}, runOpts),
  async (event) => {
    if (!event.data) return;
    await handlers().newReview(
      event.params.expertId,
      event.params.reviewId,
      event.data.data(),
      event.data.ref,
    );
  },
);

exports.onExpertEdited = onDocumentUpdated(
  Object.assign({document: 'experts/{expertId}'}, runOpts),
  async (event) => {
    if (!event.data) return;
    await handlers().editedExpert(
      event.params.expertId,
      event.data.before.data(),
      event.data.after.data(),
    );
  },
);
