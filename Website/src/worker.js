import hubs from './hubs.json';

// GET /api/departures?stop=<PID node number>: the next live departures as small JSON, for the page.
// GET /api/departures: the station to start with, { node, name, guess }. Version 1.3 of the app reads node and guess, so keep them.
// GET /api/departures?ids=<PID stop ids of one platform>: the same list, for the app's 5-minute trial before the user has a key.
// Needs the secret GOLEMIO_KEY. Answers are shared for 30 s, because Golemio allows 20 requests per 8 s for each key.
const km = (a, b, c, d) => Math.hypot((a - c) * 111.3, (b - d) * 111.3 * Math.cos(a * Math.PI / 180));

// Cloudflare's rough position of the visitor's network can be kilometres off, so it only picks a bigger station.
// Most Prague networks get a general point in the centre, which says nothing. The position isn't stored or logged.
function start(cf) {
  const lat = parseFloat(cf?.latitude), lon = parseFloat(cf?.longitude);
  if (km(lat, lon, 50.08, 14.43) > 3) {
    const [far, name, node] = hubs.map(([name, a, b, node]) => [km(lat, lon, a, b), name, node]).sort((a, b) => a[0] - b[0])[0];
    if (far < 15) return { node, name, guess: true };
  }
  return { node: 458, name: 'Smíchovské nádraží', guess: false };
}

// A visitor's network gets this many answers a day, so the Worker can't replace a Golemio key for good.
// The count sits in Cloudflare's cache under a scrambled address and is gone within a day.
const daily = { page: 300, trial: 60 };
async function spend(kind, request, env) {
  const ip = request.headers.get('CF-Connecting-IP') ?? '';
  const network = ip.includes(':') ? ip.split(':').slice(0, 4).join(':') : ip;
  const text = [kind, network, new Date().toISOString().slice(0, 10), env.GOLEMIO_KEY].join('|');
  const hash = [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)))].map(b => b.toString(16).padStart(2, '0')).join('');
  const key = `https://odjezdypid.4xs.dev/count/${hash}`;
  const used = Number(await (await caches.default.match(key))?.text() ?? 0);
  if (used >= daily[kind]) return false;
  await caches.default.put(key, new Response(String(used + 1), { headers: { 'Cache-Control': 'public, max-age=86400' } }));
  return true;
}

// Cloudflare tells browsers to keep an answer with a max-age for 4 hours, so they get no-store.
const fresh = list => new Response(list, { headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } });

// Asks Golemio, or repeats its answer from the last 30 s.
async function board(query, env, ctx) {
  const cacheKey = `https://odjezdypid.4xs.dev/board?${query}`;
  const hit = await caches.default.match(cacheKey);
  if (hit) return fresh(await hit.text());
  // Pavel's own app uses the same key, so the Worker takes at most half of its limit.
  const { success } = await env.LIMIT.limit({ key: 'golemio' });
  if (!success) return new Response('Busy', { status: 429 });
  const r = await fetch(`https://api.golemio.cz/v2/pid/departureboards?${query}`, { headers: { 'X-Access-Token': env.GOLEMIO_KEY } });
  if (r.status === 404) return new Response('Unknown stop', { status: 404 });
  if (!r.ok) return new Response('Golemio error', { status: 502 });
  const list = JSON.stringify(small(await r.json()));
  ctx.waitUntil(caches.default.put(cacheKey, new Response(list, { headers: { 'Cache-Control': 'public, max-age=30' } })));
  return fresh(list);
}

const small = ({ departures }) => departures.map(d => ({
  type: d.route.type,
  line: d.route.short_name,
  to: d.trip.headsign,
  leaves: d.departure_timestamp.predicted ?? d.departure_timestamp.scheduled,
  late: d.delay.is_available ? d.delay.minutes ?? 0 : null,
}));

export default {
  async fetch(request, env, ctx) {
    const { pathname, searchParams } = new URL(request.url);
    if (pathname !== '/api/departures' || request.method !== 'GET') return new Response('Not found', { status: 404 });
    if (!env.GOLEMIO_KEY) return new Response('No key', { status: 503 });

    if (searchParams.has('ids')) {
      const ids = [...new Set(searchParams.get('ids').split(','))].sort();
      if (ids.length > 8 || !ids.every(id => /^U\d{1,5}Z\d{1,4}P?(_\d{6})?$/.test(id))) return new Response('Bad ids', { status: 400 });
      if (!await spend('trial', request, env)) return new Response('Trial used up today', { status: 429 });
      return board(`${ids.map(id => `ids[]=${id}`).join('&')}&skip=canceled&minutesAfter=360&limit=60`, env, ctx);
    }

    const stop = searchParams.get('stop');
    if (stop === null) return Response.json(start(request.cf), { headers: { 'Cache-Control': 'no-store' } });
    if (!/^\d{1,5}$/.test(stop)) return new Response('Bad stop', { status: 400 });
    if (!await spend('page', request, env)) return new Response('Too many requests today', { status: 429 });
    return board(`aswIds[]=${stop}&skip=canceled&minutesAfter=120&limit=100`, env, ctx);
  },
};
