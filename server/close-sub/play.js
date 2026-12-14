'use strict';
// Core of closeSub, kept free of dependencies so it can be tested with a fake Play API (test.js).
//
// A user who already pays monthly (Premium or Plus) and then buys the one-time "premium_lifetime"
// product must not pay twice. Google Play has no on-device API to stop a subscription; only the
// developer's server may, through the Google Play Developer API. This checks both purchases with
// Google and then stops the renewal "as if the user had cancelled in the Play Store": no refund,
// the paid month runs out, nothing more is charged, and the user could still restore it in Play.

const LIFETIME = 'premium_lifetime';
const SUBS = ['premium', 'plus'];
// Play purchase tokens are long opaque strings of letters, digits, dots, dashes and underscores.
const TOKEN_RE = /^[A-Za-z0-9._-]{20,512}$/;

/**
 * play(path, init) calls https://androidpublisher.googleapis.com/androidpublisher/v3/applications/
 * <package>/purchases/<path> and resolves to {status, json}.
 * Resolves to {http, body} for the HTTP reply; tokens are never logged or stored.
 */
async function closeAfterLifetime(play, life, sub) {
  if (!TOKEN_RE.test(String(life || '')) || !TOKEN_RE.test(String(sub || ''))) return fail(400, 'input');

  // 1. The one-time purchase must exist, be ours and be paid.
  const p = await play('productsv2/tokens/' + life);
  if (p.status !== 200 || !p.json) return fail(p.status === 404 ? 404 : 502, 'life_lookup');
  const items = Array.isArray(p.json.productLineItem) ? p.json.productLineItem : [];
  const state = p.json.purchaseStateContext && p.json.purchaseStateContext.purchaseState;
  if (state !== 'PURCHASED' || !items.some((i) => i && i.productId === LIFETIME)) return fail(409, 'life_not_purchased');

  // 2. The subscription must be one of ours.
  const s = await play('subscriptionsv2/tokens/' + sub);
  if (s.status !== 200 || !s.json) return fail(s.status === 404 ? 404 : 502, 'sub_lookup');
  const lines = Array.isArray(s.json.lineItems) ? s.json.lineItems : [];
  if (!lines.some((l) => l && SUBS.includes(l.productId))) return fail(409, 'sub_not_ours');
  const st = s.json.subscriptionState;
  const renewing = lines.some((l) => l && l.autoRenewingPlan && l.autoRenewingPlan.autoRenewEnabled === true);
  if (!renewing || st === 'SUBSCRIPTION_STATE_CANCELED' || st === 'SUBSCRIPTION_STATE_EXPIRED') return done(true);

  // 3. Stop the renewal.
  const c = await play('subscriptionsv2/tokens/' + sub + ':cancel', {
    method: 'POST',
    body: { cancellationContext: { cancellationType: 'USER_REQUESTED_STOP_RENEWALS' } },
  });
  if (c.status !== 200) return fail(502, 'cancel');
  return done(false);
}

function fail(http, error) {
  return { http, body: { ok: false, error } };
}

function done(already) {
  return { http: 200, body: { ok: true, already } };
}

module.exports = { closeAfterLifetime, TOKEN_RE, LIFETIME, SUBS };
