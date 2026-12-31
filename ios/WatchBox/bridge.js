// Runs before the app's own files. Gives them the iPhone features a web page can't have, using the standard names
// where there is one (sharing, location, keeping the screen on), so most of the app doesn't need to know.
(() => {
  const port = window.webkit.messageHandlers.native;
  const call = (name, args = {}) => port.postMessage({ name, args });
  const base64 = (blob) => new Promise((ok, bad) => {
    const r = new FileReader();
    r.onload = () => ok(r.result.slice(r.result.indexOf(',') + 1));
    r.onerror = () => bad(r.error);
    r.readAsDataURL(blob);
  });
  const define = (on, key, value) => Object.defineProperty(on, key, { value, configurable: true });

  // Printing works from the insurance preview too, which is a page within the page.
  window.print = () => call('print', { html: '<!doctype html>' + document.documentElement.outerHTML, title: document.title });
  if (window !== window.top) return;
  document.documentElement.classList.add('black');      // the app's own look: see "Black steel" in styles.css

  const app = window.NativeApp = { ...window.__native, call };
  delete window.__native;

  // A second copy of the collection as an ordinary file, in case the web storage is ever lost.
  if (app.copy) try { if (!localStorage.getItem(app.copy.key)) localStorage.setItem(app.copy.key, app.copy.data); } catch (e) { console.error(e); }
  delete app.copy;
  let key = null, wait = null;
  const write = () => {
    clearTimeout(wait); wait = null;
    if (key) call('copy', { key, data: localStorage.getItem(key) || '' });
    key = null;
  };
  app.keepCopy = (k) => { key = k; wait ||= setTimeout(write, 1000); };
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') write(); });

  // Raw microphone sound for the timegrapher: listen(fn) calls fn(first sample's number, samples), or fn(-1) if it stops.
  let hearing = null;
  app.listen = async (fn) => { hearing = fn; return call('mic.start'); };
  app.stopListening = () => { hearing = null; return call('mic.stop'); };
  app.heard = (at, text) => {
    if (!hearing) return;
    if (at < 0) { hearing(-1); return; }
    const raw = atob(text), bytes = new Uint8Array(raw.length);
    for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
    hearing(at, new Float32Array(bytes.buffer));
  };

  define(navigator, 'canShare', (d) => !!d?.files?.length);
  define(navigator, 'share', async ({ files, title }) => {
    const id = await call('share.start');
    const PART = 3 * 1024 * 1024;       // a full backup can be hundreds of megabytes, so it goes across in pieces
    for (const f of files) {
      let first = true;
      for (let i = 0; first || i < f.size; i += PART) { await call('share.add', { id, file: f.name, data: await base64(f.slice(i, i + PART)) }); first = false; }
    }
    if (!await call('share.show', { id, title: title || '' })) throw new DOMException('Cancelled', 'AbortError');
  });

  define(navigator, 'geolocation', {
    getCurrentPosition(ok, bad) {
      call('location').then((p) => ok({ coords: { latitude: p.lat, longitude: p.lon, accuracy: p.accuracy }, timestamp: Date.now() }),
        (e) => bad?.({ code: /declined/.test(e.message) ? 1 : 2, message: e.message }));
    },
    watchPosition: () => 0, clearWatch() {},
  });
  const query = navigator.permissions?.query.bind(navigator.permissions);
  define(navigator, 'permissions', { query: async (q) => (q.name === 'geolocation' ? { state: await call('location.state') } : query(q)) });

  let awake = 0;
  define(navigator, 'wakeLock', { request: async () => {
    const lock = new EventTarget();
    lock.released = false;
    lock.release = async () => {
      if (lock.released) return;
      lock.released = true;
      call('awake', { on: --awake > 0 });
      lock.dispatchEvent(new Event('release'));
    };
    await call('awake', { on: ++awake > 0 });
    return lock;
  } });
  define(navigator, 'vibrate', (v) => { call('tap', { strong: Array.isArray(v) || v > 50 }); return true; });
})();
