import hubs from './hubs.json';

// GET /api/departures?stop=<PID node number>: the next live departures as small JSON.
// Without stop: the station to start with, { node, name, guess }.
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

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const stop = url.searchParams.get('stop');
    if (url.pathname !== '/api/departures' || request.method !== 'GET') return new Response('Not found', { status: 404 });
    if (!env.GOLEMIO_KEY) return new Response('No key', { status: 503 });
    if (stop === null) return Response.json(start(request.cf), { headers: { 'Cache-Control': 'no-store' } });
    if (!/^\d{1,5}$/.test(stop)) return new Response('Bad stop', { status: 400 });

    const cacheKey = `${url.origin}/api/departures?stop=${stop}`;
    const hit = await caches.default.match(cacheKey);
    if (hit) return hit;

    // The menu bar app uses the same key, so the website takes at most half of its limit.
    const { success } = await env.LIMIT.limit({ key: 'golemio' });
    if (!success) return new Response('Busy', { status: 429 });
    const r = await fetch(`https://api.golemio.cz/v2/pid/departureboards?aswIds[]=${stop}&skip=canceled&minutesAfter=120&limit=40`, {
      headers: { 'X-Access-Token': env.GOLEMIO_KEY },
    });
    if (!r.ok) return new Response('Golemio error', { status: 502 });
    const { departures } = await r.json();
    const list = departures.map(d => ({
      type: d.route.type,
      line: d.route.short_name,
      to: d.trip.headsign,
      leaves: d.departure_timestamp.predicted ?? d.departure_timestamp.scheduled,
      late: d.delay.is_available ? d.delay.minutes ?? 0 : null,
    }));
    const answer = Response.json(list, { headers: { 'Cache-Control': 'public, max-age=30' } });
    ctx.waitUntil(caches.default.put(cacheKey, answer.clone()));
    return answer;
  },
};
