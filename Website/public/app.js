const $ = s => document.querySelector(s);

$('#theme').onclick = () => {
  root.dataset.theme = root.dataset.theme === 'dark' ? 'light' : 'dark';
  save('theme', root.dataset.theme);
};
$('#lang').onclick = () => {
  root.lang = root.lang === 'cs' ? 'en' : 'cs';
  save('lang', root.lang);
  labels();
};
function labels() {
  const cs = root.lang === 'cs';
  $('#theme').ariaLabel = cs ? 'Přepnout světlý a tmavý vzhled' : 'Switch light and dark theme';
  $('#lang').ariaLabel = cs ? 'Switch to English' : 'Přepnout do češtiny';
  $('#lang').textContent = cs ? 'EN' : 'CS';
  document.querySelectorAll('.strip button').forEach((b, i) => { b.ariaLabel = `${cs ? 'Krok' : 'Step'} ${i + 1}`; });
  document.title = cs ? 'Odjezdy PID – Mac Menubar' : 'Odjezdy PID – Mac Menubar: Prague departures';
}
labels();

// The menu starts as a demo with made-up departures that count down. Same text format as the app.
const icons = { 0: '🚋', 1: '🚇', 2: '🚆', 4: '⛴️', 7: '🚞', 11: '🚎' };
const sample = [['22', 'Bílá Hora', 5, 0], ['23', 'Královka', 9, 1], ['22', 'Bílá Hora', 14, 0], ['22', 'Vypich', 20, 2], ['23', 'Královka', 24, 0]];
const start = Date.now();
let near = null;   // { node, list } once the visitor asked for their own stop
const time = new Intl.DateTimeFormat('en-GB', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Prague' });
function draw() {
  const now = Date.now(), passed = Math.floor((now - start) / 60000);
  $('#clock').textContent = time.format(now);
  // Each demo departure comes round again after 30 minutes, so the demo never runs out.
  const list = near
    ? near.list.map(d => ({ ...d, icon: icons[d.type] ?? '🚌', min: Math.round((new Date(d.leaves) - now) / 60000) })).filter(d => d.min >= 0)
    : sample.map(([line, to, min, late]) => ({ line, to, late, icon: '🚋', min: (((min - passed) % 30) + 30) % 30 }));
  list.sort((a, b) => a.min - b.min);
  const soon = list.filter(d => d.min >= 3).slice(0, 3);
  $('#title').replaceChildren(...(soon.length ? soon.map(d => `${d.icon} ${d.line} - ${d.min} min`) : ['🚌 –']).map(text => {
    const s = document.createElement('span');
    s.textContent = text;
    return s;
  }));
  $('#rows').replaceChildren(...list.map(d => {
    const li = document.createElement('li');
    const status = d.late === null ? 'timetable' : d.late > 0 ? `+${d.late} min late` : 'on time';
    for (const t of [time.format(now + d.min * 60000), d.line, `${d.min} min`, `${d.to}, ${status}`]) {
      const s = document.createElement('span');
      s.textContent = t;
      li.append(s);
    }
    return li;
  }));
}
draw();
setInterval(draw, 5000);

// Departures near the visitor. The nearest stop is found here in the browser; only its number is sent.
const say = (cs, en) => { $('#note [lang=cs]').textContent = cs; $('#note [lang=en]').textContent = en; };
const metres = (a, b, c, d) => Math.hypot((a - c) * 111320, (b - d) * 111320 * Math.cos(a * Math.PI / 180));
async function load(node) {
  const r = await fetch(`/api/departures?stop=${node}`);
  if (!r.ok) throw new Error(r.status);
  return r.json();
}
// The button appears only when the server has a Golemio key.
fetch('/api/departures').then(r => { $('#near').hidden = !r.ok; }, () => {});
$('#near').onclick = async () => {
  $('#near').disabled = true;
  try {
    say('Hledám nejbližší zastávku…', 'Finding your nearest stop…');
    const { coords } = await new Promise((ok, no) => navigator.geolocation.getCurrentPosition(ok, no, { timeout: 15000, maximumAge: 60000 }));
    const stops = await (await fetch('/stops.json')).json();
    const [far, name, node] = stops.map(([name, lat, lon, node]) => [metres(coords.latitude, coords.longitude, lat, lon), name, node]).sort((a, b) => a[0] - b[0])[0];
    if (far > 5000) return say('Tady PID nejezdí, tak zůstává ukázka s vymyšlenými časy.', 'PID doesn\'t run here, so this stays a demo with made-up times.');
    near = { node, list: await load(node) };
    $('#stop').textContent = name;
    draw();
    show(true);
    const away = far < 1000 ? `${Math.round(far / 10) * 10} m` : `${(far / 1000).toFixed(1)} km`;
    say(`Živé odjezdy. ${name} je od tebe asi ${away.replace('.', ',')}.`, `Live departures. ${name} is about ${away} from you.`);
  } catch (e) {
    if (e.code === 1) say('Bez polohy zůstává ukázka s vymyšlenými časy.', 'Without your location this stays a demo with made-up times.');
    else say('Živé odjezdy se nepodařilo načíst. Tohle je ukázka s vymyšlenými časy.', 'Couldn\'t load live departures. This is a demo with made-up times.');
  } finally {
    $('#near').disabled = false;
  }
};
setInterval(async () => {
  if (near && !document.hidden) try { near.list = await load(near.node); draw(); } catch {}
}, 60000);

const item = $('#item'), menu = $('#menu');
const show = open => { menu.hidden = !open; item.ariaExpanded = open; };
item.onclick = () => show(menu.hidden);
addEventListener('keydown', e => { if (e.key === 'Escape') show(false); });

// Install steps: the text on the right and the pictures on the left point at each other.
const steps = [...document.querySelectorAll('.route li')], thumbs = [...document.querySelectorAll('.strip button')];
function pick(n) {
  steps.forEach((li, i) => li.classList.toggle('on', i === n));
  thumbs.forEach((b, i) => { b.classList.toggle('on', i === n); b.ariaPressed = i === n; });
  const img = steps[n].querySelector('img');
  $('#shot').src = img.src;
  $('#shot').alt = img.alt;
}
for (const list of [steps, thumbs]) list.forEach((el, i) => {
  for (const event of ['pointerenter', 'focusin', 'click']) el.addEventListener(event, () => pick(i));
});
pick(0);
