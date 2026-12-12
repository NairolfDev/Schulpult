// Proxy for the Schulpult web app. WebUntis sends no CORS headers and
// browsers hide cookies, so the app calls /untis/<host>/<path> on its own
// origin (Firebase Hosting rewrite) and passes the session cookie in
// X-Untis-Cookie; Set-Cookie comes back as X-Untis-Set-Cookie.
// Passwords pass through here: nothing is logged or stored.
const { onRequest } = require('firebase-functions/v2/https');

const HOST = /^[a-z0-9-]+\.webuntis\.com$/;
const PATH = /^\/(WebUntis\/|ms\/schoolquery2$)/;
const ORIGINS = /^(https:\/\/schulpult\.(web\.app|firebaseapp\.com)|http:\/\/(localhost|127\.0\.0\.1)(:\d+)?)$/;
const FORWARD = ['content-type', 'accept', 'authorization'];

/** `/untis/<host>/<path>?q` (or without the prefix) -> upstream URL, or null. */
function target(url) {
  const m = /^(?:\/untis)?\/([^/]+)(\/[^?]*)(\?.*)?$/.exec(url);
  if (!m || !HOST.test(m[1]) || !PATH.test(m[2])) return null;
  return `https://${m[1]}${m[2]}${m[3] || ''}`;
}

async function handle(req, res) {
  const origin = req.get('origin');
  if (origin && ORIGINS.test(origin)) {
    res.set('Access-Control-Allow-Origin', origin);
    res.set('Vary', 'Origin');
    res.set('Access-Control-Allow-Headers', 'Content-Type, Accept, Authorization, X-Untis-Cookie');
    res.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.set('Access-Control-Expose-Headers', 'X-Untis-Set-Cookie');
  }
  res.set('Cache-Control', 'private, no-store');
  if (req.method === 'OPTIONS') return res.status(204).end();
  if (req.method !== 'GET' && req.method !== 'POST') return res.status(405).end();
  const url = target(req.originalUrl || req.url);
  if (!url) return res.status(404).end();

  const headers = {};
  for (const name of FORWARD) {
    const value = req.get(name);
    if (value) headers[name] = value;
  }
  const cookie = req.get('x-untis-cookie');
  if (cookie) headers.cookie = cookie;

  let upstream;
  try {
    upstream = await fetch(url, {
      method: req.method,
      headers,
      body: req.method === 'POST' ? req.rawBody : undefined,
      redirect: 'manual',
      signal: AbortSignal.timeout(25000),
    });
  } catch (e) {
    return res.status(502).end();
  }
  const setCookie = upstream.headers.getSetCookie();
  if (setCookie.length) res.set('X-Untis-Set-Cookie', setCookie.join(', '));
  const type = upstream.headers.get('content-type');
  if (type) res.set('Content-Type', type);
  res.status(upstream.status).send(Buffer.from(await upstream.arrayBuffer()));
}

exports.untisProxy = onRequest(
  { region: 'europe-west3', memory: '256MiB', maxInstances: 5, concurrency: 40, invoker: 'public' },
  handle,
);
exports._test = { target, ORIGINS };
