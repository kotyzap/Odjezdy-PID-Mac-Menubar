// GET /api/departures?stop=<PID node number>: the next live departures as small JSON. Without stop: 204 when live data is on.
// Needs the secret GOLEMIO_KEY. Answers are shared for 30 s, because Golemio allows 20 requests per 8 s for each key.
export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const stop = url.searchParams.get('stop');
    if (url.pathname !== '/api/departures' || request.method !== 'GET') return new Response('Not found', { status: 404 });
    if (!env.GOLEMIO_KEY) return new Response('No key', { status: 503 });
    if (stop === null) return new Response(null, { status: 204 });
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
