// Tools tab: a grid of tools; each opens in its own panel.
import * as store from './store.js';
import { el, openModal, toast } from './ui.js';
import { rateBetween } from './currency.js';
import { APP_NAME, CHANNEL_NAME, CHANNEL_URL } from './config.js';
import { backupPanel } from './backup.js';

/*
 Each tool: { id, title, icon, desc, panel (element id), show(), hide(), hideable }
 More tools are registered by other modules with registerTool().
*/
const TOOLS = [];
let current = null;      // open tool id, or null for the grid
let tabVisible = false;
let appVersion = '';

export function registerTool(t) {
  const i = TOOLS.findIndex((x) => x.id === t.id);
  if (i >= 0) TOOLS[i] = t; else TOOLS.push(t);
  TOOLS.sort((a, b) => (a.order ?? 50) - (b.order ?? 50));
}

const $ = (id) => document.getElementById(id);

// Tools marked group: 'general' live inside a single "General" tile to keep the main list short.
const GENERAL = { id: 'general', title: 'General', icon: '🗂️', desc: 'Date safety, GMT, insurance, backup, about' };
let group = null;        // 'general' when that sub-list is open

function tile(t, onclick) {
  return el('button', { type: 'button', class: 'tool-tile', onclick },
    el('span', { class: 'tool-icon' }, t.icon),
    el('span', { class: 'tool-text' }, el('span', { class: 'tool-title' }, t.title), el('span', { class: 'tool-desc' }, t.desc)));
}

function renderHome() {
  const home = $('tools-home');
  home.innerHTML = '';
  const hidden = store.get().tools.hidden;
  const grid = el('div', { class: 'tool-grid' });
  if (group === 'general') {
    for (const t of TOOLS) if (t.group === 'general') grid.append(tile(t, () => openTool(t.id)));
    home.append(grid, el('button', { type: 'button', class: 'link-btn center-block', onclick: customise }, 'Show or hide tools'));
    return;
  }
  for (const t of TOOLS) {
    if (t.group) continue;
    if (t.hideable !== false && hidden.includes(t.id)) continue;
    grid.append(tile(t, () => openTool(t.id)));
  }
  grid.append(tile(GENERAL, openGeneral));
  home.append(grid,
    el('button', { type: 'button', class: 'link-btn center-block', onclick: customise }, 'Show or hide tools'));
}

export function openGeneral() {
  closeCurrent();
  group = 'general';
  $('tools-home').hidden = false;
  document.querySelectorAll('.tool-panel').forEach((p) => { p.hidden = true; });
  $('tools-title').textContent = GENERAL.title;
  $('tools-back').hidden = false;
  $('tools-back').textContent = '‹ Home';
  renderHome();
  window.scrollTo(0, 0);
  if (tabVisible) history.replaceState(null, '', '#tools/general');
}

function back() {
  const t = current && TOOLS.find((x) => x.id === current);
  if (t && t.group === 'general') openGeneral();
  else { closeCurrent(); group = null; location.hash = 'home'; }
}

/** Top-level tools for the Home screen (the General tile last). */
export function homeTools() {
  const hidden = store.get().tools.hidden;
  return [...TOOLS.filter((t) => !t.group && !(t.hideable !== false && hidden.includes(t.id))), GENERAL];
}

function customise() {
  const hidden = new Set(store.get().tools.hidden);
  const boxes = TOOLS.filter((t) => t.hideable !== false && !t.group).map((t) => {
    const cb = el('input', { type: 'checkbox', class: 'check', checked: !hidden.has(t.id) });
    cb.dataset.id = t.id;
    return el('label', { class: 'field check-field' }, cb, el('span', {}, `${t.icon} ${t.title}`));
  });
  openModal({
    title: 'Show or hide tools',
    content: [el('p', { class: 'muted small' }, 'Untick the tools you don’t use.'), ...boxes],
    actions: [{ label: 'Cancel' }, {
      label: 'Save', kind: 'primary',
      onClick: () => {
        store.get().tools.hidden = boxes.map((b) => b.querySelector('input')).filter((c) => !c.checked).map((c) => c.dataset.id);
        store.save();
        renderHome();
      },
    }],
  });
}

export function openTool(id) {
  const t = TOOLS.find((x) => x.id === id);
  if (!t) return;
  closeCurrent();
  current = id;
  $('tools-home').hidden = true;
  document.querySelectorAll('.tool-panel').forEach((p) => { p.hidden = p.dataset.tool !== t.panel; });
  $('tools-title').textContent = t.title;
  $('tools-back').hidden = false;
  $('tools-back').textContent = t.group === 'general' ? '‹ General' : '‹ Home';
  window.scrollTo(0, 0);
  if (t.show) t.show();
  if (location.hash !== '#tools/' + id) history.replaceState(null, '', '#tools/' + id);
}

function closeCurrent() {
  if (!current) return;
  const t = TOOLS.find((x) => x.id === current);
  if (t && t.hide) t.hide();
  current = null;
}

export function goHome() {
  closeCurrent();
  group = null;
  $('tools-home').hidden = false;
  document.querySelectorAll('.tool-panel').forEach((p) => { p.hidden = true; });
  $('tools-title').textContent = 'Tools';
  $('tools-back').hidden = true;
  renderHome();
  if (tabVisible) history.replaceState(null, '', '#tools');
}

/* ---------- Built-in panels: Backup & settings, About ---------- */
const MONEY = ['GBP', 'EUR', 'USD', 'CHF', 'JPY', 'AUD', 'CAD', 'NZD', 'SGD', 'HKD', 'SEK', 'NOK', 'DKK', 'AED', 'INR', 'ZAR'];

/** Everything on a watch that is an amount of money, as [object, key]. */
function amounts() {
  const out = [], add = (o, k) => { if (o && o[k] != null && o[k] !== '' && Number.isFinite(Number(o[k]))) out.push([o, k]); };
  for (const w of store.get().watches) {
    for (const k of ['purchasePrice', 'value', 'targetPrice', 'soldPrice']) add(w, k);
    for (const v of w.valueHistory || []) add(v, 'value');
    add(w.sale, 'price'); add(w.insurance, 'valueAmount'); add(w.insurance, 'sumInsured');
  }
  return out;
}

/** Changing currency: convert the amounts, or keep the numbers because they were typed in the new currency anyway. */
async function changeMoney(to, reset) {
  const d = store.get(), from = d.money || 'GBP', list = amounts();
  if (to === from) return;
  const finish = (msg, undo) => { d.money = to; store.save(); store.emit('watches'); reset(); toast(msg, 10000, { label: 'Undo', onClick: () => { undo(); d.money = from; store.save(); store.emit('watches'); reset(); } }); };
  if (!list.length) { finish(`Prices are now in ${to}`, () => {}); return; }
  const rate = await rateBetween(from, to);
  openModal({
    title: `Change ${from} to ${to}?`,
    content: [el('p', {}, rate ? `Convert your watch prices and values at today’s rate (1 ${from} = ${Number(rate.toPrecision(4))} ${to}), or keep the same numbers and only change the currency sign?`
      : `Exchange rates aren’t available right now, so your prices can’t be converted. You can keep the same numbers and only change the currency sign.`),
      rate ? el('p', { class: 'muted small' }, 'Converting uses today’s rate for everything, including what you paid in the past and any sum insured.') : null],
    actions: [{ label: 'Cancel' },
      { label: 'Keep the numbers', onClick: () => finish(`Prices are now in ${to}`, () => {}) },
      ...(rate ? [{ label: 'Convert', kind: 'primary', onClick: () => {
        const before = list.map(([o, k]) => o[k]);
        for (const [o, k] of list) o[k] = Math.round(Number(o[k]) * rate * 100) / 100;
        finish(`Converted to ${to}`, () => list.forEach(([o, k], i) => { o[k] = before[i]; }));
      } }] : [])],
    onClose: reset,
  });
}

function renderSettings() {
  const box = $('tool-settings-body');
  backupPanel(box, appVersion);
  const d = store.get();
  const sel = el('select', { class: 'input', onchange: (e) => changeMoney(e.target.value, () => { sel.value = store.get().money; }) },
    MONEY.map((c) => el('option', { value: c, selected: d.money === c }, c)));
  box.insertBefore(el('div', { class: 'card' },
    el('h2', { class: 'card-title' }, 'Settings'),
    el('label', { class: 'field' }, el('span', {}, 'Currency for watch prices and values'), sel)), box.lastChild);
}

function renderAbout() {
  const box = $('tool-about-body');
  box.innerHTML = '';
  box.append(
    el('div', { class: 'card' },
      el('h2', { class: 'card-title' }, APP_NAME),
      el('p', {}, `${APP_NAME} is a free app for watch collectors: an exact, network-synced clock for setting your watches; an accuracy tracker; your Watch Box (as many watches as you like, each with its own wear history and power reserve), wishlist and sold watches; and handy tools for setting dates, moonphases and GMT hands.`),
      el('p', {}, 'Made with the ', el('a', { href: CHANNEL_URL, target: '_blank', rel: 'noopener', class: 'channel-link' }, `${CHANNEL_NAME} YouTube channel`), ' — come and say hello.')),
    el('div', { class: 'card' },
      el('h2', { class: 'card-title' }, 'Your data stays on your phone'),
      el('p', {}, 'There are no accounts, no adverts and no tracking. Everything you enter — watches, photos, marks and wear history — is stored only on this device. To show the weather or name the town a photo was taken in, the app sends that spot, rounded to about 1 km, to the services listed below; your photos, watches and serial numbers are never sent. Use Backup & settings to keep a copy safe.')),
    el('div', { class: 'card' },
      el('h2', { class: 'card-title' }, 'About timing accuracy'),
      el('p', {}, 'The clock checks the time against an internet time server and shows how accurate the result is (usually within a few hundredths of a second). Accuracy depends on your connection. Watch accuracy figures, standards grades and the timegrapher are a guide for hobby use, not a certified test.')),
    el('div', { class: 'card' },
      el('h2', { class: 'card-title' }, 'Data sources (all free, no keys)'),
      el('ul', { class: 'plain-list small' },
        el('li', {}, 'Time: time.now (backup: timeapi.io)'),
        el('li', {}, 'Weather and place search: Open-Meteo.com — UK Met Office model where available'),
        el('li', {}, 'Your town name: BigDataCloud (backup: OpenStreetMap Nominatim)'),
        el('li', {}, 'Exchange rates: ExchangeRate-API (open.er-api.com)'),
        el('li', {}, 'Wake-up quotes: DummyJSON (dummyjson.com)'),
        el('li', {}, 'Dial reading (Tesseract.js) and for-sale QR codes: run on your phone, downloaded once from jsDelivr'),
        el('li', {}, 'Moon phase and sunrise: calculated on your phone'))),
    el('p', { class: 'muted small center' }, `Version ${appVersion} · Brand names are used for identification only.`));
}

export function initTools(version) {
  appVersion = version;
  $('tools-back').addEventListener('click', back);
  registerTool({ id: 'settings', title: 'Backup & settings', icon: '💾', desc: 'Back up, restore, currency', panel: 'settings', show: renderSettings, hideable: false, group: 'general', order: 90 });
  registerTool({ id: 'about', title: 'About', icon: 'ℹ️', desc: `${APP_NAME} & ${CHANNEL_NAME}`, panel: 'about', show: renderAbout, hideable: false, group: 'general', order: 95 });
}

export function showTools(sub) {
  tabVisible = true;
  if (sub === 'general') openGeneral();
  else if (sub && TOOLS.some((t) => t.id === sub)) openTool(sub);
  else if (current) openTool(current);
  else if (group === 'general') openGeneral();
  else location.replace('#home');
}

export function hideTools() {
  tabVisible = false;
  if (current) { const t = TOOLS.find((x) => x.id === current); if (t && t.hide) t.hide(); }
}
