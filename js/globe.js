// Globe: a fly-in from space to a view that frames every place the watch has been (like an Earth-app intro).
// Drawn on the phone from the offline world outline; no routes, no tracks.
import { el } from './ui.js';
import { getWatch } from './collection.js';
import { placesOf } from './model.js';

const R2D = 180 / Math.PI, D2R = Math.PI / 180;
let rings = null;

async function loadRings() {
  if (rings) return rings;
  const { WORLD_PATH } = await import('./worldmap.js');
  rings = [];
  for (const m of WORLD_PATH.matchAll(/M([^MZ]+)Z?/g)) {
    const nums = m[1].split(/[L\s,]+/).filter(Boolean).map(Number);
    const ring = [];
    for (let i = 0; i + 1 < nums.length; i += 2) ring.push([(nums[i] - 180) * D2R, (90 - nums[i + 1]) * D2R]);
    if (ring.length > 2) rings.push(ring);
  }
  return rings;
}

// Unit vector ↔ lon/lat
const vec = (lon, lat) => [Math.cos(lat) * Math.cos(lon), Math.cos(lat) * Math.sin(lon), Math.sin(lat)];
const ease = (t) => (t < 0.5 ? 4 * t * t * t : 1 - (-2 * t + 2) ** 3 / 2);

/** The view that frames all the places: their centre and how far the farthest one is from it. */
function frame(places) {
  const v = places.reduce((s, p) => { const u = vec(p.lng * D2R, p.lat * D2R); return [s[0] + u[0], s[1] + u[1], s[2] + u[2]]; }, [0, 0, 0]);
  const n = Math.hypot(...v) || 1;
  const c = [v[0] / n, v[1] / n, v[2] / n];
  const lon = Math.atan2(c[1], c[0]), lat = Math.asin(Math.max(-1, Math.min(1, c[2])));
  let ang = 0;
  for (const p of places) { const u = vec(p.lng * D2R, p.lat * D2R); ang = Math.max(ang, Math.acos(Math.max(-1, Math.min(1, u[0] * c[0] + u[1] * c[1] + u[2] * c[2])))); }
  return { lon, lat, ang };
}

export async function openGlobe(w0) {
  const w = getWatch(w0.id) || w0;
  const { places } = placesOf(w);
  if (!places.length) return;
  const data = await loadRings();
  const canvas = el('canvas', { class: 'globe-canvas', 'aria-label': `Globe with ${places.length} places` });
  const replay = el('button', { type: 'button', class: 'btn sm', hidden: true }, '↺ Replay');
  const overlay = el('div', { class: 'globe', role: 'dialog', 'aria-label': 'Globe' },
    canvas,
    el('div', { class: 'globe-bar' }, el('button', { type: 'button', class: 'btn sm', onclick: () => close() }, '‹ Back'),
      el('div', { class: 'globe-title' }, w.name), replay));
  document.body.append(overlay);
  const g = canvas.getContext('2d');
  let W = 0, H = 0, dpr = 1;
  const size = () => { dpr = devicePixelRatio || 1; W = overlay.clientWidth; H = overlay.clientHeight; canvas.width = W * dpr; canvas.height = H * dpr; };
  size();
  const onResize = () => { size(); if (!raf) draw(endState()); };
  addEventListener('resize', onResize);

  // Stars, fixed for this visit.
  const stars = Array.from({ length: 260 }, () => [Math.random(), Math.random(), Math.random() * 1.3 + 0.2, Math.random()]);
  const f = frame(places);
  const minWH = () => Math.min(W, H);
  // End radius: the farthest place sits ~40% of the screen from the centre (whole globe if they're spread wide).
  const endR = () => (f.ang > 1.2 ? minWH() * 0.42 : Math.min(minWH() * 60, (minWH() * 0.36) / Math.max(Math.sin(f.ang + 0.08), 0.004)));
  const startR = () => minWH() * 0.03;
  const endState = () => ({ lon: f.lon, lat: f.lat, R: endR(), k: 1 });

  function project(lon, lat, s) {
    const cosc = Math.sin(s.lat) * Math.sin(lat) + Math.cos(s.lat) * Math.cos(lat) * Math.cos(lon - s.lon);
    let x = Math.cos(lat) * Math.sin(lon - s.lon), y = Math.cos(s.lat) * Math.sin(lat) - Math.sin(s.lat) * Math.cos(lat) * Math.cos(lon - s.lon);
    if (cosc < 0) { const n = Math.hypot(x, y) || 1; x /= n; y /= n; }   // behind: pin to the horizon so land shapes close neatly
    return [W / 2 + x * s.R, H / 2 - y * s.R, cosc >= 0];
  }

  function draw(s) {
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.fillStyle = '#03050a'; g.fillRect(0, 0, W, H);
    const fade = Math.max(0, 1 - s.R / (minWH() * 3));
    for (const [x, y, r, b] of stars) { g.globalAlpha = (0.35 + b * 0.65) * fade; g.fillStyle = '#fff'; g.fillRect(x * W, y * H, r, r); }
    g.globalAlpha = 1;
    // Atmosphere glow and ocean.
    const cx = W / 2, cy = H / 2;
    const glow = g.createRadialGradient(cx, cy, s.R * 0.95, cx, cy, s.R * 1.18);
    glow.addColorStop(0, 'rgba(120,170,255,.35)'); glow.addColorStop(1, 'rgba(120,170,255,0)');
    g.fillStyle = glow; g.beginPath(); g.arc(cx, cy, s.R * 1.18, 0, 7); g.fill();
    const sea = g.createRadialGradient(cx - s.R * 0.35, cy - s.R * 0.35, s.R * 0.1, cx, cy, s.R);
    sea.addColorStop(0, '#1d3f6e'); sea.addColorStop(1, '#0a1a33');
    g.fillStyle = sea; g.beginPath(); g.arc(cx, cy, s.R, 0, 7); g.fill();
    // Land
    g.save(); g.beginPath(); g.arc(cx, cy, s.R, 0, 7); g.clip();
    g.fillStyle = '#3b4f3a'; g.strokeStyle = 'rgba(210,225,200,.35)'; g.lineWidth = 0.6;
    for (const ring of data) {
      let any = false;
      g.beginPath();
      ring.forEach(([lon, lat], i) => { const [x, y, vis] = project(lon, lat, s); if (vis) any = true; if (i) g.lineTo(x, y); else g.moveTo(x, y); });
      if (!any) continue;
      g.closePath(); g.fill(); g.stroke();
    }
    // Shading
    const shade = g.createRadialGradient(cx - s.R * 0.4, cy - s.R * 0.4, s.R * 0.2, cx, cy, s.R * 1.02);
    shade.addColorStop(0, 'rgba(255,255,255,.06)'); shade.addColorStop(1, 'rgba(0,0,0,.45)');
    g.fillStyle = shade; g.fillRect(cx - s.R, cy - s.R, s.R * 2, s.R * 2);
    g.restore();
    // Pins appear as we arrive.
    if (s.k > 0.7) {
      const a = Math.min(1, (s.k - 0.7) / 0.3);
      g.font = '600 12px -apple-system, Segoe UI, sans-serif';
      for (const p of places) {
        const [x, y, vis] = project(p.lng * D2R, p.lat * D2R, s);
        if (!vis) continue;
        g.globalAlpha = a;
        g.fillStyle = 'rgba(201,169,110,.35)'; g.beginPath(); g.arc(x, y, 11, 0, 7); g.fill();
        g.fillStyle = '#e6cf9f'; g.beginPath(); g.arc(x, y, 5, 0, 7); g.fill();
        if (p.placeName) { g.fillStyle = '#f4efe7'; g.fillText(p.placeName.split(',')[0], x + 10, y - 9); }
      }
      g.globalAlpha = 1;
    }
  }

  let raf = 0;
  function play() {
    replay.hidden = true;
    const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const T = reduced ? 1 : 5200, t0 = performance.now();
    const from = { lon: f.lon - 140 * D2R, lat: 12 * D2R };
    const step = (now) => {
      const t = Math.min(1, (now - t0) / T), e = ease(t);
      const R = startR() * (endR() / startR()) ** e;            // log zoom feels like flying in
      draw({ lon: from.lon + (f.lon - from.lon) * e, lat: from.lat + (f.lat - from.lat) * e, R, k: t });
      if (t < 1) raf = requestAnimationFrame(step); else { raf = 0; replay.hidden = false; }
    };
    raf = requestAnimationFrame(step);
  }
  replay.addEventListener('click', play);
  function close() { cancelAnimationFrame(raf); removeEventListener('resize', onResize); overlay.remove(); }
  play();
  void R2D;
}
