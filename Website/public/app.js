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
const ubuntu = () => root.dataset.os === 'ubuntu';
function labels() {
  const cs = root.lang === 'cs';
  $('#theme').ariaLabel = cs ? 'Přepnout světlý a tmavý vzhled' : 'Switch light and dark theme';
  $('#lang').ariaLabel = cs ? 'Switch to English' : 'Přepnout do češtiny';
  $('#lang').textContent = cs ? 'EN' : 'CS';
  document.querySelectorAll('.strip button').forEach((b, i) => { b.ariaLabel = `${cs ? 'Krok' : 'Step'} ${i + 1}`; });
  $('#os').ariaLabel = ubuntu() ? (cs ? 'Ukázat web jako na Macu' : 'Show the page as on a Mac') : cs ? 'Ukázat web jako na Ubuntu' : 'Show the page as on Ubuntu';
  document.title = ubuntu() ? (cs ? 'Odjezdy PID pro Ubuntu' : 'Odjezdy PID for Ubuntu: Prague departures') : cs ? 'Odjezdy PID – Mac Menubar' : 'Odjezdy PID – Mac Menubar: Prague departures';
}
labels();

// The panel starts with a station where metro, trams, buses and trains meet. Until the live data arrives
// it shows made-up departures that count down. Same text format as the app.
const icons = { 0: '🚋', 1: '🚇', 2: '🚆', 4: '⛴️', 7: '🚞', 11: '🚎' };
const station = { name: 'Smíchovské nádraží' };
const sample = [[1, 'B', 'Černý Most', 3, 0], [0, '20', 'Sídliště Modřany', 5, 1], [3, '125', 'Skalka', 8, 0], [2, 'S7', 'Beroun', 14, 2], [0, '12', 'Sídliště Barrandov', 19, 0], [3, '118', 'Sídliště Spořilov', 23, 0]];
const start = Date.now();
let touched = false;   // the visitor changed which lines are shown
let live = null;   // { node, name, list, guess, away }; guess: picked by approximate location, away: the visitor's own stop
const time = new Intl.DateTimeFormat('en-GB', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Prague' });
const day = new Intl.DateTimeFormat('en-US', { month: 'short', day: 'numeric', timeZone: 'Europe/Prague' });

// The same settings as in the app. They change only this demo.
const set = { display: 'minutes', walk: 3, count: 3, hidden: new Set(['12', '118', 'S7']) };
const range = { walk: [0, 30], count: [1, 3] };
const badge = (el, line, type) => { el.textContent = line; el.className = `badge t${type}${type === 1 ? line : ''}`; return el; };
// How many departures fit beside the notch or on a phone.
function fit() {
  const w = $('.screen').clientWidth;
  range.count[1] = w > 1180 ? 3 : w > 350 ? 2 : 1;
  return Math.min(set.count, range.count[1]);
}

// One line of each type to start with: metro, tram and bus where they run, otherwise what the station has.
// The line with the most departures is picked. Small stops with a single type start with all lines.
const order = [1, 0, 3, 11, 2, 4, 7];
function preselect(list) {
  const min = d => (new Date(d.leaves) - Date.now()) / 60000, soon = list.filter(d => min(d) >= set.walk);
  const count = line => soon.filter(d => d.line === line).length;
  const types = order.filter(t => soon.some(d => d.type === t)).slice(0, 3);
  const on = types.length < 2 ? list.map(d => d.line) : types.map(t => soon.filter(d => d.type === t).reduce((a, b) => count(b.line) > count(a.line) ? b : a).line);
  set.hidden = new Set(list.map(d => d.line).filter(l => !on.includes(l)));
}
// The next departure of each type first, so that one busy line doesn't fill the menu bar.
function mixed(list, count) {
  const first = list.filter((d, i) => list.findIndex(e => e.type === d.type) === i);
  return [...first, ...list.filter(d => !first.includes(d))].slice(0, count).sort((a, b) => a.min - b.min);
}
function draw() {
  const now = Date.now(), passed = Math.floor((now - start) / 60000);
  $('#clock').textContent = ubuntu() ? `${day.format(now)}  ${time.format(now)}` : time.format(now);
  // Each made-up departure comes round again after 30 minutes, so the demo never runs out.
  const all = (live
    ? live.list.map(d => ({ ...d, at: new Date(d.leaves), min: Math.floor((new Date(d.leaves) - now) / 60000) }))
    : sample.map(([type, line, to, min, late]) => ({ type, line, to, late, min: (((min - passed) % 30) + 30) % 30 })).map(d => ({ ...d, at: now + d.min * 60000 }))
  ).filter(d => !set.hidden.has(d.line)).sort((a, b) => a.min - b.min);
  const list = all.filter(d => d.min >= 0).slice(0, !$('#settings').hidden || innerHeight < 800 ? 5 : 8);
  const soon = mixed(all.filter(d => d.min >= set.walk), fit());
  $('#stop').textContent = (live ?? station).name;
  // Both texts take up the same place, so nothing moves when they switch every 5 seconds.
  const clock = set.display === 'time' || set.display === 'both' && Math.floor((now - start) / 5000) % 2;
  $('#title').replaceChildren(...(soon.length ? soon : [null]).map(d => {
    const s = document.createElement('span');
    const texts = d ? [`${d.min} min`, time.format(d.at)].map(t => `${icons[d.type] ?? '🚌'} ${d.line} - ${t}`) : ['🚌 –'];
    for (const [i, t] of texts.entries()) {
      if (d && set.display !== 'both' && i !== +clock) continue;
      const b = document.createElement('span');
      b.textContent = t;
      if (d && i !== +clock) b.className = 'off';
      s.append(b);
    }
    return s;
  }));
  $('#rows').replaceChildren(...list.map(d => {
    const li = document.createElement('li');
    const status = d.late === null ? 'timetable' : d.late > 0 ? `+${d.late} min late` : 'on time';
    const to = d.to.replace(/^Praha,/, '').replace(/,(?=\S)/g, ', ');
    for (const t of [icons[d.type] ?? '🚌', d.line, to, status, time.format(d.at), `${d.min} min`]) {
      const s = document.createElement('span');
      s.textContent = t;
      li.append(s);
    }
    badge(li.children[1], d.line, d.type);
    li.children[2].title = to;
    li.children[3].className = d.late === null ? '' : d.late > 0 ? 'late' : 'ok';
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
  const r = await fetch(`/api/departures?stop=${node}`, { cache: 'no-store' });
  if (!r.ok) throw new Error(r.status);
  return r.json();
}

// The settings, which unfold below the departures
function setStation(next) { live = next; touched = false; preselect(next.list); draw(); lines(); describe(); }
function lines() {
  $('#chosen').textContent = `1. ${(live ?? station).name}`;
  $('#choose').hidden = !live;
  const all = new Map([...(live?.list ?? sample.map(([type, line]) => ({ type, line })))].map(d => [d.line, d.type]));
  $('#lines').replaceChildren(...[...all].sort((a, b) => order.indexOf(a[1]) - order.indexOf(b[1]) || a[0].localeCompare(b[0], 'cs', { numeric: true })).map(([line, type]) => {
    const b = badge(document.createElement('button'), line, type);
    b.ariaPressed = !set.hidden.has(line);
    b.onclick = () => {
      touched = true;
      b.ariaPressed = set.hidden.has(line);
      if (!set.hidden.delete(line)) set.hidden.add(line);
      draw();
    };
    return b;
  }));
}
function options() {
  for (const b of document.querySelectorAll('[data-display]')) b.ariaPressed = b.dataset.display === set.display;
  $('#sample').textContent = { minutes: '22 - 8 min', time: '22 - 15:53, delays included', both: 'Switches every 5 seconds' }[set.display];
  $('#walk').textContent = `${set.walk} min`;
  $('#count').textContent = fit();
  for (const b of document.querySelectorAll('[data-set]')) b.disabled = (b.dataset.set === 'count' ? fit() : set.walk) === range[b.dataset.set][b.dataset.by > 0 ? 1 : 0];
  draw();
}
for (const b of document.querySelectorAll('[data-display]')) b.onclick = () => { set.display = b.dataset.display; options(); };
for (const b of document.querySelectorAll('[data-set]')) b.onclick = () => { set[b.dataset.set] = (b.dataset.set === 'count' ? fit() : set.walk) + +b.dataset.by; options(); };
$('#login').onclick = () => { $('#login').ariaChecked = $('#login').ariaChecked !== 'true'; };
addEventListener('resize', options);

let stops;   // every PID stop: [name, lat, lon, node]
const allStops = () => stops ??= fetch('/stops.json').then(r => r.json()).catch(() => { stops = null; return []; });
const plain = t => t.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
$('#search').oninput = async () => {
  const q = plain($('#search').value.trim()), list = q.length < 2 ? [] : await allStops();
  if (q !== plain($('#search').value.trim())) return;   // typed on meanwhile
  menu.classList.toggle('searching', !!q);
  const hits = list.filter(s => plain(s[0]).includes(q)).sort((a, b) => plain(b[0]).startsWith(q) - plain(a[0]).startsWith(q) || a[0].length - b[0].length).slice(0, 5);
  $('#found').replaceChildren(...hits.map(([name, , , node]) => {
    const b = document.createElement('button');
    b.textContent = name;
    b.onclick = async () => {
      try {
        setStation({ node, name, list: await load(node) });
        $('#search').value = '';
        $('#found').replaceChildren();
        menu.classList.remove('searching');
      } catch { b.textContent = `${name}: no live data now`; }
    };
    return b;
  }));
  if (q.length > 1 && !hits.length) $('#found').textContent = 'No stop matches.';
};
options();
lines();
describe();
setInterval(draw, 5000);
async function refresh() {
  if (!live || document.hidden) return;
  const now = live;
  try {
    const list = await load(now.node);
    if (live !== now || !list.length) return;
    live.list = list;
    if (!touched) preselect(list);   // the same lines may not run at night
    draw();
    if ($('#settings').hidden) lines();
  } catch {}
}
setInterval(refresh, 60000);
document.addEventListener('visibilitychange', refresh);

// Live data and the button appear only when the server has a Golemio key. The server picks the station by
// approximate location, so the browser asks about the exact one only after a click on the button.
fetch('/api/departures').then(async r => {
  if (!r.ok) return;
  $('#near').hidden = false;
  const first = await r.json();
  setStation({ ...first, list: await load(first.node) });
}).catch(() => {}).then(() => setTimeout(intro, 700));
setTimeout(intro, 3000);

// Departures near the visitor. The nearest stop is found here in the browser; only its number is sent.
const metres = (a, b, c, d) => Math.hypot((a - c) * 111320, (b - d) * 111320 * Math.cos(a * Math.PI / 180));
$('#near').onclick = async () => {
  $('#near').disabled = true;
  try {
    say('Hledám nejbližší zastávku…', 'Finding your nearest stop…');
    const { coords } = await new Promise((ok, no) => navigator.geolocation.getCurrentPosition(ok, no, { timeout: 15000, maximumAge: 60000 }));
    const [far, name, node] = (await allStops()).map(([name, lat, lon, node]) => [metres(coords.latitude, coords.longitude, lat, lon), name, node]).sort((a, b) => a[0] - b[0])[0];
    if (far > 5000) return describe('U tebe PID nejezdí. ', 'PID doesn\'t run near you. ');
    setStation({ node, name, list: await load(node), away: far < 1000 ? `${Math.round(far / 10) * 10} m` : `${(far / 1000).toFixed(1)} km` });
    show(true);
  } catch (e) {
    if (e.code) describe('Polohu neznám. ', 'Your location isn\'t available. ');
    else describe('Tvoji zastávku se nepodařilo načíst. ', 'Couldn\'t load your stop. ');
  } finally {
    $('#near').disabled = false;
  }
};

const item = $('#item'), menu = $('#drop'), pointer = $('#pointer'), page = $('.page');
const show = (open, settings = false) => {
  menu.classList.remove('waiting');
  pointer.setAttribute('hidden', '');
  menu.hidden = !open;
  item.ariaExpanded = open;
  $('#settings').hidden = !settings;
  $('#note').hidden = settings;
  $('#open').ariaExpanded = settings;
  menu.classList.toggle('settings', settings);
  menu.classList.remove('searching');
  $('#search').value = '';
  $('#found').replaceChildren();
  draw();
  $('.body').scrollTop = settings ? $('#settings').offsetTop - $('.body').offsetTop : 0;   // only moves when the screen is too low for everything
};
$('#open').onclick = () => show(true, $('#settings').hidden);
$('#refresh').onclick = refresh;
$('#quit').onclick = $('#close').onclick = () => { show(false); item.focus({ preventScroll: true }); };
$('#settings').onclick = e => { if (e.target.closest('a')) show(false); };
addEventListener('keydown', e => { if (e.key === 'Escape') show(false); });

// On a big window the page is inside the MacBook and scrolls there, from anywhere on the page. Same size as in style.css.
const framed = matchMedia('(min-width: 1100px) and (min-height: 680px)');
const place = () => framed.matches ? $('.safari').before(menu) : $('.hero').prepend(menu);
framed.onchange = place;
place();
item.onclick = () => {
  const away = !framed.matches && scrollY > 100;
  show(away || ubuntu() && !$('#settings').hidden || menu.hidden || menu.classList.contains('waiting'));
  if (away) scrollTo(0, 0);
};
// The panel starts closed. A big mouse pointer comes to the menu bar and clicks it open, unless the visitor does it first.
let played = false;
async function intro() {
  if (played || !menu.classList.contains('waiting')) return;
  if (document.hidden) return document.addEventListener('visibilitychange', intro, { once: true });
  played = true;
  if (matchMedia('(prefers-reduced-motion: reduce)').matches || !framed.matches && scrollY > 100) return show(true);
  pointer.removeAttribute('hidden');
  const at = (x, y, size = 1) => `translate(${x}px, ${y}px) scale(${size})`, box = item.getBoundingClientRect();
  const x = box.left + box.width / 2, y = box.top + box.height / 2, from = at(innerWidth * .3, innerHeight * .8);
  const move = (frames, duration, easing = 'ease-out') => pointer.animate(frames, { duration, easing, fill: 'forwards' }).finished;
  await move([{ transform: from, opacity: 0 }, { transform: from, opacity: 1, offset: .15 }, { transform: at(x, y), opacity: 1 }], 1900, 'cubic-bezier(.5, 0, .2, 1)');
  await move([{ transform: at(x, y) }, { transform: at(x, y, .7) }], 180);
  if (!menu.classList.contains('waiting')) return;
  show(true);
  pointer.removeAttribute('hidden');
  // The click: two rings spread from the tip while the panel drops out of the menu bar.
  const ring = $('#ring');
  ring.hidden = false;
  ring.style.translate = `${x}px ${y}px`;
  ring.animate([{ scale: .15, opacity: 1 }, { scale: 1, opacity: 0 }], { duration: 750, easing: 'cubic-bezier(.1, .6, .3, 1)' }).finished.then(() => { ring.hidden = true; });
  $('#menu').animate([{ transform: 'scale(.85)', opacity: 0 }, { transform: 'scale(1.02)', opacity: 1, offset: .7 }, { transform: 'none' }], { duration: 320, easing: 'ease-out' });
  await move([{ transform: at(x, y, .7) }, { transform: at(x, y, 1.08), offset: .6 }, { transform: at(x, y) }], 320);
  await new Promise(r => setTimeout(r, 350));
  // Out of the way, so that the departures can be read.
  await move([{ transform: at(x, y), opacity: 1 }, { transform: at(x - 260, y + 200), opacity: 0 }], 900, 'ease-in');
  pointer.setAttribute('hidden', '');
}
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

// On Ubuntu the download is only the first step, so the page goes on to the command.
$('#deb').onclick = () => { setTimeout(() => $('#ubuntu').scrollIntoView(), 300); };
$('#copy').onclick = async () => {
  try { await navigator.clipboard.writeText($('#command').textContent); } catch { return getSelection().selectAllChildren($('#command')); }
  $('#copy').classList.add('done');
  setTimeout(() => $('#copy').classList.remove('done'), 2000);
};

// Ubuntu visitors get their steps first and no Mac pictures (style.css hides them).
function arrange() {
  (ubuntu() ? $('.shots') : $('#questions')).before($('#ubuntu'));
  $('#steps').hash = ubuntu() ? '#ubuntu' : '#install';
  labels();
  draw();
}
$('#os').onclick = () => { root.dataset.os = ubuntu() ? 'mac' : 'ubuntu'; show(true); arrange(); };
arrange();
