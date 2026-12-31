// node run-web.js <part> <folder for the answer>: the web version, in a phone-sized browser, served from the repository.
const { chromium, devices } = require('playwright'), { execSync } = require('child_process'), fs = require('fs'), path = require('path');
(async () => {
  const [part, dir] = process.argv.slice(2);
  const b = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
  const c = await b.newContext({ ...devices['iPhone 13'], defaultBrowserType: undefined, serviceWorkers: 'block', timezoneId: 'Europe/London', locale: 'en-GB' });
  await c.addInitScript((s) => { if (!localStorage.getItem('atomic-clock-data-v1')) localStorage.setItem('atomic-clock-data-v1', s); }, execSync(`node ${path.join(__dirname, 'seed.js')}`).toString().trim());
  const p = await c.newPage(); await p.goto('http://localhost:8123/#home'); await p.waitForTimeout(1500);
  const body = `const PART = ${JSON.stringify(part)};\n` + fs.readFileSync(path.join(__dirname, 'checks.js'), 'utf8');
  fs.writeFileSync(path.join(dir, `web-${part}.json`), await p.evaluate(`(async () => {${body}\n})()`));
  await b.close();
})().catch((e) => { console.error(e.message); process.exit(1); });
