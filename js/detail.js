// Each watch's page: one scannable screen, top to bottom —
// hero · newest photos · accuracy · time worn · map · service · value · galleries · details · sentimental ·
// insurance · the two PDF buttons. One scrolling column on every screen.
import * as store from './store.js';
import { el, openModal, confirmModal, toast } from './ui.js';
import { toDate, isoDay } from './dates.js';
import { fillImg, addFile, deletePhoto, photoUrl } from './photos.js';
import { getWatch, faceEl, money, movementLabel, openWatchEditor, removeWatch, openPhotoViewer, cardLines, openSaleQr, SELLER_TYPES } from './collection.js';
import { accuracyCard } from './accuracyui.js';
import { featuresOf, featureLabel, categoryLabel, valueInfo, recordValues, serviceInfo, HOW_ACQUIRED, WHY_BOUGHT } from './model.js';
import { galleryGrid } from './galleries.js';
import { miniMap } from './mapview.js';
import { wristPanel } from './wrist.js';
import { insSection } from './watchdocs.js';
import { isLocked, padlockTapped } from './lock.js';

const DAY = 86400000, HOUR = 3600000;
const d = () => store.get();
const $ = (id) => document.getElementById(id);
const fmtD = (s) => (s ? toDate(s).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
const MONTHS = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
let currentId = null;
let wornYear = new Date().getFullYear();

export const pageOpenId = () => currentId;

/* ---------- Open / close ---------- */
export function openPage(w) {
  if (!w) return;
  if (currentId !== w.id) wornYear = new Date().getFullYear();
  currentId = w.id;
  document.body.classList.add('page-open');
  $('watch-page').hidden = false;
  render();
  const target = '#collection/' + w.id;
  if (location.hash !== target) history.replaceState(null, '', target);
  $('watch-page').scrollTop = 0;
  window.scrollTo(0, 0);
  document.querySelectorAll('.slot.selected, .watch-card.selected').forEach((n) => n.classList.remove('selected'));
  document.querySelector(`[data-wid="${w.id}"]`)?.classList.add('selected');
}

export function closePage() {
  currentId = null;
  clearInterval(slideTimer);
  document.body.classList.remove('page-open');
  const p = $('watch-page'); if (p) { p.hidden = true; p.innerHTML = ''; }
  if (location.hash.startsWith('#collection/')) history.replaceState(null, '', '#collection');
  document.querySelectorAll('.slot.selected, .watch-card.selected').forEach((n) => n.classList.remove('selected'));
}

const card = (title, ...kids) => el('section', { class: 'pg-card' }, title ? el('h2', { class: 'pg-h' }, title) : null, ...kids);

/* ---------- 1. Slideshow + name ---------- */
// One photo at a time, fading to the next every few seconds: the face picture, its own photos, then gallery photos.
let slideTimer = null;
function slideIds(w) {
  const meta = w.photoMeta || {};
  const gal = (w.galleryList || []).filter((g) => g.id !== 'insurance').flatMap((g) => g.photoIds)
    .sort((a, b) => (meta[b]?.taken || 0) - (meta[a]?.taken || 0));
  return [...new Set([w.face, ...(w.photos || []), ...gal].filter(Boolean))].slice(0, 30);
}
function slideshow(w) {
  clearInterval(slideTimer);
  const ids = slideIds(w);
  const box = el('div', { class: 'slides' + (ids.length ? '' : ' empty') });
  if (!ids.length) { box.append(faceEl(w, 'full', 'face-slide')); return box; }
  let i = 0;
  const imgs = ids.map((id, k) => { const im = el('img', { class: 'slide' + (k === 0 ? ' on' : ''), alt: '', decoding: 'async' }); if (k < 2) fillImg(im, id, 'full'); return im; });
  box.append(...imgs);
  box.addEventListener('click', () => openPhotoViewer(ids, i));
  if (ids.length > 1) {
    const dots = el('div', { class: 'slide-dots' }, ids.map((_, k) => el('i', { class: k === 0 ? 'on' : '' })));
    box.append(dots);
    slideTimer = setInterval(() => {
      if (!box.isConnected) { clearInterval(slideTimer); return; }
      if (document.hidden) return;
      imgs[i].classList.remove('on'); dots.children[i].classList.remove('on');
      i = (i + 1) % ids.length;
      imgs[i].classList.add('on'); dots.children[i].classList.add('on');
      const nxt = imgs[(i + 1) % ids.length];
      if (!nxt.src) fillImg(nxt, ids[(i + 1) % ids.length], 'full');   // load one ahead
    }, 4500);
  }
  return box;
}
function hero(w) {
  const status = cardLines.map((f) => f(w)).find(Boolean);
  return el('div', { class: 'pg-hero' },
    slideshow(w),
    el('div', { class: 'pg-hero-text' },
      w.brand ? el('div', { class: 'pg-brand' }, w.brand) : null,
      el('h1', { class: 'pg-model' }, w.model || w.name),
      w.reference ? el('div', { class: 'pg-ref' }, 'Ref. ', el('b', {}, w.reference)) : null,
      w.nickname ? el('div', { class: 'pg-nick' }, `“${w.nickname}”`) : null,
      status ? el('div', { class: 'pg-status ' + (status.cls || '') }, status.text) : null));
}

/* ---------- 4. Time worn ---------- */
function wearIn(id, from, to) {
  const days = new Set(); let ms = 0; const sessions = [];
  for (const e of d().wear || []) {
    if (e.watchId !== id) continue;
    const a = Math.max(e.on, from), b = Math.min(e.off || Date.now(), to);
    if (b <= a) continue;
    ms += b - a; sessions.push([a, b]);
    const c = new Date(a); c.setHours(0, 0, 0, 0);
    for (let i = 0; c.getTime() < b && i < 400; i++) { days.add(c.toDateString()); c.setDate(c.getDate() + 1); }
  }
  return { days, ms, sessions };
}

function timeWorn(w) {
  const all = (d().wear || []).filter((e) => e.watchId === w.id);
  const firstYear = all.length ? new Date(Math.min(...all.map((e) => e.on))).getFullYear() : new Date().getFullYear();
  const thisYear = new Date().getFullYear();
  const y0 = new Date(wornYear, 0, 1).getTime(), y1 = new Date(wornYear + 1, 0, 1).getTime();
  const year = wearIn(w.id, y0, y1);
  const months = Array.from({ length: 12 }, (_, m) => wearIn(w.id, new Date(wornYear, m, 1).getTime(), new Date(wornYear, m + 1, 1).getTime()));
  const max = Math.max(1, ...months.map((m) => m.days.size));
  const box = card('Time worn');
  box.append(
    el('div', { class: 'year-sw' },
      el('button', { type: 'button', class: 'icon-btn sm', 'aria-label': 'Previous year', disabled: wornYear <= firstYear, onclick: () => { wornYear--; render(); } }, '‹'),
      el('b', {}, String(wornYear)),
      el('button', { type: 'button', class: 'icon-btn sm', 'aria-label': 'Next year', disabled: wornYear >= thisYear, onclick: () => { wornYear++; render(); } }, '›')),
    el('div', { class: 'pg-stats' },
      el('div', {}, el('div', { class: 'pg-big' }, String(year.days.size)), el('div', { class: 'eyebrow' }, year.days.size === 1 ? 'Day worn' : 'Days worn')),
      el('div', {}, el('div', { class: 'pg-big' }, `≈ ${Math.round(year.ms / HOUR).toLocaleString('en-GB')} h`), el('div', { class: 'eyebrow' }, 'Estimated hours'))),
    el('div', { class: 'month-bars', role: 'img', 'aria-label': `Days worn each month in ${wornYear}` }, months.map((m, i) => el('div', { class: 'mb', title: `${new Date(wornYear, i, 1).toLocaleDateString('en-GB', { month: 'long' })}: ${m.days.size} day${m.days.size === 1 ? '' : 's'}` },
      el('span', { class: 'mb-v' }, m.days.size ? String(m.days.size) : ''),
      el('span', { class: 'mb-track' }, el('i', { style: `height:${(m.days.size / max) * 100}%` })),
      el('span', { class: 'mb-l' }, MONTHS[i])))));
  // Habits, including the weekend-watch insight.
  if (year.sessions.length) {
    const dow = new Array(7).fill(0);
    for (const [a, b] of year.sessions) dow[new Date(a).getDay()] += b - a;
    const weekend = dow[0] + dow[6], weekday = year.ms - weekend;
    const names = ['Sundays', 'Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays'];
    const keys = [...year.days].map((k) => new Date(k).getTime()).sort((a, b) => a - b);
    let run = 1, best = 1;
    for (let i = 1; i < keys.length; i++) { run = Math.round((keys[i] - keys[i - 1]) / DAY) === 1 ? run + 1 : 1; best = Math.max(best, run); }
    box.append(el('div', { class: 'insights' },
      el('span', { class: 'insight' }, weekend > weekday * 0.4 ? '🏖️ More of a weekend watch' : '💼 Mostly a weekday watch'),
      el('span', { class: 'insight' }, `❤️ Favourite day: ${names[dow.indexOf(Math.max(...dow))]}`),
      el('span', { class: 'insight' }, `🔥 Longest run: ${best} day${best === 1 ? '' : 's'}`)));
  } else box.append(el('p', { class: 'muted small' }, `Not worn in ${wornYear}.`));
  const wp = wristPanel(w);
  if (wp) box.append(wp);
  return box;
}

/* ---------- 6. Service ---------- */
function service(w) {
  const s = serviceInfo(w);
  const box = card('Service');
  box.append(el('div', { class: 'pg-stats' },
    el('div', {}, el('div', { class: 'pg-mid' }, fmtD(w.lastService)), el('div', { class: 'eyebrow' }, 'Last serviced')),
    el('div', {}, el('div', { class: 'pg-mid' }, s.next ? fmtD(s.next) : '—'), el('div', { class: 'eyebrow' }, 'Next due'))));
  if (s.overdue) box.append(el('div', { class: 'svc-hint warn' }, `⚠️ Service overdue by ${Math.abs(s.daysLeft)} days.`));
  else if (s.soon) box.append(el('div', { class: 'svc-hint warn' }, `Due soon — in ${s.daysLeft} days.`));
  else if (!w.lastService) box.append(el('p', { class: 'muted small' }, 'Add when it was last serviced and how often, and the next date is worked out for you.'));
  if (w.warrantyUntil || (w.movement === 'quartz' && w.batteryChanged)) {
    box.append(el('div', { class: 'facts' },
      kv(toDate(w.warrantyUntil).getTime() + DAY < Date.now() ? 'Warranty ended' : 'Under warranty until', w.warrantyUntil ? fmtD(w.warrantyUntil) : null),
      kv('Battery changed', w.movement === 'quartz' && w.batteryChanged ? fmtD(w.batteryChanged) : null)));
  }
  box.append(el('button', { type: 'button', class: 'btn sm', onclick: () => editService(w) }, w.lastService ? 'Update service' : '＋ Add service details'));
  return box;
}

function editService(w) {
  const date = el('input', { type: 'date', class: 'input', value: w.lastService || '' });
  const every = el('input', { type: 'text', inputmode: 'decimal', class: 'input', value: w.serviceInterval ?? '', placeholder: 'e.g. 5' });
  openModal({ title: 'Service', content: [el('label', { class: 'field' }, el('span', {}, 'Last serviced'), date), el('label', { class: 'field' }, el('span', {}, 'Service every (years)'), every)],
    actions: [{ label: 'Cancel' }, { label: 'Save', kind: 'primary', onClick: () => {
      w.lastService = date.value || null; w.serviceInterval = every.value ? Number(every.value) : null; store.save(); store.emit('watches');
    } }] });
}

/* ---------- 7. Value ---------- */
function valueChart(info) {
  const pts = info.entries;
  const NS = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(NS, 'svg');
  svg.setAttribute('viewBox', '0 0 320 110'); svg.setAttribute('class', 'value-chart ' + info.trend);
  if (pts.length < 2) return svg;
  const all = [...pts.map((p) => ({ t: Date.parse(p.date), v: p.value })), ...(info.projection ? [{ t: Date.parse(info.projection.date), v: info.projection.value, proj: true }] : [])];
  const t0 = all[0].t, t1 = all[all.length - 1].t;
  const v0 = Math.min(...all.map((p) => p.v)), v1 = Math.max(...all.map((p) => p.v));
  const pad = (v1 - v0) * 0.15 || v1 * 0.1 || 1;
  const x = (t) => 10 + ((t - t0) / Math.max(1, t1 - t0)) * 300, y = (v) => 100 - ((v - (v0 - pad)) / (v1 - v0 + 2 * pad)) * 90;
  const add = (tag, a) => { const n = document.createElementNS(NS, tag); for (const [k, v] of Object.entries(a)) n.setAttribute(k, v); svg.append(n); return n; };
  const real = all.filter((p) => !p.proj);
  add('polyline', { points: real.map((p) => `${x(p.t)},${y(p.v)}`).join(' '), class: 'vline' });
  if (info.projection) { const a = real[real.length - 1], b = all[all.length - 1]; add('line', { x1: x(a.t), y1: y(a.v), x2: x(b.t), y2: y(b.v), class: 'vproj' }); add('circle', { cx: x(b.t), cy: y(b.v), r: 3.5, class: 'vpt proj' }); }
  for (const p of real) add('circle', { cx: x(p.t), cy: y(p.v), r: 3.5, class: 'vpt' });
  return svg;
}

function value(w) {
  const info = valueInfo(w);
  const box = card('Value');
  const l = info.latest;
  const first = info.entries[0];
  const change = l && first && l !== first ? l.value - first.value : null;
  box.append(el('div', { class: 'pg-stats' },
    el('div', {}, el('div', { class: 'pg-big' }, l ? money(l.value) : '—'), el('div', { class: 'eyebrow' }, l ? `Latest · ${fmtD(l.date)}` : 'No value yet')),
    change != null ? el('div', {}, el('div', { class: 'pg-mid trend-' + info.trend }, `${change >= 0 ? '+' : '−'}${money(Math.abs(change))}`), el('div', { class: 'eyebrow' }, `since ${fmtD(first.date)}`)) : null));
  if (info.entries.length >= 2) {
    box.append(valueChart(info), el('div', { class: 'muted small' },
      { up: '▲ Rising', down: '▼ Falling', flat: '▬ Holding steady' }[info.trend],
      info.projection ? ` · projected ${money(info.projection.value)} by ${fmtD(info.projection.date)} (a straight-line guess, not a valuation)` : ' · a projection appears from 3 entries'));
  }
  if (info.entries.length) {
    box.append(el('details', { class: 'pg-more' }, el('summary', {}, `All entries (${info.entries.length})`),
      el('div', { class: 'vlist' }, info.entries.slice().reverse().map((e) => el('div', { class: 'vrow' },
        el('span', {}, fmtD(e.date)), el('b', {}, money(e.value)), el('span', { class: 'muted small' }, e.note || ''),
        el('button', { type: 'button', class: 'icon-btn sm danger', 'aria-label': 'Delete value', onclick: async () => {
          if (!(await confirmModal('Delete this value?', `${money(e.value)} on ${fmtD(e.date)}`, 'Delete', true))) return;
          w.valueHistory = w.valueHistory.filter((x) => x !== e && x.id !== e.id); syncValue(w); store.save(); store.emit('watches');
        } }, '×'))))));
  }
  box.append(el('button', { type: 'button', class: 'btn sm primary', onclick: () => addValue(w) }, '＋ Add value'));
  return box;
}
function syncValue(w) { const l = valueInfo(w).latest; w.value = l ? l.value : null; }
function addValue(w) {
  const date = el('input', { type: 'date', class: 'input', value: isoDay() });
  const val = el('input', { type: 'text', inputmode: 'decimal', class: 'input', placeholder: 'e.g. 12500' });
  const note = el('input', { type: 'text', class: 'input', placeholder: 'e.g. Dealer quote, insurance valuation' });
  openModal({ title: 'Add a value', content: [el('div', { class: 'row2' }, el('label', { class: 'field' }, el('span', {}, 'Date'), date), el('label', { class: 'field' }, el('span', {}, `Value (${d().money || 'GBP'})`), val)), el('label', { class: 'field' }, el('span', {}, 'Note'), note),
    el('p', { class: 'muted small' }, 'Entered by you — nothing is looked up online.')],
    actions: [{ label: 'Cancel' }, { label: 'Save', kind: 'primary', onClick: () => {
      const v = Number(val.value.replace(/[£$€,\s]/g, ''));
      if (!val.value || Number.isNaN(v) || !date.value) { toast('Enter a date and a value'); return false; }
      (w.valueHistory ||= []).push({ id: store.uid(), date: date.value, value: v, note: note.value.trim() });
      syncValue(w); store.save(); store.emit('watches');
    } }] });
  setTimeout(() => val.focus(), 200);
}

/* ---------- 9. Details ---------- */
const kv = (k, v) => (v == null || v === '' ? null : el('div', { class: 'fact' }, el('span', { class: 'fact-k' }, k), el('span', { class: 'fact-v' }, v)));
function serialEl(w) {
  if (!w.serial) return null;
  const v = el('button', { type: 'button', class: 'link-btn serial', onclick: () => { v.textContent = v.textContent.startsWith('•') ? w.serial : '•••••• (tap to show)'; } }, '•••••• (tap to show)');
  return el('div', { class: 'fact' }, el('span', { class: 'fact-k' }, 'Serial number'), v);
}
const DETAIL_KEYS = ['year', 'movement', 'calibre', 'jewels', 'bph', 'powerReserve', 'caseSize', 'caseMaterial', 'thickness', 'lugWidth',
  'waterResistance', 'crystal', 'dial', 'strap', 'purchaseDate', 'purchasePrice', 'boughtFrom', 'condition', 'serial', 'notes'];
const hasDetails = (w) => DETAIL_KEYS.some((k) => w[k] != null && w[k] !== '') || featuresOf(w).length > 0 || (w.categories || []).length > 0;
function promptCard(title, text, onclick) {
  return el('button', { type: 'button', class: 'pg-card pg-prompt', onclick },
    el('span', { class: 'pg-h' }, title), el('span', { class: 'pg-prompt-t' }, text), el('span', { class: 'pg-prompt-go', 'aria-hidden': 'true' }, '›'));
}
function details(w) {
  if (!hasDetails(w)) return promptCard('Details', 'Click here to add details about your watch', () => openWatchEditor(w));
  const feats = featuresOf(w), cats = w.categories || [];
  return card('Details',
    el('div', { class: 'facts' },
      kv('Model name', w.model), kv('Model number', w.reference), serialEl(w), kv('Year made', w.year),
      kv('Movement', [movementLabel(w.movement), w.calibre].filter(Boolean).join(' · ')), kv('Jewels', w.jewels),
      kv('Beats per hour', w.bph ? `${Number(w.bph).toLocaleString('en-GB')} vph` : null), kv('Power reserve', w.powerReserve ? `${w.powerReserve} h` : null),
      kv('Case', [w.caseSize ? `${w.caseSize} mm` : null, w.caseMaterial, w.thickness ? `${w.thickness} mm thick` : null].filter(Boolean).join(' · ')),
      kv('Water resistance', w.waterResistance), kv('Crystal', w.crystal), kv('Dial', w.dial), kv('Strap / bracelet', w.strap),
      kv('Bought', [w.purchaseDate ? fmtD(w.purchaseDate) : null, w.purchasePrice != null ? money(w.purchasePrice) : null, w.boughtFrom].filter(Boolean).join(' · ')),
      kv('Box & papers', w.box || w.papers ? [w.box ? 'Box' : null, w.papers ? 'Papers' : null].filter(Boolean).join(' + ') : null), kv('Condition', w.condition)),
    feats.length ? el('div', { class: 'tagset' }, el('div', { class: 'chips' }, feats.map((f) => el('span', { class: 'chip-tag' }, featureLabel(d(), f))))) : null,
    cats.length ? el('div', { class: 'tagset' }, el('div', { class: 'chips' }, cats.map((c) => el('span', { class: 'chip-tag cat' }, categoryLabel(d(), c))))) : null,
    w.notes ? el('p', { class: 'notes' }, w.notes) : null,
    el('button', { type: 'button', class: 'link-btn', onclick: () => openWatchEditor(w) }, 'Change details'));
}

/* ---------- 10. Sentimental ---------- */
function sentimental(w) {
  const lab = (list, v) => (list.find((x) => x[0] === v) || [])[1];
  const leftTo = w.willStatus === 'no' ? null : w.willTo, leftNote = w.willStatus === 'no' ? null : w.willNote;
  const has = w.howAcquired || w.whyBought || w.story || w.fromWho || w.occasion || leftTo || leftNote;
  return el('details', { class: 'pg-card pg-drop' }, el('summary', { class: 'pg-h' }, 'Sentimental'),
    has ? el('div', { class: 'facts' }, kv('How I got it', lab(HOW_ACQUIRED, w.howAcquired)), kv('Why', lab(WHY_BOUGHT, w.whyBought)), kv('From', w.fromWho), kv('Occasion', w.occasion), kv('To be left to', leftTo), kv('Note for them', leftNote)) : el('p', { class: 'muted small' }, 'How it came to you, why, and its story.'),
    w.story ? el('blockquote', { class: 'story' }, w.story) : null,
    el('button', { type: 'button', class: 'btn sm', onclick: () => openWatchEditor(w, { focusGroup: 'Sentimental' }) }, has ? '✎ Edit story' : '＋ Add its story'));
}

/* ---------- 11. Insurance ---------- */
// The details insurers usually ask for (UK watch / jewellery schedules): identity, condition, proof of ownership,
// a current valuation and the policy itself. Shared watch fields (serial, reference…) are the same as in Details.
const INS_FIELDS = [
  ['serial', 'Serial number', 'w'], ['reference', 'Model / reference number', 'w'], ['year', 'Year made', 'w', 'number'],
  ['caseMaterial', 'Case material', 'w'], ['dial', 'Dial', 'w'], ['strap', 'Strap / bracelet', 'w'],
  ['marks', 'Distinguishing marks or engravings', 'i', 'textarea'],
  ['purchaseDate', 'Purchase date', 'w', 'date'], ['purchasePrice', 'Purchase price', 'w', 'number'], ['boughtFrom', 'Where bought', 'w'],
  ['valueAmount', 'Latest valuation', 'i', 'number'], ['valueDate', 'Valuation date', 'i', 'date'], ['valuer', 'Valued by', 'i'],
  ['insurer', 'Insurer', 'i'], ['policyNo', 'Policy number', 'i'], ['sumInsured', 'Sum insured', 'i', 'number'], ['renewal', 'Renewal date', 'i', 'date'],
];
const insVal = (w, [k, , where]) => (where === 'w' ? w[k] : (w.insurance || {})[k]);
const insFilled = (w) => Object.values(w.insurance || {}).some((v) => v != null && v !== '') || Object.keys(w.insPhotos || {}).length > 0 || (w.insDocs || []).length > 0;

function editInsurance(w) {
  const inputs = INS_FIELDS.map((f) => {
    const [k, label, , type] = f, v = insVal(w, f);
    const inp = type === 'textarea' ? el('textarea', { class: 'input', rows: 2 }, v || '')
      : el('input', { class: 'input', type: type === 'date' ? 'date' : 'text', inputmode: type === 'number' ? 'decimal' : null, value: v == null ? '' : String(v) });
    return [f, el('label', { class: 'field' }, el('span', {}, label), inp), inp];
  });
  const photos = insSection(w, { docButtons: false });
  const fileIn = el('input', { type: 'file', accept: 'application/pdf,image/*', multiple: true, hidden: true });
  const docs = el('p', { class: 'muted small' }, `${(w.insDocs || []).length} document${(w.insDocs || []).length === 1 ? '' : 's'} attached`);
  fileIn.addEventListener('change', async () => {
    for (const f of [...fileIn.files]) {
      try { const id = await addFile(f); (w.insDocs ||= []).push({ id: store.uid(), photoId: id, name: f.name || 'Document', type: f.type, added: Date.now() }); } catch (e) { toast(e.message || 'Could not add that file'); }
    }
    fileIn.value = ''; store.save(); docs.textContent = `${w.insDocs.length} document${w.insDocs.length === 1 ? '' : 's'} attached`;
  });
  openModal({
    title: 'Insurance', className: 'tall',
    content: [el('p', { class: 'muted small' }, 'What insurers usually ask for after a theft or loss. Fill in what you have.'),
      el('div', { class: 'ins-form' }, inputs.map((x) => x[1])),
      photos,
      el('h3', { class: 'sub-title' }, 'Documents'), el('p', { class: 'muted small' }, 'Receipt, valuation certificate, policy schedule — PDF or photo.'),
      docs, el('button', { type: 'button', class: 'btn sm', onclick: () => fileIn.click() }, '＋ Add a document'), fileIn],
    actions: [{ label: 'Cancel' }, { label: 'Save', kind: 'primary', onClick: () => {
      const ins = { ...(w.insurance || {}) };
      const before = { value: w.value, purchasePrice: w.purchasePrice, purchaseDate: w.purchaseDate };
      for (const [[k, , where, type], , inp] of inputs) {
        let v = inp.value.trim();
        if (type === 'number') v = v === '' ? null : Number(v.replace(/[£$€,\s]/g, ''));
        if (v === '') v = null;
        if (where === 'w') w[k] = v; else ins[k] = v;
      }
      w.insurance = ins; recordValues(w, before); store.save(); store.emit('watches'); toast('Insurance details saved');
    } }],
    onClose: () => render(),
  });
}

function insurance(w) {
  const text = 'Add photos and industry standard data to help protect you in the event of theft or loss';
  if (!insFilled(w)) return promptCard('Insurance', text, () => editInsurance(w));
  const ins = w.insurance || {};
  const nPhotos = Object.keys(w.insPhotos || {}).length;
  return el('details', { class: 'pg-card pg-drop' }, el('summary', { class: 'pg-h' }, 'Insurance'),
    el('div', { class: 'facts' },
      serialEl(w) || kv('Serial number', 'Not recorded'), kv('Model number', w.reference),
      kv('Valuation', ins.valueAmount != null ? `${money(ins.valueAmount)}${ins.valueDate ? ` · ${fmtD(ins.valueDate)}` : ''}${ins.valuer ? ` · ${ins.valuer}` : ''}` : null),
      kv('Policy', [ins.insurer, ins.policyNo].filter(Boolean).join(' · ')), kv('Sum insured', ins.sumInsured != null ? money(ins.sumInsured) : null),
      kv('Renewal', ins.renewal ? fmtD(ins.renewal) : null), kv('Marks', ins.marks),
      kv('Photos & documents', `${nPhotos} photo${nPhotos === 1 ? '' : 's'} · ${(w.insDocs || []).length} document${(w.insDocs || []).length === 1 ? '' : 's'}`)),
    el('div', { class: 'acc-btns' },
      el('button', { type: 'button', class: 'btn sm', onclick: () => editInsurance(w) }, 'Update insurance'),
      el('button', { type: 'button', class: 'btn sm primary', onclick: () => import('./pdf.js').then((m) => m.insurancePdf(w)) }, 'Insurance PDF')));
}

/* ---------- 12. Bottom of the page ---------- */
// For-sale QR, Mark as sold and Edit are hidden for now (openSaleQr / openWatchEditor still exist to bring back).
function removeChoice(w) {
  openModal({
    title: `Remove ${w.name}?`,
    content: el('p', { class: 'small' }, 'Mark it as sold to keep its photos and history in Past watches, or delete it for good.'),
    actions: [
      { label: 'Delete permanently', kind: 'danger', onClick: () => { setTimeout(async () => {
        if (await confirmModal(`Delete ${w.name} permanently?`, 'Its photos, readings and history are removed. This can’t be undone.', 'Delete', true)) { await removeWatch(w); closePage(); toast('Deleted'); }
      }, 0); } },
      { label: 'Mark as sold', kind: 'primary', onClick: () => {
        w.status = 'sold'; if (!w.soldDate) w.soldDate = isoDay();
        for (const e of d().wear || []) if (e.watchId === w.id && !e.off) e.off = Date.now();
        store.save(); store.emit('watches'); toast(`${w.name} moved to Past watches`);
      } },
    ],
  });
}

function buttons(w) {
  const owned = (w.status || 'owned') === 'owned', wish = w.status === 'wishlist';
  return el('div', { class: 'pg-buttons' },
    el('button', { type: 'button', class: 'big-btn', onclick: () => import('./pdf.js').then((m) => m.photoAlbum(w)) },
      el('span', { class: 'big-btn-i' }, '📖'), el('span', {}, el('span', { class: 'big-btn-t' }, 'Create a photo album'), el('span', { class: 'big-btn-s' }, 'Everything about this watch, ready to print'))),
    owned ? el('button', { type: 'button', class: 'btn wide danger', onclick: () => removeChoice(w) }, 'Delete this watch from your collection')
      : el('div', { class: 'acc-btns' },
        el('button', { type: 'button', class: 'btn sm', onclick: () => { w.status = 'owned'; store.save(); store.emit('watches'); toast(wish ? 'Moved to your Watch Box' : 'Back in your Watch Box'); } }, wish ? 'Move to Watch Box' : 'Back to Watch Box'),
        el('button', { type: 'button', class: 'btn sm danger', onclick: async () => {
          if (await confirmModal(`Delete ${w.name} permanently?`, 'This can’t be undone.', 'Delete', true)) { await removeWatch(w); closePage(); toast('Deleted'); }
        } }, 'Delete permanently')));
}

/* ---------- The page ---------- */
export function render() {
  const page = $('watch-page');
  const w = currentId && getWatch(currentId);
  if (!page) return;
  if (!w) { closePage(); return; }
  if (isLocked()) { page.replaceChildren(el('div', { class: 'locked-over static' }, el('div', { class: 'locked-pad' }, '🔒'), el('button', { type: 'button', class: 'btn primary', onclick: padlockTapped }, 'Unlock'))); return; }
  const owned = (w.status || 'owned') === 'owned';
  const refresh = () => render();
  const kids = [
    el('div', { class: 'pg-bar' }, el('button', { type: 'button', class: 'back-btn pg-back', onclick: closePage }, '‹ Watch Box')),
    hero(w),
  ];
  if (owned) {
    kids.push(card('Accuracy', accuracyCard(w, { onOpen: (what) => {
      if (what === 'check') { d().selectedWatchId = w.id; store.save(); location.hash = 'clock'; setTimeout(() => document.getElementById('tracker')?.scrollIntoView({ behavior: 'smooth' }), 300); }
      else refresh();
    } })));
    kids.push(timeWorn(w));
  }
  kids.push(card('Galleries', galleryGrid(w, refresh)));
  if (owned) {
    kids.push(card('Where it’s been', miniMap(w, refresh)));
    kids.push(service(w));
  }
  kids.push(value(w));
  kids.push(details(w), sentimental(w));
  if (owned) kids.push(insurance(w));
  kids.push(buttons(w));
  page.replaceChildren(el('div', { class: 'pg' }, ...kids.filter(Boolean)));
}

export function initDetail() {
  store.on('watches', () => { if (currentId) render(); });
  store.on('wear', () => { if (currentId) render(); });
}
