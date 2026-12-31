// node box3d-photos.js <folder> <cutout.png> <dial.jpg> …: the same watch as a whole cut-out and as a dial-only photo, straight on and turned.
const { chromium, devices } = require('playwright'), { execSync } = require('child_process'), path = require('path'), fs = require('fs');
const [dir, ...files] = process.argv.slice(2);
(async () => {
  const seed = JSON.parse(execSync(`node ${path.join(__dirname, 'seed.js')}`).toString());
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const c = await b.newContext({ ...devices['iPhone 13'], defaultBrowserType: undefined, deviceScaleFactor: 1, serviceWorkers: 'block' });
  const watches = files.map((f, i) => ({ ...seed.watches[1], id: 'p' + i, brand: 'Rolex', model: i % 2 ? 'Dial only' : 'Whole watch', name: 'Rolex ' + i, strap: '', caseMaterial: 'Steel' }));
  await c.addInitScript((d) => { localStorage.getItem('atomic-clock-data-v1') || localStorage.setItem('atomic-clock-data-v1', d); }, JSON.stringify({ ...seed, watches, lastRunVersion: '74' }));
  const p = await c.newPage(); p.on('pageerror', (e) => console.log('ERROR', e.message));
  await p.goto('http://localhost:8123/#collection'); await p.waitForTimeout(600);
  await p.evaluate(async (pics) => {
    const s = await import('/js/store.js'), ph = await import('/js/photos.js');
    for (const [i, u] of pics.entries()) { const blob = await (await fetch(u)).blob(), w = s.get().watches.find((x) => x.id === 'p' + i); w.face = await ph.addPhoto(new File([blob], 'a', { type: blob.type })); w.faceShape = i % 2 ? 'circle' : 'cutout'; }
    s.save(); window.b3 = await (await import('/js/box3d.js')).openBox3d(); b3.skip();
  }, files.map((f) => `data:image/${/png$/.test(f) ? 'png' : 'jpeg'};base64,${fs.readFileSync(f).toString('base64')}`));
  await p.waitForTimeout(3500); await p.screenshot({ path: path.join(dir, 'tray.png') });
  for (let i = 0; i < 2; i++) for (const [n, x, y] of [['front', 0, 0], ['turned', 0.1, -0.5]]) { await p.evaluate(([i, x, y]) => { b3.lift(i); b3.hold(x, y); }, [i, x, y]); await p.waitForTimeout(n === 'front' ? 3500 : 900); await p.screenshot({ path: path.join(dir, `${i ? 'dial' : 'whole'}-${n}.png`) }); }
  await b.close();
})().catch((e) => { console.log('FAILED', e.message.slice(0, 400)); process.exit(1); });
