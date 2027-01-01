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
  document.title = cs ? 'Odjezdy PID – Mac Menubar' : 'Odjezdy PID – Mac Menubar: Prague departures';
}
labels();

// The demo: made-up departures that count down like the app. Same text format as the app.
const sample = [['22', 'Bílá Hora', 5, 0], ['23', 'Královka', 9, 1], ['22', 'Bílá Hora', 14, 0], ['22', 'Vypich', 20, 2], ['23', 'Královka', 24, 0]];
const start = Date.now();
const time = new Intl.DateTimeFormat('en-GB', { hour: '2-digit', minute: '2-digit', timeZone: 'Europe/Prague' });
function draw() {
  const now = Date.now(), passed = Math.floor((now - start) / 60000);
  $('#clock').textContent = time.format(now);
  // Each departure comes round again after 30 minutes, so the demo never runs out.
  const list = sample.map(([line, to, min, late]) => ({ line, to, late, min: (((min - passed) % 30) + 30) % 30 })).sort((a, b) => a.min - b.min);
  $('#title').replaceChildren(...list.filter(d => d.min >= 3).slice(0, 3).map(d => {
    const s = document.createElement('span');
    s.textContent = `🚋 ${d.line} - ${d.min} min`;
    return s;
  }));
  $('#rows').replaceChildren(...list.map(d => {
    const li = document.createElement('li');
    for (const t of [time.format(now + d.min * 60000), d.line, `${d.min} min`, `${d.to}, ${d.late ? `+${d.late} min late` : 'on time'}`]) {
      const s = document.createElement('span');
      s.textContent = t;
      li.append(s);
    }
    return li;
  }));
}
draw();
setInterval(draw, 5000);

const item = $('#item'), menu = $('#menu');
const show = open => { menu.hidden = !open; item.ariaExpanded = open; };
item.onclick = () => show(menu.hidden);
addEventListener('keydown', e => { if (e.key === 'Escape') show(false); });
