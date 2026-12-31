// Runs inside either version of the app (web or iPhone) and uses its features. Returns { screens, checks, errors }.
// PART is 'screens', 'features', 'timegrapher' or 'camera', put in front by run-web.js or the iPhone's TEST_PROBE.
const mod = (n) => import(new URL(`js/${n}.js`, document.baseURI).href);
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (fn, ms = 10000, what = 'it') => { const end = Date.now() + ms; for (;;) { const v = await fn(); if (v) return v; if (Date.now() > end) throw new Error(`timed out waiting for ${what}`); await wait(150); } };
const $ = (s, r = document) => r.querySelector(s);
const button = (t, r = document) => [...r.querySelectorAll('button,a')].filter((b) => b.offsetParent !== null || b.closest('dialog[open]')).find((b) => b.textContent.trim().includes(t));
const press = async (t, r) => { (await until(() => button(t, r), 8000, `button "${t}"`)).click(); await wait(250); };
const closeAll = () => { document.querySelectorAll('dialog[open]').forEach((d) => d.close()); };
const out = { screens: {}, checks: {}, errors: [] };
addEventListener('error', (e) => out.errors.push(e.message)); addEventListener('unhandledrejection', (e) => out.errors.push(String(e.reason?.message || e.reason)));
const check = async (name, fn, ms = 30000) => {
  try { out.checks[name] = ['ok', String(await Promise.race([fn(), wait(ms).then(() => { throw new Error('took too long'); })]))]; }
  catch (e) { out.checks[name] = ['FAILED', e.message]; }
};
const store = await mod('store');
const files = [];
const catchShares = () => { Object.defineProperty(navigator, 'canShare', { value: () => true, configurable: true }); Object.defineProperty(navigator, 'share', { value: async ({ files: f }) => { files.push(...f); }, configurable: true }); };
/** A drawing of a dial. */
const dial = (g, S, words = ['SEIKO', 'AUTOMATIC'], cx = S / 2, r = S * 0.4) => {
  g.fillStyle = '#b9a58c'; g.fillRect(0, 0, S, S);
  const c = (k, f) => { g.fillStyle = f; g.beginPath(); g.arc(cx, S / 2, r * k, 0, 7); g.fill(); };
  c(1, '#d8dadd'); c(0.96, '#0c0d0f'); c(0.78, '#e8e8e8'); c(0.76, '#101318');
  g.fillStyle = '#fff'; g.textAlign = 'center';
  g.font = `bold ${r * 0.2}px Arial`; g.fillText(words[0], cx, S / 2 - r * 0.32);
  g.font = `bold ${r * 0.1}px Arial`; g.fillText(words[1], cx, S / 2 + r * 0.36);
  for (let i = 0; i < 12; i++) { const a = i * Math.PI / 6; g.beginPath(); g.arc(cx + Math.sin(a) * r * 0.66, S / 2 - Math.cos(a) * r * 0.66, r * 0.05, 0, 7); g.fill(); }
};
const picture = async (S = 1000, words) => { const c = document.createElement('canvas'); c.width = c.height = S; dial(c.getContext('2d'), S, words); return new Promise((r) => c.toBlob(r, 'image/jpeg', 0.9)); };

if (PART === 'screens') {
  const views = ['home', 'clock', 'collection', 'collection/a', 'collection/b', 'collection/c', 'tools/world', 'tools/weather', 'tools/currency', 'tools/timegrapher', 'tools/moon', 'tools/general', 'tools/datezone', 'tools/gmt', 'tools/insurance', 'tools/settings', 'tools/about'];
  // Numbers change from second to second, so only the words are compared.
  const words = () => $('.tab.active').innerText.split('\n').map((l) => l.replace(/[\d.,:−+±-]+/g, '#').trim()).filter((l) => l && l !== '#');
  for (const v of views) { location.hash = v; await wait(v.includes('weather') || v.includes('currency') ? 3500 : 900); out.screens[v] = words(); }
  location.hash = 'tools/alarm'; await wait(700);
  for (const t of ['Alarms', 'Timer', 'Stopwatch', 'Egg timer', 'Medication']) { await press(t, $('.alarm-nav')); out.screens['alarm: ' + t] = words(); }
  location.hash = 'collection'; await wait(600);
  for (const t of ['Wishlist', 'Past watches']) { await press(t); out.screens['box: ' + t] = words(); }
}

if (PART === 'features') {
  catchShares();
  const photos = await mod('photos'), coll = await mod('collection'), a = () => coll.getWatch('a');
  await check('Exact time', async () => { const t = await mod('time'); await until(() => t.clock.synced, 15000, 'a time answer'); return `${t.clock.source}, within ${t.clock.accuracy} ms`; });
  let pid;
  await check('Saving a photo', async () => { pid = await photos.addPhoto(new File([await picture()], 'a.jpg', { type: 'image/jpeg' })); const u = await photos.photoUrl(pid, 'full'); const i = new Image(); i.src = u; await i.decode(); a().photos.push(pid); a().face = { id: pid, shape: 'circle' }; store.save(); return `${i.naturalWidth} px, reads back`; });
  await check('Galleries', async () => { const g = await mod('galleries'); await g.addToGallery(a(), 'wrist', new File([await picture()], 'b.jpg', { type: 'image/jpeg' })); return `${g.galleryOf(a(), 'wrist').photoIds.length} photo in Wrist shots`; });
  await check('Insurance document (PDF) attached', async () => { const id = await photos.addFile(new File(['%PDF-1.4 test'], 'receipt.pdf', { type: 'application/pdf' })); const r = await photos.getPhoto(id); await photos.deletePhoto(id); return `${r.mime}, ${r.full.size} bytes`; });
  await check('Export everything', async () => {
    files.length = 0; (await mod('backup')).exportBackup(); const f = await until(() => files[0], 20000, 'the backup file'); const j = JSON.parse(await f.text());
    window.__backup = j; return `${j.data.watches.length} watches, ${Object.keys(j.photos).length} photos, ${Math.round(f.size / 1024)} KB`; });
  await check('Import backup', async () => {
    const j = window.__backup, before = JSON.stringify(j.data.watches); store.get().watches.length = 0; for (const id of Object.keys(j.photos)) await photos.deletePhoto(id);
    const { added, failed } = await photos.importPhotos(j.photos); const r = store.importData(j); if (failed || !r.ok) throw new Error('some were lost');
    if (JSON.stringify(store.get().watches) !== before) throw new Error('the watches came back different'); return `${store.get().watches.length} watches and ${added.length} photos back, identical`; });
  await check('Spreadsheet (CSV)', async () => (await mod('insurance')).buildCsv().split('\r\n').length + ' lines');
  await check('Insurance list to print', async () => { location.hash = 'tools/insurance'; await wait(500); await press('Open insurance list'); const f = await until(() => $('#print-view iframe'), 9000, 'the preview'); await until(() => f.contentDocument?.body?.innerText.includes('Pelagos'), 6000, 'the list'); const p = typeof f.contentWindow.print; await press('Close'); return `preview shown, print is a ${p}`; });
  await check('Insurance PDF', async () => { files.length = 0; await (await mod('pdf')).insurancePdf(a()); const f = await until(() => files[0]); return `${(await f.slice(0, 5).text())} ${Math.round(f.size / 1024)} KB`; });
  await check('Photo album PDF', async () => { files.length = 0; await (await mod('pdf')).photoAlbum(a()); const f = await until(() => files[0]); return `${(await f.slice(0, 5).text())} ${Math.round(f.size / 1024)} KB`; });
  await check('Share card', async () => { const c = await (await mod('sharecard')).drawCard(a()); return c instanceof Blob ? `${Math.round(c.size / 1024)} KB picture` : `${c.width} x ${c.height} picture`; });
  await check('For-sale QR code', async () => { coll.openSaleQr(a()); const i = await until(() => $('.qr-img'), 12000, 'the code'); await i.decode(); const w = i.naturalWidth; closeAll(); return `${w} px code`; });
  await check('Reading a dial', async () => { const r = await (await mod('dialscan')).scanDial(await picture(1200)); return `brand ${r.fields.brand}, ${r.found.map((x) => x.join(': ')).join(', ')}`; }, 90000);
  await check('Wearing a watch', async () => { location.hash = 'collection/b'; await wait(700); await press('Wear now'); const n = store.get().wear.filter((x) => !x.off).map((x) => x.watchId).join(); await press('Taken off'); return `on wrist: ${n}; after taking off: ${store.get().wear.filter((x) => !x.off).length}`; });
  await check('Set to zero and accuracy check', async () => { const u = await mod('accuracyui'); const n = a().readings.length; u.setToZero(a()); u.logReading(a(), 2.5); return `${a().readings.length - n} readings added`; });
  await check('Deleting a watch, and undo', async () => { const n = store.get().watches.length; await coll.removeWatch(coll.getWatch('c')); return `${n} then ${store.get().watches.length}`; });
  await check('Map of places', async () => { a().locations = [...(a().locations || []), { id: 'p1', name: 'Paris', lat: 48.85, lng: 2.35, date: '2025-05-01' }, { id: 'p2', name: 'Rome', lat: 41.9, lng: 12.5, date: '2025-06-01' }]; store.save(); (await mod('mapview')).openFullMap(a()); await wait(900); const ok = /Paris|Rome|km/.test(document.body.innerText); await press('Back'); return ok ? 'opens' : 'opened without places'; });
  await check('Globe', async () => { (await mod('globe')).openGlobe(a()); await wait(2500); const c = [...document.querySelectorAll('canvas')].pop(); const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 400) if (d[i]) n++; closeAll(); document.querySelectorAll('[class*=globe]').forEach((x) => x.remove()); return n > 50 ? 'draws' : 'blank'; });
  await check('Place search', async () => (await (await mod('ui')).searchPlaces('London')).slice(0, 1).map((p) => p.name).join());
  await check('Town from a location', async () => (await (await mod('weather')).nearestTown(51.5, -0.12)).town);
  await check('Weather', async () => { location.hash = 'tools/weather'; await until(() => /°/.test($('#weather').innerText), 15000, 'a forecast'); return 'forecast shown'; });
  await check('Exchange rates', async () => { location.hash = 'tools/currency'; await until(() => /updated/i.test($('#currency').innerText), 15000, 'rates'); return Object.keys(store.get().currency.ratesCache?.rates || {}).length + ' currencies'; });
  await check('Stopwatch', async () => { location.hash = 'tools/alarm'; await wait(500); await press('Stopwatch', $('.alarm-nav')); const tap = async (t) => { const b = await until(() => button(t, $('.alarm-view')), 4000, t); b.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, button: 0 })); await wait(300); }; await tap('Start'); await wait(700); await tap('Lap'); await wait(500); await tap('Stop'); const s = store.get().timers.stopwatch; return `${s.laps.length} lap, stopped at about ${(s.base / 1000).toFixed(0)} s`; });
  await check('Alarm sounds', async () => { const s = await mod('alarmsound'); await s.prepare(); const r = []; for (const t of ['soft', 'medium', 'harsh', 'chime']) { if (await s.start(t, 0.05)) r.push(t); s.stop(); } return `${r.length} of 4 play`; }, 90000);
  await check('Ringing screen', async () => { const r = await mod('ring'); let done = false; r.ringAlert({ title: 'Test', sound: 'soft', buttons: [{ label: 'Stop', kind: 'primary', fn: () => { done = true; } }] }); await until(() => /Sound on/.test($('#ar-sound')?.textContent || ''), 9000, 'sound'); const s = $('#ar-sound').textContent; await press('Stop', $('#alarm-ring')); return `${s}, stops: ${done}`; });
  await check('Countdown timer ends', async () => { location.hash = 'tools/alarm'; await wait(300); store.get().timers.countdown = { dur: 2000, endAt: Date.now() + 1500, sound: 'soft' }; store.save(); await until(() => $('#alarm-ring'), 6000, 'the ring'); await press('Stop', $('#alarm-ring')); return 'rings'; });
  await check('Spoken alerts', async () => `${speechSynthesis.getVoices().length ? 'voices available' : await wait(1500).then(() => speechSynthesis.getVoices().length ? 'voices available' : 'no voices')}`);
  await check('Sleep listening', async () => {
    const real = navigator.mediaDevices?.getUserMedia; const ctx = new AudioContext(), dst = ctx.createMediaStreamDestination(), o = ctx.createOscillator(), g = ctx.createGain(), n = ctx.createGain(); o.frequency.value = 140; g.gain.value = 0.0005; o.connect(g).connect(dst); o.start(); await ctx.resume();
    for (let i = 0; i < 6; i++) { const t = ctx.currentTime + 1 + i * 3.5; g.gain.setValueAtTime(0.25, t); g.gain.setValueAtTime(0.0005, t + 1.2); }
    Object.defineProperty(navigator.mediaDevices, 'getUserMedia', { value: async () => dst.stream, configurable: true });
    const s = await mod('sleep'); const err = await s.startSleep(true); if (err) throw new Error(err); await wait(20000); const b = store.get().sleep.current.buckets; s.endSleep({ show: false }); await ctx.close(); if (real) Object.defineProperty(navigator.mediaDevices, 'getUserMedia', { value: real.bind(navigator.mediaDevices), configurable: true }); return `${b.reduce((x, y) => x + y[0], 0)} of 6 snores counted`; }, 40000);
  await check('Good-morning screen', async () => { const t = Date.now(); (await mod('morning')).showMorning({ night: { start: t - 8 * 3600000, onset: t - 7.6 * 3600000, end: t, listen: true, snoreMin: 5, restMin: 10, voices: [], buckets: [] }, tone: 'soft' }); await wait(1500); const ok = /score|sleep/i.test(document.body.innerText); return ok ? 'shows' : 'missing'; });
  await check('Watch Box lock with a PIN', async () => {
    document.querySelectorAll('[class*=morning]').forEach((x) => x.remove()); closeAll(); const l = await mod('lock'); l.padlockTapped(); await wait(500); const box = $('dialog[open]'); const [p, q] = box.querySelectorAll('.pin-in'); p.value = q.value = '2468'; const c = box.querySelector('.check'); if (c) c.checked = false; await press('Turn on lock', box);
    await until(() => l.lockEnabled(), 9000, 'the lock'); l.lockNow(); const locked = l.isLocked(); const u = l.unlock(); await wait(500); const d = [...document.querySelectorAll('dialog[open]')].pop(); d.querySelector('.pin-in').value = '1111'; await press('Unlock', d); await wait(900); const wrong = l.isLocked(); d.querySelector('.pin-in').value = '2468'; [...d.querySelectorAll('button')].pop().click(); await u; return `locks: ${locked}, wrong PIN refused: ${wrong}, right PIN opens: ${!l.isLocked()}`; });
  await check('Watch birthday', async () => { store.get().boxLock = { enabled: false }; const t = new Date(); coll.getWatch('b').purchaseDate = `2020-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')}`; (await mod('birthday')).checkBirthdays(true); await wait(900); return /birthday/i.test(document.body.innerText) ? 'celebrates' : 'nothing shown'; });
  await check('Safety copy before an update', async () => `${(await (await mod('backup')).listSnapshots()).length} kept`);
}

if (PART === 'timegrapher') await check('Timegrapher, artificial watch at +6.0 s/day', async () => {
  const ctx = new AudioContext(), dst = ctx.createMediaStreamDestination(); await ctx.resume();
  const rate = ctx.sampleRate, beat = 0.125 / (1 + 6 / 86400);
  const hiss = ctx.createBufferSource(), hb = ctx.createBuffer(1, rate * 3, rate), h = hb.getChannelData(0); for (let i = 0; i < h.length; i++) h[i] = (Math.random() - 0.5) * 0.002; hiss.buffer = hb; hiss.loop = true; hiss.connect(dst); hiss.start();
  const tb = ctx.createBuffer(1, Math.round(rate * 0.012), rate), td = tb.getChannelData(0); for (let i = 0; i < td.length; i++) td[i] = Math.sin(2 * Math.PI * 5200 * i / rate) * Math.exp(-i / (rate * 0.0018)) * 0.5;
  Object.defineProperty(navigator.mediaDevices, 'getUserMedia', { value: async () => dst.stream, configurable: true });
  location.hash = 'tools/timegrapher'; await wait(700); await press('Measure background');
  await until(() => button('Start measurement') || button('Continue') || button('ready') || button('Next'), 45000, 'the background step');
  let next = ctx.currentTime + 0.5; const t0 = next; let n = 0;
  const feed = setInterval(() => { while (next < ctx.currentTime + 1.5) { const s = ctx.createBufferSource(); s.buffer = tb; s.connect(dst); s.start(next); n++; next = t0 + n * beat; } }, 200);
  for (let i = 0; i < 4 && !$('#tg-stage'); i++) { const b = button('Start measurement') || button('Continue') || button('ready') || button('Next') || button('Start'); b?.click(); await wait(900); }
  await until(() => $('#tg-result .tg-r-head, #tg-result .tg-r-fail'), 160000, 'the result'); await wait(1800); clearInterval(feed); await ctx.close();
  const r = $('#tg-result'); return r.querySelector('.tg-r-fail') ? 'could not hear a tick' : `${r.querySelector('.tg-r-rate').textContent} s/day, ${[...r.querySelectorAll('.tg-r-val')].map((x) => x.textContent).join(', ')}, ${button('Saved automatically', r) ? 'saved' : 'not saved'}`;
}, 240000);

if (PART === 'camera') await check('Adding a watch with the camera', async () => {
  const c = document.createElement('canvas'); c.width = 1080; c.height = 1080; const g = c.getContext('2d'); let i = 0;
  const draw = setInterval(() => dial(g, 1080, ['SEIKO', 'AUTOMATIC'], 540 + Math.sin(i++ / 5), 330), 40);
  Object.defineProperty(navigator.mediaDevices, 'getUserMedia', { value: async () => c.captureStream(25), configurable: true });
  const before = store.get().watches.length; (await mod('collection')).addWatch();
  const notes = []; const v = await until(() => $('video'), 6000, 'the viewfinder'); await until(() => v.videoWidth, 9000, 'a live picture'); notes.push('live view');
  const got = await until(() => $('.scan-layer') || $('.cam-pv-wrap'), 20000, 'the automatic photo'); notes.push('took the photo itself'); if (!got) throw new Error();
  await until(() => $('.cam-pv-wrap'), 100000, 'the dial reading'); const read = [...document.querySelectorAll('.scan-chip')].map((x) => x.innerText.replace(/\s+/g, ' ')).join(', '); notes.push(`read: ${read || 'nothing'}`);
  await until(() => [...document.querySelectorAll('dialog[open]')].some((d) => /Which watch is it/.test(d.innerText)), 15000, 'Which watch is it?'); await wait(400);
  await press('Continue', [...document.querySelectorAll('dialog[open]')].pop()); await wait(700); const ed = [...document.querySelectorAll('dialog[open]')].pop(); await press('Save', ed); await wait(1200); clearInterval(draw);
  const w = store.get().watches.at(-1); if (store.get().watches.length !== before + 1) throw new Error('the watch wasn’t added'); notes.push(`added ${w.brand || w.name} with ${w.face ? 'its picture' : 'no picture'}`); return notes.join('; ');
}, 150000);

return JSON.stringify(out);
