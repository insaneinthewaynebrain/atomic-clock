// node timegrapher.js [native|web] [seconds a day]: times an artificial watch from start to result.
// 'native' pretends to be the iPhone app and sends sound at four times normal speed; 'web' uses a pretend browser microphone.
const { chromium, devices } = require('playwright'), { execSync } = require('child_process'), path = require('path');
(async () => {
  const [kind = 'native', want = '6'] = process.argv.slice(2);
  const b = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
  const c = await b.newContext({ ...devices['iPhone 13'], defaultBrowserType: undefined, serviceWorkers: 'block' });
  await c.addInitScript(([data, kind, want]) => {
    localStorage.setItem('atomic-clock-data-v1', data);
    const R = 48000, beat = 0.125 / (1 + want / 86400), click = Float32Array.from({ length: 600 }, (_, i) => Math.sin(2 * Math.PI * 5200 * i / R) * Math.exp(-i / 86) * 0.05);
    window.ticking = false;
    if (kind === 'native') {
      let at = 5e6, timer = null, t0 = null;
      const fill = (n) => { const d = new Float32Array(n); for (let i = 0; i < n; i++) d[i] = (Math.random() - 0.5) * 2e-4; if (window.ticking) { t0 ??= at; for (let k = Math.max(0, Math.floor((at - t0 - 600) / (beat * R))); ; k++) { const s = Math.round(t0 + k * beat * R) - at; if (s >= n) break; for (let i = Math.max(0, -s); i < 600 && s + i < n; i++) d[s + i] += click[i]; } } at += n; return d; };
      window.NativeApp = { appName: 'Watch Box', alarmsOn: true, keepCopy() {}, call: async (n) => (n === 'alarm.sync' ? { on: true, failed: 0 } : n === 'time' ? { ahead: 0, within: 9 } : true),
        listen: async (fn) => { timer = setInterval(() => { for (let i = 0; i < 4; i++) { const a = at; fn(a, fill(4800)); } }, 100); return { rate: R, name: 'iPhone' }; }, stopListening: async () => { clearInterval(timer); window.micShut = true; } };
    } else {
      navigator.mediaDevices.getUserMedia = async () => { const x = new AudioContext({ sampleRate: R }), out = x.createMediaStreamDestination(); await x.resume(); const h = x.createBuffer(1, R, R), hd = h.getChannelData(0); for (let i = 0; i < R; i++) hd[i] = (Math.random() - 0.5) * 2e-4; const hs = x.createBufferSource(); hs.buffer = h; hs.loop = true; hs.connect(out); hs.start(); const tb = x.createBuffer(1, 600, R); tb.copyToChannel(click, 0); let t0 = null, k = 0; setInterval(() => { if (!window.ticking) return; t0 ??= x.currentTime + 0.3; while (t0 + k * beat < x.currentTime + 1.5) { const s = x.createBufferSource(); s.buffer = tb; s.connect(out); s.start(t0 + k++ * beat); } }, 200); return out.stream; };
    }
  }, [execSync(`node ${path.join(__dirname, 'seed.js')}`).toString().trim(), kind, Number(want)]);
  const p = await c.newPage(); p.on('pageerror', (e) => console.log('ERROR', e.message));
  await p.goto('http://localhost:8123/#tools/timegrapher'); await p.waitForTimeout(700);
  await p.click('text=Measure background'); await p.waitForTimeout(1500);
  console.log(kind, 'bar while listening:', await p.$eval('.tg-level-bar', (e) => e.style.width));
  await p.click('text=Continue →', { timeout: 45000 }); await p.evaluate(() => { window.ticking = true; }); await p.waitForTimeout(500);
  console.log(kind, 'bar with the watch ticking:', await p.$$eval('.tg-level-bar', (x) => x.map((e) => e.style.width).join()));
  const names = () => p.$$eval('#tool-timegrapher-body button', (x) => x.filter((e) => e.offsetParent).map((e) => e.textContent.trim()));
  for (let i = 0; i < 4 && !(await p.$('#tg-stage')); i++) { const n = (await names()).find((t) => /^(Start|Continue|The watch is|Watch is|It’s in|Ready|▶)/i.test(t)); if (!n) { console.log(await names()); break; } await p.locator('#tool-timegrapher-body button', { hasText: n }).last().click(); await p.waitForTimeout(400); }
  await p.waitForSelector('.tg-r-head, .tg-r-fail', { timeout: 160000 }); await p.waitForTimeout(1700);
  console.log(kind, `asked for ${want}, got:`, (await p.innerText('#tg-result')).replace(/\s+/g, ' ').slice(0, 330));
  console.log(kind, 'microphone closed afterwards:', await p.evaluate(() => !!window.micShut));
  await b.close();
})().catch((e) => { console.log('FAILED', e.message.slice(0, 300)); process.exit(1); });
