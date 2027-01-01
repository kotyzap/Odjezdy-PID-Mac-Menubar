// Runs before the page is drawn: light theme and Czech unless the visitor chose otherwise.
const root = document.documentElement;
const saved = k => { try { return localStorage.getItem(k); } catch { return null; } };
const save = (k, v) => { try { localStorage.setItem(k, v); } catch {} };
root.dataset.theme = saved('theme') || 'light';
root.lang = new URLSearchParams(location.search).get('lang') || saved('lang') || 'cs';
