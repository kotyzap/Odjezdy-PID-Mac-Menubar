const $ = s => document.querySelector(s);

$('#theme').onclick = () => {
  root.dataset.theme = root.dataset.theme === 'dark' ? 'light' : 'dark';
  save('theme', root.dataset.theme === system() ? '' : root.dataset.theme);   // back on the system's look: follow it again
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

// The menu starts with a station where metro, trams, buses and trains meet. Until the live data arrives
// it shows made-up departures that count down. Same text format as the app.
const icons = { 0: '🚋', 1: '🚇', 2: '🚆', 4: '⛴️', 7: '🚞', 11: '🚎' };
const station = { name: 'Smíchovské nádraží' };
const sample = [[1, 'B', 'Černý Most', 3, 0], [0, '20', 'Sídliště Modřany', 5, 1], [3, '196', 'Kačerov', 8, 0], [2, 'S7', 'Beroun', 14, 2], [0, '12', 'Sídliště Barrandov', 19, 0], [3, '118', 'Sídliště Spořilov', 23, 0]];
const start = Date.now();
let live = null;   // { node, name, list, guess, away }; guess: picked by approximate location, away: the visitor's own stop
const time = new Intl.DateTimeFormat('en-GB', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Prague' });

// The soonest departure of each type first, so that one busy metro line doesn't fill the whole menu.
function mixed(list) {
  const first = list.filter((d, i) => list.findIndex(e => e.type === d.type) === i);
  return [...first, ...list.filter(d => !first.includes(d))].slice(0, 6).sort((a, b) => a.min - b.min);
}
function draw() {
  const now = Date.now(), passed = Math.floor((now - start) / 60000);
  $('#clock').textContent = time.format(now);
  // Each made-up departure comes round again after 30 minutes, so the demo never runs out.
  const all = (live
    ? live.list.map(d => ({ ...d, min: Math.round((new Date(d.leaves) - now) / 60000) }))
    : sample.map(([type, line, to, min, late]) => ({ type, line, to, late, min: (((min - passed) % 30) + 30) % 30 }))
  ).sort((a, b) => a.min - b.min);
  const list = live?.away ? all.filter(d => d.min >= 0).slice(0, 8) : mixed(all.filter(d => d.min >= 3));
  const soon = list.filter(d => d.min >= 3).slice(0, 3);
  $('#stop').textContent = (live ?? station).name;
  $('#title').replaceChildren(...(soon.length ? soon.map(d => `${icons[d.type] ?? '🚌'} ${d.line} - ${d.min} min`) : ['🚌 –']).map(text => {
    const s = document.createElement('span');
    s.textContent = text;
    return s;
  }));
  $('#rows').replaceChildren(...list.map(d => {
    const li = document.createElement('li');
    const status = d.late === null ? 'timetable' : d.late > 0 ? `+${d.late} min late` : 'on time';
    const to = d.to.replace(/^Praha,/, '').replace(/,(?=\S)/g, ', ');
    for (const t of [time.format(now + d.min * 60000), d.line, `${d.min} min`, `${to}, ${status}`]) {
      const s = document.createElement('span');
      s.textContent = t;
      li.append(s);
    }
    return li;
  }));
}

const say = (cs, en) => { $('#note [lang=cs]').textContent = cs; $('#note [lang=en]').textContent = en; };
function describe(cs = '', en = '') {
  const pick = ['V aplikaci si vybereš svou zastávku a směr.', 'In the app you pick your own stop and direction.'];
  if (live?.away) say(`Živé odjezdy. ${live.name} je od tebe asi ${live.away.replace('.', ',')}. ${pick[0]}`, `Live departures. ${live.name} is about ${live.away} from you. ${pick[1]}`);
  else if (live) say(`${cs}Živé odjezdy, ${live.name}${live.guess ? ', podle přibližné polohy' : ''}. ${pick[0]}`, `${en}Live departures from ${live.name}${live.guess ? ', based on your approximate location' : ''}. ${pick[1]}`);
  else say(`${cs}Ukázka s vymyšlenými časy. ${pick[0]}`, `${en}A demo with made-up times. ${pick[1]}`);
}
async function load(node) {
  const r = await fetch(`/api/departures?stop=${node}`);
  if (!r.ok) throw new Error(r.status);
  return r.json();
}
draw();
describe();
setInterval(draw, 5000);
setInterval(async () => {
  if (live && !document.hidden) try { live.list = await load(live.node); draw(); } catch {}
}, 60000);

// Live data and the button appear only when the server has a Golemio key. The server picks the station by
// approximate location, so the browser asks about the exact one only after a click on the button.
fetch('/api/departures').then(async r => {
  if (!r.ok) return;
  $('#near').hidden = false;
  const first = await r.json();
  live = { ...first, list: await load(first.node) };
  draw();
  describe();
}).catch(() => {});

// Departures near the visitor. The nearest stop is found here in the browser; only its number is sent.
const metres = (a, b, c, d) => Math.hypot((a - c) * 111320, (b - d) * 111320 * Math.cos(a * Math.PI / 180));
$('#near').onclick = async () => {
  $('#near').disabled = true;
  try {
    say('Hledám nejbližší zastávku…', 'Finding your nearest stop…');
    const { coords } = await new Promise((ok, no) => navigator.geolocation.getCurrentPosition(ok, no, { timeout: 15000, maximumAge: 60000 }));
    const stops = await (await fetch('/stops.json')).json();
    const [far, name, node] = stops.map(([name, lat, lon, node]) => [metres(coords.latitude, coords.longitude, lat, lon), name, node]).sort((a, b) => a[0] - b[0])[0];
    if (far > 5000) return describe('U tebe PID nejezdí. ', 'PID doesn\'t run near you. ');
    live = { node, name, list: await load(node), away: far < 1000 ? `${Math.round(far / 10) * 10} m` : `${(far / 1000).toFixed(1)} km` };
    draw();
    show(true);
    describe();
  } catch (e) {
    if (e.code) describe('Polohu neznám. ', 'Your location isn\'t available. ');
    else describe('Tvoji zastávku se nepodařilo načíst. ', 'Couldn\'t load your stop. ');
  } finally {
    $('#near').disabled = false;
  }
};

const item = $('#item'), menu = $('#drop'), page = $('.page');
const show = open => { menu.hidden = !open; item.ariaExpanded = open; };
addEventListener('keydown', e => { if (e.key === 'Escape') show(false); });

// On a big window the page is inside the MacBook and scrolls there, from anywhere on the page. Same size as in style.css.
const framed = matchMedia('(min-width: 1100px) and (min-height: 680px)');
const place = () => framed.matches ? $('.safari').before(menu) : $('.hero').prepend(menu);
framed.onchange = place;
place();
item.onclick = () => {
  const away = !framed.matches && scrollY > 100;
  show(away || menu.hidden);
  if (away) scrollTo(0, 0);
};
let aside = false;   // closed by scrolling, so it comes back at the top
page.onscroll = () => {
  if (page.scrollTop > 40 && !menu.hidden) { show(false); aside = true; }
  else if (page.scrollTop < 5 && aside) { show(true); aside = false; }
};
addEventListener('wheel', e => {
  if (framed.matches && !page.contains(e.target)) page.scrollBy({ top: e.deltaY * (e.deltaMode ? 16 : 1), behavior: 'instant' });
}, { passive: true });
const focus = () => { if (document.activeElement === document.body) page.focus({ preventScroll: true }); };
addEventListener('click', focus);
focus();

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
