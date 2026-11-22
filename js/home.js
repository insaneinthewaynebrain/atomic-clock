// Home: one big button per feature. Each opens full screen on its own, with a back button to here.
import { el } from './ui.js';
import { homeTools } from './tools.js';

const MAIN = [
  { hash: 'clock', icon: '⏱️', title: 'Set Accurate Time', desc: 'Exact time to the millisecond · mark moments' },
  { hash: 'tools/timegrapher', icon: '🎙️', title: 'Timegrapher', desc: 'Listen to the tick' },
  { hash: 'collection', icon: '🗃️', title: 'Watch Box', desc: 'Your collection' },
];

export function renderHome() {
  const grid = document.getElementById('home-grid');
  if (!grid) return;
  const items = [...MAIN, ...homeTools().map((t) => ({ hash: t.id === 'general' ? 'tools/general' : `tools/${t.id}`, icon: t.icon, title: t.title, desc: t.desc }))];
  grid.replaceChildren(...items.map((x, i) => el('a', { class: 'home-btn' + (i < 3 ? ' main' : ''), href: '#' + x.hash },
    el('span', { class: 'home-icon', 'aria-hidden': 'true' }, x.icon),
    el('span', { class: 'home-text' }, el('span', { class: 'home-title' }, x.title), el('span', { class: 'home-desc' }, x.desc)))));
}
