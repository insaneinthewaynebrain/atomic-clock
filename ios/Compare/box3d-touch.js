// node box3d-touch.js: uses the 3D box the way a finger would, and checks what happens.
const { chromium, devices } = require('playwright'), { execSync } = require('child_process'), path = require('path');
(async () => {
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const c = await b.newContext({ ...devices['iPhone 13'], defaultBrowserType: undefined, deviceScaleFactor: 1, serviceWorkers: 'block' });
  const seed = JSON.parse(execSync(`node ${path.join(__dirname, 'seed.js')}`).toString()); seed.lastRunVersion = '74';
  for (let i = 0; i < 5; i++) seed.watches.push({ ...seed.watches[1], id: 'x' + i, brand: 'Test', model: 'Number ' + i, name: 'Test Number ' + i });
  await c.addInitScript((d) => { localStorage.getItem('atomic-clock-data-v1') || localStorage.setItem('atomic-clock-data-v1', d); window.taps = 0; window.NativeApp = { appName: 'Watch Box', alarmsOn: true, keepCopy() {}, call: async (x) => { if (x === 'tap') window.taps++; return x === 'time' ? { ahead: 0, within: 8 } : x === 'alarm.sync' ? { on: true, failed: 0 } : true; } }; }, JSON.stringify(seed));
  const p = await c.newPage(); p.on('pageerror', (e) => console.log('ERROR', e.message));
  const is = (what, ok) => console.log(ok ? 'ok    ' : 'FAILED', what);
  const name = () => p.evaluate(() => document.querySelector('.b3.lifted .b3-name')?.textContent || '');
  await p.goto('http://localhost:8123/#collection'); await p.waitForTimeout(700);
  await p.tap('.b3-open'); await p.waitForSelector('.b3-canvas'); await p.waitForTimeout(900);
  await p.touchscreen.tap(195, 330); await p.waitForTimeout(4500);
  await p.touchscreen.tap(135, 195); await p.waitForTimeout(700); is('tapping the first watch lifts it: ' + await name(), /Pelagos/.test(await name()));
  await p.waitForTimeout(2500); await p.tap('[aria-label="Next watch"]'); await p.waitForTimeout(500); is('next: ' + await name(), /Speedmaster/.test(await name()));
  await p.tap('.b3-back'); await p.waitForTimeout(400); is('Back puts it down and stays in the box', !(await name()) && !!(await p.$('.b3')));
  await p.waitForTimeout(2500); const swipe = async (x0, x1) => { await p.mouse.move(x0, 450); await p.mouse.down(); await p.mouse.move((x0 + x1) / 2, 450); await p.mouse.move(x1, 450); await p.mouse.up(); };
  await swipe(320, 60); await p.waitForTimeout(500); is('swiping shows the second tray', await p.$eval('.b3-dots', (d) => d.children[1]?.className === 'on'));
  await p.evaluate(() => document.querySelector('.b3-spoken button').click()); await p.waitForTimeout(500); is('VoiceOver button lifts one: ' + await name(), /Number/.test(await name()));
  is('the phone ticks under your finger', (await p.evaluate(() => window.taps)) > 3);
  const want = await name(); await p.tap('.b3-btns .primary'); await p.waitForTimeout(1300); is('“Open this watch” goes to its page: ' + await p.evaluate(() => location.hash), !(await p.$('.b3')) && (await p.innerText('.tab.active')).includes(want));
  await p.goto('http://localhost:8123/#collection'); await p.waitForTimeout(600); await p.tap('.b3-open'); await p.waitForTimeout(700);
  await p.evaluate(async () => { const s = await import('/js/store.js'), l = await import('/js/lock.js'); s.get().boxLock = { enabled: true, salt: 'x', hash: 'x' }; l.lockNow(); }); await p.waitForTimeout(600); is('locking the box closes it', !(await p.$('.b3')));
  await b.close();
})().catch((e) => { console.log('FAILED', e.message.slice(0, 300)); process.exit(1); });
