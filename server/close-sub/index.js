'use strict';
// closeSub: HTTP function (Cloud Run functions, 2nd gen) the app calls right after a one-time
// Premium purchase made while a monthly subscription still renews. See play.js for the checks.
//
// Protection: every call must carry a valid Firebase App Check token (only the real app on a real
// phone gets one), and Google must confirm the one-time purchase before anything is changed.
// The function runs as play-billing@<project>.iam.gserviceaccount.com, which Play Console
// allows to "manage orders and subscriptions" for this app only.

const functions = require('@google-cloud/functions-framework');
const admin = require('firebase-admin');
const { GoogleAuth } = require('google-auth-library');
const { closeAfterLifetime } = require('./play');

const PACKAGE = 'com.gunluklezzet.app';
const API = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/' + PACKAGE + '/purchases/';

admin.initializeApp({ projectId: process.env.GCLOUD_PROJECT || process.env.GOOGLE_CLOUD_PROJECT });
const auth = new GoogleAuth({ scopes: ['https://www.googleapis.com/auth/androidpublisher'] });

async function play(path, init) {
  const token = await auth.getAccessToken();
  const res = await fetch(API + path, {
    method: (init && init.method) || 'GET',
    headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
    body: init && init.body ? JSON.stringify(init.body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try {
    json = text ? JSON.parse(text) : {};
  } catch (e) {
    json = null;
  }
  return { status: res.status, json };
}

functions.http('closeSub', async (req, res) => {
  res.set('Cache-Control', 'no-store');
  if (req.method !== 'POST') {
    res.status(405).json({ ok: false, error: 'method' });
    return;
  }
  try {
    await admin.appCheck().verifyToken(String(req.get('X-Firebase-AppCheck') || ''));
  } catch (e) {
    res.status(401).json({ ok: false, error: 'appcheck' });
    return;
  }
  const body = req.body && typeof req.body === 'object' ? req.body : {};
  let out;
  try {
    out = await closeAfterLifetime(play, body.life, body.sub);
  } catch (e) {
    out = { http: 502, body: { ok: false, error: 'play' } };
  }
  // Only the outcome is logged, never a purchase token.
  console.log(JSON.stringify({ closeSub: out.body.ok ? (out.body.already ? 'already' : 'closed') : out.body.error }));
  res.status(out.http).json(out.body);
});
