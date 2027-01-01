// Runs before the page is drawn: the system's light or dark look and Czech unless the visitor chose otherwise.
const root = document.documentElement;
const saved = k => { try { return localStorage.getItem(k); } catch { return null; } };
const save = (k, v) => { try { localStorage.setItem(k, v); } catch {} };
const dark = matchMedia('(prefers-color-scheme: dark)');
const system = () => dark.matches ? 'dark' : 'light';
root.dataset.theme = saved('theme') || system();
dark.onchange = () => { if (!saved('theme')) root.dataset.theme = system(); };
root.lang = new URLSearchParams(location.search).get('lang') || saved('lang') || 'cs';
