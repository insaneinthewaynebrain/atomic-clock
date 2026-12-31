// node box3d.js <folder>: pictures of the 3D box at each stage, on a phone, unfolded, and with other collections.
const { chromium, devices } = require('playwright'), { execSync } = require('child_process'), path = require('path'), fs = require('fs');
const dir = process.argv[2], only = process.argv[3];
const base = JSON.parse(execSync(`node ${path.join(__dirname, 'seed.js')}`).toString());
const W = (id, brand, model, o) => ({ ...base.watches[0], id, brand, model, name: `${brand} ${model}`, reference: null, readings: [], ...o });
const many = [...base.watches.slice(0, 3), W('d', 'Seiko', 'Alpinist', { dial: 'Green', strap: 'Brown leather' }), W('e', 'Oris', 'Aquis Date', { dial: 'Blue', strap: 'Steel bracelet' }), W('f', 'Tissot', 'PRX', { dial: 'Silver', strap: 'Bracelet' }), W('g', 'Hamilton', 'Khaki Field', { dial: 'Black' }), W('h', 'Longines', 'Master Collection', { dial: 'White', caseMaterial: 'Gold' })];
many[1] = { ...many[1], strap: 'Steel bracelet' }; many[2] = { ...many[2], strap: 'Resin', caseMaterial: 'Resin' };
const RUNS = { phone: [{}, many, 1], wide: [{ viewport: { width: 900, height: 700 } }, many, 0], land: [{ viewport: { width: 844, height: 390 } }, many, 0], empty: [{}, [], 0], one: [{}, many.slice(0, 1), 0] };
(async () => {
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  await Promise.all(Object.entries(RUNS).filter(([n]) => !only || only.split(',').includes(n)).map(async ([n, [o, watches, full]]) => {
    const c = await b.newContext({ ...devices['iPhone 13'], defaultBrowserType: undefined, deviceScaleFactor: 1, serviceWorkers: 'block', ...o });
    await c.addInitScript((d) => { localStorage.getItem('atomic-clock-data-v1') || localStorage.setItem('atomic-clock-data-v1', d); window.NativeApp = { appName: 'Watch Box', alarmsOn: true, keepCopy() {}, call: async (x) => (x === 'time' ? { ahead: 0, within: 8 } : x === 'alarm.sync' ? { on: true, failed: 0 } : true) }; const f = () => document.documentElement.classList.add('black'); document.documentElement ? f() : addEventListener('DOMContentLoaded', f); }, JSON.stringify({ ...base, watches, lastRunVersion: '74' }));
    const p = await c.newPage(); p.on('pageerror', (e) => console.log(n, 'ERROR', e.message)); p.on('console', (m) => { if (m.type() === 'error' || /THREE/.test(m.text())) console.log(n, m.text().slice(0, 300)); });
    const shot = (s) => p.screenshot({ path: path.join(dir, `b3-${n}-${s}.png`) });
    await p.goto('http://localhost:8123/#collection'); await p.waitForTimeout(900);
    if (full) { await shot('list');
      // A drawn "photo" of a dial and bezel, to stand in for someone's own picture.
      await p.evaluate(async () => { const s = await import('/js/store.js'), ph = await import('/js/photos.js'), c = document.createElement('canvas'); c.width = c.height = 900; const g = c.getContext('2d'); const r = (k, f) => { g.fillStyle = f; g.beginPath(); g.arc(450, 450, 450 * k, 0, 7); g.fill(); }; r(1, '#8d9299'); r(0.97, '#15305c'); r(0.76, '#c9ccd0'); r(0.74, '#0b1a35'); g.fillStyle = '#fff'; g.textAlign = 'center'; for (let i = 0; i < 12; i++) { g.save(); g.translate(450, 450); g.rotate(i * Math.PI / 6); g.fillRect(-9, -320, 18, 62); g.font = '600 46px Arial'; g.fillText(String(i * 5 || '▼'), 0, -368); g.restore(); } g.font = '600 40px Arial'; g.fillText('TUDOR', 450, 330); g.lineWidth = 20; g.strokeStyle = '#eee'; g.beginPath(); g.moveTo(450, 450); g.lineTo(610, 350); g.moveTo(450, 450); g.lineTo(330, 260); g.stroke(); const id = await ph.addPhoto(new File([await new Promise((x) => c.toBlob(x, 'image/jpeg', 0.9))], 'a.jpg', { type: 'image/jpeg' })); s.get().watches.find((w) => w.id === 'a').face = id; s.save(); }); }
    await p.evaluate(async () => { window.b3 = await (await import('/js/box3d.js')).openBox3d(); });
    if (full) { await p.waitForTimeout(500); await shot('1closed'); }
    await p.evaluate(() => b3.skip()); await p.waitForTimeout(3500); await shot('2open');
    if (full || n === 'wide') { await p.evaluate(() => b3.lift(0)); await p.waitForTimeout(6000); await shot('3lifted'); }
    if (full) { await p.evaluate(() => { b3.step(1); }); await p.waitForTimeout(6000); await shot('4next'); await p.evaluate(() => { b3.putBack(); b3.turn(1); }); await p.waitForTimeout(5000); await shot('5page2'); }
    console.log(n, JSON.stringify(await p.evaluate(() => b3.state())));
    await p.click('.b3-back'); await p.waitForTimeout(700); console.log(n, 'closed:', !(await p.$('.b3')));
  }));
  await b.close();
})().catch((e) => { console.log('FAILED', e.message.slice(0, 400)); process.exit(1); });
