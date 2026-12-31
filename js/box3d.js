// The Watch Box in 3D: a black lacquer box with steel trim. The lid opens, the light moves as the phone is tilted,
// and each watch sits on its cushion, ready to be tapped and lifted out.
// Everything is modelled here in code; the only pictures are the person's own dial photos.
import * as T from './vendor/three.min.js';
import { el } from './ui.js';
import * as store from './store.js';
import { native } from './native.js';
import { photoUrl } from './photos.js';
import { ownedWatches, wearPastYear, addWatch } from './collection.js';
import { stopsAt } from './wrist.js';
import { isLocked, onLockChange } from './lock.js';
import { fmtDuration } from './ui.js';

const TURN = 0.5;      // a photo only has a front, so a watch turns about 30° each way and no further
const CELL_W = 1.02, CELL_D = 1.2, WALL = 0.12, DEPTH = 0.62;
const damp = (a, b, k, dt) => a + (b - a) * (1 - Math.exp(-k * dt));
const ease = (t) => (t < 0.5 ? 4 * t ** 3 : 1 - (-2 * t + 2) ** 3 / 2);
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const tapFeel = (strong = false) => { if (native) native.call('tap', { strong }).catch(() => {}); };

/* ---------- Drawn textures ---------- */
function drawn(w, h, paint) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  paint(c.getContext('2d'), w, h);
  const t = new T.CanvasTexture(c);
  t.colorSpace = T.SRGBColorSpace; t.anisotropy = 8;
  return t;
}
const FONT = '-apple-system, "SF Pro Display", "Helvetica Neue", Arial, sans-serif';
function fit(g, text, max, size, weight) { do { g.font = `${weight} ${size}px ${FONT}`; size -= 2; } while (g.measureText(text).width > max && size > 12); }

/** Fine grain, for leather and suede. */
function grain(size, strength) {
  const t = drawn(size, size, (g) => {
    const im = g.createImageData(size, size);
    for (let i = 0; i < im.data.length; i += 4) { const v = 128 + (Math.random() - 0.5) * strength; im.data[i] = im.data[i + 1] = im.data[i + 2] = v; im.data[i + 3] = 255; }
    g.putImageData(im, 0, 0);
    g.globalAlpha = 0.6; g.filter = 'blur(1px)'; g.drawImage(g.canvas, 0, 0);
  });
  t.colorSpace = ''; t.wrapS = t.wrapT = T.RepeatWrapping;
  return t;
}

const DIALS = [[/blue|navy/i, '#16386b', '#071326'], [/green/i, '#1d5a41', '#07190f'], [/white|cream|ivory/i, '#f4f1ea', '#cfcbc2'], [/silver|grey|gray/i, '#c9ccd0', '#8b8f95'],
  [/champagne|gold/i, '#d9bf86', '#94773f'], [/red|burgundy/i, '#6d1a22', '#22060a'], [/brown/i, '#5c3b25', '#1d110a'], [/pink|salmon/i, '#d99c86', '#9c6350']];
/** A dial for a watch with no picture yet: right colour if it's known, the maker's name, plain markers. */
function dialTexture(w) {
  const [, hi, lo] = DIALS.find(([re]) => re.test(w.dial || '')) || [0, '#2b2e33', '#08090a'];
  const light = /^#[c-f]/.test(hi);
  return drawn(512, 512, (g, S) => {
    const c = S / 2, r = g.createRadialGradient(c, c * 0.8, 10, c, c, c);
    r.addColorStop(0, hi); r.addColorStop(1, lo);
    g.fillStyle = r; g.fillRect(0, 0, S, S);
    // Sunburst brushing.
    for (let i = 0; i < 360; i += 1.5) { g.strokeStyle = `rgba(255,255,255,${Math.random() * 0.05})`; g.beginPath(); g.moveTo(c, c); g.lineTo(c + Math.cos(i * Math.PI / 180) * c, c + Math.sin(i * Math.PI / 180) * c); g.stroke(); }
    const ink = light ? '#17181a' : '#f2f3f5';
    for (let i = 0; i < 60; i++) {
      const a = i * Math.PI / 30, h = i % 5 === 0;
      g.save(); g.translate(c, c); g.rotate(a);
      if (h) { const m = g.createLinearGradient(-8, 0, 8, 0); m.addColorStop(0, '#8f9399'); m.addColorStop(0.45, '#ffffff'); m.addColorStop(1, '#6d7177'); g.fillStyle = m; const wide = i === 0 ? 20 : 11; g.shadowColor = 'rgba(0,0,0,.6)'; g.shadowBlur = 5; g.shadowOffsetY = 2; g.fillRect(-wide / 2, -c * 0.86, wide, c * (i % 15 ? 0.16 : 0.22)); }
      else { g.fillStyle = ink; g.globalAlpha = 0.6; g.fillRect(-1, -c * 0.9, 2, c * 0.045); }
      g.restore();
    }
    g.fillStyle = ink; g.textAlign = 'center';
    const brand = (w.brand || w.name || '').toUpperCase();
    if (brand) { fit(g, brand, S * 0.42, 34, 600); g.fillText(brand, c, c * 0.66); }
    g.globalAlpha = 0.65; g.font = `500 15px ${FONT}`;
    g.fillText({ automatic: 'AUTOMATIC', manual: 'HAND WOUND', quartz: 'QUARTZ', solar: 'SOLAR' }[w.movement] || '', c, c * 1.42);
  });
}

function plateTexture(w) {
  return drawn(640, 160, (g, W, H) => {
    const m = g.createLinearGradient(0, 0, 0, H); m.addColorStop(0, '#e6e8eb'); m.addColorStop(0.5, '#b4b8be'); m.addColorStop(1, '#d7dadd');
    g.fillStyle = m; g.fillRect(0, 0, W, H);
    for (let y = 0; y < H; y++) { g.fillStyle = `rgba(${Math.random() > 0.5 ? '255,255,255' : '0,0,0'},${Math.random() * 0.05})`; g.fillRect(0, y, W, 1); }
    g.fillStyle = '#141517'; g.textAlign = 'center';
    const brand = (w.brand || '').toUpperCase(), model = w.model || w.nickname || (brand ? '' : w.name) || '';
    if (brand && model) { fit(g, brand, W - 50, 42, 700); g.fillText(brand, W / 2, 56); fit(g, model, W - 36, 66, 650); g.fillText(model, W / 2, 126); }
    else { fit(g, brand || model, W - 40, 72, 650); g.fillText(brand || model, W / 2, 106); }
  });
}

/* ---------- Shapes ---------- */
/** A plump cushion: a ball pushed towards a rounded box. */
function cushionShape(w, h, d) {
  const g = new T.SphereGeometry(1, 40, 28), p = g.attributes.position;
  const push = (v, n) => Math.sign(v) * Math.abs(v) ** n;
  for (let i = 0; i < p.count; i++) p.setXYZ(i, push(p.getX(i), 0.5) * w / 2, push(p.getY(i), 0.62) * h / 2, push(p.getZ(i), 0.55) * d / 2);
  g.computeVertexNormals();
  return g;
}
/** A band that goes over the cushion and down both ends, slightly narrower towards the ends, with rounded edges. */
function bandShape(width, ry, rz, thick) {
  const N = 64, across = [[-0.5, 0], [-0.47, 0.75], [-0.4, 1], [0.4, 1], [0.47, 0.75], [0.5, 0]];
  const pos = [], uv = [], idx = [];
  for (let i = 0; i <= N; i++) {
    const a = (i / N - 0.5) * Math.PI * 1.36, q = (v, n) => Math.sign(v) * Math.abs(v) ** n, s = q(Math.sin(a), 0.6), c = q(Math.cos(a), 0.5), w = width * (1 - 0.2 * Math.abs(i / N - 0.5) * 2);
    across.forEach(([x, t], j) => { pos.push(x * w, c * (ry + t * thick), s * (rz + t * thick)); uv.push(j / (across.length - 1), i / N); });
  }
  const M = across.length;
  for (let i = 0; i < N; i++) for (let j = 0; j < M - 1; j++) { const a = i * M + j, b = a + M; idx.push(a, b, a + 1, b, b + 1, a + 1); }
  const g = new T.BufferGeometry();
  g.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new T.Float32BufferAttribute(uv, 2)); g.setIndex(idx);
  g.computeVertexNormals();
  return g;
}
function roundedRect(w, h, r) {
  const s = new T.Shape(), x = -w / 2, y = -h / 2;
  s.moveTo(x + r, y); s.lineTo(x + w - r, y); s.quadraticCurveTo(x + w, y, x + w, y + r); s.lineTo(x + w, y + h - r); s.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  s.lineTo(x + r, y + h); s.quadraticCurveTo(x, y + h, x, y + h - r); s.lineTo(x, y + r); s.quadraticCurveTo(x, y, x + r, y);
  return s;
}
/** A picture lying flat in the middle, with its two ends curving down over the cushion like a strap. */
function draped(w, h) {
  const g = new T.PlaneGeometry(w, h, 1, 60).rotateX(-Math.PI / 2), p = g.attributes.position, flat = 0.3, R = 0.24;
  for (let i = 0; i < p.count; i++) {
    const z = p.getZ(i), over = Math.abs(z) - flat;
    if (over <= 0) continue;
    const a = Math.min(over / R, 1.45), rest = over - a * R;
    p.setZ(i, Math.sign(z) * (flat + Math.sin(a) * R + rest * Math.cos(a))); p.setY(i, -(1 - Math.cos(a)) * R - rest * Math.sin(a));
  }
  g.computeVertexNormals();
  return g;
}
/** A flat rounded plate whose picture fills it edge to edge. */
function facePlate(w, h, r) {
  const g = new T.ShapeGeometry(roundedRect(w, h, r), 10), p = g.attributes.position, uv = g.attributes.uv;
  for (let i = 0; i < p.count; i++) uv.setXY(i, p.getX(i) / w + 0.5, p.getY(i) / h + 0.5);
  return g;
}

/** Studio lighting for the reflections: big soft panels in a black room. */
function studio(renderer) {
  const s = new T.Scene(), room = new T.Mesh(new T.BoxGeometry(20, 20, 20), new T.MeshBasicMaterial({ color: 0x050607, side: T.BackSide }));
  s.add(room);
  const panel = (w, h, x, y, z, v, tint = 0xffffff) => { const m = new T.Mesh(new T.PlaneGeometry(w, h), new T.MeshBasicMaterial({ color: new T.Color(tint).multiplyScalar(v), side: T.DoubleSide })); m.position.set(x, y, z); m.lookAt(0, 0, 0); s.add(m); };
  panel(7, 2.2, 0, 7, -7, 7); panel(2, 8, -8, 3, 1, 6, 0xdfeaff); panel(1.2, 8, 8, 4, -2, 5, 0xffeede); panel(8, 0.7, 0, 5, 8, 4); panel(3, 3, 5, 8, 4, 3);
  const pm = new T.PMREMGenerator(renderer), rt = pm.fromScene(s, 0.03);
  pm.dispose(); s.traverse((o) => { o.geometry?.dispose(); o.material?.dispose(); });
  return rt;
}

/* ---------- The screen ---------- */
let current = null;
export const close3d = () => current?.close();

export async function openBox3d({ still = false } = {}) {
  if (current || isLocked()) return;
  const calm = still || matchMedia('(prefers-reduced-motion: reduce)').matches;
  const canvas = el('canvas', { class: 'b3-canvas', 'aria-hidden': 'true' });
  const sheet = el('div', { class: 'b3-sheet', 'aria-live': 'polite' });
  const dots = el('div', { class: 'b3-dots', 'aria-hidden': 'true' });
  const hint = el('div', { class: 'b3-hint' }, 'Tap a watch to lift it out');
  const spoken = el('div', { class: 'b3-spoken' });
  const backBtn = el('button', { type: 'button', class: 'btn sm b3-back', onclick: () => (lifted ? putBack() : close()) }, '‹ Back');
  const root = el('div', { class: 'b3', role: 'dialog', 'aria-label': 'Your Watch Box in 3D', tabindex: '-1' }, canvas, el('div', { class: 'b3-bar' }, backBtn, el('div', { class: 'b3-title' }, 'Watch Box')), hint, dots, sheet, spoken);
  document.body.append(root);

  let renderer;
  try { renderer = new T.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' }); }
  catch (e) { root.remove(); throw new Error('This device can’t show the 3D box.'); }
  renderer.outputColorSpace = T.SRGBColorSpace;
  renderer.toneMapping = T.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;
  renderer.shadowMap.enabled = true; renderer.shadowMap.type = T.PCFShadowMap;
  const scene = new T.Scene(), env = studio(renderer);
  scene.environment = env.texture; scene.environmentIntensity = 1;
  const camera = new T.PerspectiveCamera(32, 1, 0.1, 60);

  const key = new T.SpotLight(0xfff4e6, 95, 22, 0.62, 0.85, 2);
  key.position.set(-2.2, 6.6, 2.4); key.castShadow = true; key.shadow.mapSize.set(2048, 2048); key.shadow.bias = -0.0006; key.shadow.normalBias = 0.02; key.shadow.radius = 7;
  key.shadow.camera.near = 2; key.shadow.camera.far = 14;
  const rim = new T.DirectionalLight(0xbcd4ff, 0.9); rim.position.set(4, 3, -5);
  scene.add(key, key.target, rim, new T.AmbientLight(0xeef2ff, 0.28));

  /* Materials */
  const leather = grain(256, 120), suede = grain(256, 90); leather.repeat.set(2, 7); suede.repeat.set(3, 3);
  const M = {
    lacquer: new T.MeshPhysicalMaterial({ color: 0x07080a, roughness: 0.42, clearcoat: 1, clearcoatRoughness: 0.05 }),
    steel: new T.MeshStandardMaterial({ color: 0xd9dce0, metalness: 1, roughness: 0.2 }),
    brushed: new T.MeshStandardMaterial({ color: 0xb9bdc3, metalness: 1, roughness: 0.42 }),
    gold: new T.MeshStandardMaterial({ color: 0xe3b96a, metalness: 1, roughness: 0.22 }),
    dark: new T.MeshStandardMaterial({ color: 0x2a2c30, metalness: 0.9, roughness: 0.38 }),
    lining: new T.MeshPhysicalMaterial({ color: 0x2b2e33, roughness: 1, sheen: 1, sheenRoughness: 0.5, sheenColor: new T.Color(0x4b515b), bumpMap: suede, bumpScale: 0.6 }),
    cushion: new T.MeshPhysicalMaterial({ color: 0x3a3e44, roughness: 0.95, sheen: 1, sheenRoughness: 0.4, sheenColor: new T.Color(0x7d8590), bumpMap: suede, bumpScale: 0.8 }),
    links: new T.MeshStandardMaterial({ color: 0xc4c8ce, metalness: 1, roughness: 0.3, side: T.DoubleSide }),
    rubber: new T.MeshStandardMaterial({ color: 0x111214, roughness: 0.75, side: T.DoubleSide }),
    glass: new T.MeshPhysicalMaterial({ color: 0x000000, roughness: 0.02, metalness: 0, envMapIntensity: 0.22, transparent: true, blending: T.AdditiveBlending, depthWrite: false }),
    hand: new T.MeshStandardMaterial({ color: 0xf2f4f6, metalness: 0.9, roughness: 0.25 }),
    seconds: new T.MeshStandardMaterial({ color: 0xe0442e, roughness: 0.4 }),
  };
  const hide = (colour, thread) => {
    const m = new T.MeshPhysicalMaterial({ color: 0xffffff, roughness: 0.6, bumpMap: leather, bumpScale: 1.4, clearcoat: 0.2, clearcoatRoughness: 0.45, side: T.DoubleSide });
    m.map = drawn(256, 1024, (g, W, H) => { g.fillStyle = colour; g.fillRect(0, 0, W, H); const e = g.createLinearGradient(0, 0, W, 0); e.addColorStop(0, 'rgba(0,0,0,.55)'); e.addColorStop(0.2, 'rgba(255,255,255,.06)'); e.addColorStop(0.8, 'rgba(255,255,255,.06)'); e.addColorStop(1, 'rgba(0,0,0,.55)'); g.fillStyle = e; g.fillRect(0, 0, W, H); g.strokeStyle = thread; g.lineWidth = 5; g.setLineDash([15, 9]); for (const x of [W * 0.27, W * 0.73]) { g.beginPath(); g.moveTo(x, 0); g.lineTo(x, H); g.stroke(); } });
    return m;
  };
  const HIDES = [[/tan|honey|cognac|beige|sand/i, '#8a5a33', '#d9bd95'], [/brown|chestnut|mocha/i, '#4d2e1c', '#c39f78'], [/blue|navy/i, '#1b2c4d', '#8fa3c4'], [/green|olive|khaki/i, '#3a412b', '#a9ad8c'], [/grey|gray/i, '#565a60', '#b9bdc2'], [/red|burgundy/i, '#541c20', '#c08a8a'], [/./, '#201e1d', '#8f8a84']];
  const hides = {};
  const leatherFor = (strap) => { const [, c, t] = HIDES.find(([re]) => re.test(strap || 'x')); return (hides[c] ||= hide(c, t)); };
  M.links.bumpMap = drawn(128, 512, (g, W, H) => {
    g.fillStyle = '#fff'; g.fillRect(0, 0, W, H); g.fillStyle = '#000';
    for (let y = 0; y < H; y += 18) g.fillRect(0, y, W, 3);
    g.fillRect(W * 0.3, 0, 4, H); g.fillRect(W * 0.68, 0, 4, H);
  });
  M.links.bumpMap.colorSpace = ''; M.links.bumpScale = 3;
  const G = {
    cushion: cushionShape(0.8, 0.5, 0.86), band: bandShape(0.315, 0.256, 0.44, 0.03),
    round: new T.LatheGeometry([[0, 0], [0.27, 0], [0.315, 0.025], [0.325, 0.06], [0.318, 0.088], [0.3, 0.104], [0.288, 0.108], [0.284, 0.1]].map(([x, y]) => new T.Vector2(x, y)), 96),
    glass: new T.SphereGeometry(0.62, 48, 12, 0, Math.PI * 2, 0, 0.476),
    lug: lugShape(), crown: new T.CylinderGeometry(0.03, 0.03, 0.045, 24), disc: new T.CircleGeometry(0.284, 72),
  };
  G.glass.scale(1, 0.32, 1); G.glass.translate(0, -0.62 * Math.cos(0.476) * 0.32, 0);
  /** A lug: wide where it leaves the case, narrower and turned down at the tip. */
  function lugShape() {
    const g = new RoundedBox(0.07, 0.066, 0.19, 0.024), p = g.attributes.position;
    for (let i = 0; i < p.count; i++) { const k = clamp((p.getZ(i) + 0.095) / 0.19, 0, 1); p.setX(i, p.getX(i) * (1.1 - 0.42 * k)); p.setY(i, p.getY(i) * (1 - 0.35 * k) - 0.055 * k * k); }
    g.computeVertexNormals();
    return g;
  }
  function RoundedBox(w, h, d, r, s = 4) { return new T.RoundedBoxGeometry(w, h, d, s, r); }

  // Darkens everything behind a watch that's been lifted out.
  const veil = new T.Mesh(new T.PlaneGeometry(40, 40), new T.MeshBasicMaterial({ color: 0x050607, transparent: true, opacity: 0, depthWrite: false }));
  veil.renderOrder = -1; camera.add(veil); scene.add(camera);

  const mesh = (geo, mat, x = 0, y = 0, z = 0, shadows = true) => { const m = new T.Mesh(geo, mat); m.position.set(x, y, z); m.castShadow = shadows; m.receiveShadow = shadows; return m; };

  /* ---------- One watch on its cushion ---------- */
  function holder(w) {
    const g = new T.Group();
    g.add(mesh(G.cushion, M.cushion));
    if (!w) return g;
    const strap = `${w.strap || ''}`, metal = /gold/i.test(w.caseMaterial || '') ? M.gold : /black|dlc|pvd|ceramic|carbon|resin/i.test(w.caseMaterial || '') ? M.dark : M.steel;
    const band = /rubber|resin|silicon|fkm/i.test(strap) ? M.rubber : /bracelet|steel|oyster|jubilee|president|titanium|metal|links/i.test(strap) ? M.links : leatherFor(strap);
    const stand = [mesh(G.band, band)]; g.add(stand[0]);      // our own strap, lugs and crown; hidden when the photo has the real ones
    const head = new T.Group(); head.position.y = 0.262; g.add(head); g.userData.head = head;
    for (const x of [-0.185, 0.185]) for (const z of [-1, 1]) { const l = mesh(G.lug, metal, x, 0.052, z * 0.285); if (z < 0) l.rotation.y = Math.PI; head.add(l); stand.push(l); }
    const crown = mesh(G.crown, metal, 0.342, 0.055, 0); crown.rotation.z = Math.PI / 2; head.add(crown); stand.push(crown);
    dress(w, head, metal, stand);
    return g;
  }
  /** The part you look at: the person's own picture if there is one, otherwise a drawn dial with moving hands. */
  function dress(w, head, metal, stand) {
    const dial = new T.Group(); head.add(dial);
    const flat = (geo, mat, y) => { const m = mesh(geo, mat, 0, y, 0, false); m.rotation.x = -Math.PI / 2; m.receiveShadow = true; dial.add(m); return m; };
    const plain = () => {
      dial.add(mesh(G.round, metal));
      flat(G.disc, new T.MeshStandardMaterial({ map: dialTexture(w), roughness: 0.62, metalness: 0.1 }), 0.092);
      const hand = (len, wide, mat, y) => { const p = new T.Group(); p.position.y = y; const m = mesh(new RoundedBox(wide, 0.004, len, 0.0018, 2), mat, 0, 0, -len * 0.38); p.add(m); dial.add(p); return p; };
      dial.userData.hands = [hand(0.15, 0.019, M.hand, 0.098), hand(0.225, 0.014, M.hand, 0.102), hand(0.25, 0.005, M.seconds, 0.106)];
      dial.add(mesh(new T.CylinderGeometry(0.012, 0.012, 0.016, 20), M.brushed, 0, 0.103, 0));
      dial.add(mesh(G.glass, M.glass, 0, 0.104, 0, false));
      clocks.push(dial);
    };
    const ids = [[w.face, w.faceShape || 'circle'], [w.photos?.[0], 'circle']].filter(([id]) => id);
    (async () => {
      for (const [id, shape] of ids) {
        const u = await photoUrl(id, 'full').catch(() => null);
        if (!u) continue;
        const img = new Image(); img.src = u;
        try { await img.decode(); } catch (e) { continue; }
        if (done) return;
        const cut = shape === 'cutout', tall = shape === 'rect' || cut;
        // Fill the shape without stretching: crop the longer side.
        const want = tall ? (cut ? img.naturalWidth / img.naturalHeight : 0.75) : 1, S = 768;
        const map = drawn(Math.round(want >= 1 ? S : S * want), Math.round(want >= 1 ? S / want : S), (g, W, H) => { const k = Math.max(W / img.naturalWidth, H / img.naturalHeight); g.drawImage(img, (W - img.naturalWidth * k) / 2, (H - img.naturalHeight * k) / 2, img.naturalWidth * k, img.naturalHeight * k); });
        const mat = new T.MeshStandardMaterial({ map, roughness: 0.5, metalness: 0, transparent: cut, alphaTest: cut ? 0.3 : 0, emissive: 0xffffff, emissiveMap: map, emissiveIntensity: 0.2 });
        if (shape === 'circle') { dial.add(mesh(G.round, metal)); flat(new T.CircleGeometry(0.302, 72), mat, 0.109); dial.add(mesh(G.glass, M.glass, 0, 0.111, 0, false)); }
        else if (cut) {
          // A whole watch cut out of its photo: laid over the cushion, with layers underneath so its edge has some depth.
          for (const m of stand) m.visible = false;
          const wide = Math.min(0.74, 1.15 * want), geo = draped(wide, wide / want), side = new T.MeshStandardMaterial({ map, color: 0x6d7076, metalness: 0.5, roughness: 0.4, alphaTest: 0.5 });
          for (let i = 0; i < 30; i++) dial.add(mesh(geo, side, 0, i * 0.0026, 0, i === 0));
          dial.add(mesh(geo, mat, 0, 0.079, 0));
        }
        else {
          const h = tall ? 0.72 : 0.6, w2 = tall ? 0.54 : 0.6, r = tall ? 0.09 : 0.08;
          dial.add(mesh(new RoundedBox(w2 + 0.045, 0.1, h + 0.045, 0.035), metal, 0, 0.055, 0));
          flat(facePlate(w2, h, r), mat, 0.107);
          flat(facePlate(w2, h, r), M.glass, 0.11);
        }
        dirty = 3;
        return;
      }
      if (!done) { plain(); dirty = 3; }
    })();
  }

  /* ---------- The box ---------- */
  const box = new T.Group(); scene.add(box);
  let watches = ownedWatches(), cols = 2, rows = 3, page = 0, holders = [], clocks = [], lid, W = 0, D = 0;
  const perPage = () => cols * rows, pages = () => Math.max(1, Math.ceil(watches.length / perPage()));
  const spot = (i) => [((i % cols) - (cols - 1) / 2) * CELL_W, 0.3, (Math.floor(i / cols) - (rows - 1) / 2) * CELL_D - 0.07];
  const tray = new T.Group();

  function buildBox() {
    box.clear(); box.add(tray);
    W = cols * CELL_W + 0.16; D = rows * CELL_D + 0.16;
    const oW = W + WALL * 2, oD = D + WALL * 2;
    box.add(mesh(new RoundedBox(oW, 0.14, oD, 0.05), M.lacquer, 0, -0.03, 0));
    for (const s of [-1, 1]) {
      box.add(mesh(new RoundedBox(WALL, DEPTH, oD, 0.045), M.lacquer, s * (W + WALL) / 2, DEPTH / 2, 0));
      box.add(mesh(new RoundedBox(oW, DEPTH, WALL, 0.045), M.lacquer, 0, DEPTH / 2, s * (D + WALL) / 2));
      // Steel inlay along the rim.
      box.add(mesh(new T.BoxGeometry(0.02, 0.008, oD - 0.1), M.steel, s * (W + WALL) / 2, DEPTH + 0.001, 0), mesh(new T.BoxGeometry(oW - 0.1, 0.008, 0.02), M.steel, 0, DEPTH + 0.001, s * (D + WALL) / 2));
      box.add(mesh(new T.CylinderGeometry(0.035, 0.035, 0.34, 24).rotateZ(Math.PI / 2), M.brushed, s * oW * 0.3, DEPTH + 0.005, -oD / 2 - 0.005));
    }
    const floor = mesh(new T.PlaneGeometry(W, D), M.lining, 0, 0.045, 0); floor.rotation.x = -Math.PI / 2; box.add(floor);
    for (let c = 1; c < cols; c++) box.add(mesh(new RoundedBox(0.045, 0.34, D, 0.02), M.lining, (c - cols / 2) * CELL_W, 0.2, 0));
    for (let r = 1; r < rows; r++) box.add(mesh(new RoundedBox(W, 0.34, 0.045, 0.02), M.lining, 0, 0.2, (r - rows / 2) * CELL_D));
    const clasp = mesh(new RoundedBox(0.4, 0.17, 0.05, 0.02), M.steel, 0, DEPTH - 0.13, oD / 2 + 0.015); box.add(clasp);
    // The lid turns about the hinges at the back.
    lid = new T.Group(); lid.position.set(0, DEPTH + 0.01, -oD / 2);
    lid.add(mesh(new RoundedBox(oW, 0.17, oD, 0.055), M.lacquer, 0, 0.09, oD / 2));
    const under = mesh(new T.PlaneGeometry(W - 0.06, D - 0.06), M.lining, 0, 0.003, oD / 2); under.rotation.x = Math.PI / 2; lid.add(under);
    const words = drawn(1024, 200, (g, w, h) => { g.fillStyle = '#fff'; g.textAlign = 'center'; g.letterSpacing = '26px'; g.font = `500 92px ${FONT}`; g.fillText('WATCH BOX', w / 2 + 13, h * 0.66); });
    const inlay = new T.MeshStandardMaterial({ color: 0xe8ebee, metalness: 1, roughness: 0.25, alphaMap: words, transparent: true });
    const top = mesh(new T.PlaneGeometry(1.5, 0.29), inlay, 0, 0.177, oD * 0.5, false); top.rotation.x = -Math.PI / 2; lid.add(top);
    const inside = mesh(new T.PlaneGeometry(1.15, 0.225), inlay, 0, -0.004, 0.42, false); inside.rotation.x = Math.PI / 2; lid.add(inside);
    const ring = (w, d, y) => { for (const s of [-1, 1]) lid.add(mesh(new T.BoxGeometry(0.014, 0.004, d), M.steel, s * w / 2, y, oD / 2, false), mesh(new T.BoxGeometry(w, 0.004, 0.014), M.steel, 0, y, oD / 2 + s * d / 2, false)); };
    ring(oW - 0.36, oD - 0.36, 0.176);
    box.add(lid);
    // The table: black glass that fades into the dark.
    const fade = drawn(256, 256, (g, s) => { const r = g.createRadialGradient(s / 2, s / 2, s * 0.12, s / 2, s / 2, s / 2); r.addColorStop(0, '#fff'); r.addColorStop(1, '#000'); g.fillStyle = r; g.fillRect(0, 0, s, s); });
    fade.colorSpace = '';
    const table = mesh(new T.PlaneGeometry(16, 16), new T.MeshStandardMaterial({ color: 0x07080a, roughness: 0.5, metalness: 0, envMapIntensity: 0.35, alphaMap: fade, transparent: true }), 0, -0.1, 0); table.rotation.x = -Math.PI / 2; table.castShadow = false; box.add(table);
  }

  function fillTray(first = false) {
    for (const h of holders) { tray.remove(h.g, h.plate); }
    holders = []; clocks = [];
    for (let i = 0; i < perPage(); i++) {
      const w = watches[page * perPage() + i] || null, [x, y, z] = spot(i), g = holder(w);
      const h = { g, w, home: new T.Vector3(x, y, z), i, up: first ? 1 : 0, lift: 0, plate: null };
      g.position.copy(h.home); g.traverse((o) => { o.userData.holder = h; });
      h.plate = new T.Group();
      if (w) {
        const p = mesh(new T.PlaneGeometry(0.84, 0.21), new T.MeshStandardMaterial({ map: plateTexture(w), metalness: 0.15, roughness: 0.6, color: 0xdfe1e4 }), 0, 0, 0, false);
        p.rotation.x = -0.95; h.plate.add(p); h.plate.position.set(x, 0.33, z + CELL_D / 2 - 0.06); p.userData.holder = h;
      }
      tray.add(g, h.plate); holders.push(h);
    }
    dots.replaceChildren(...(pages() > 1 ? Array.from({ length: pages() }, (_, i) => el('i', { class: i === page ? 'on' : '' })) : []));
    spoken.replaceChildren(...holders.filter((h) => h.w).map((h) => el('button', { type: 'button', onclick: () => lift(h) }, `Lift out ${h.w.name}`)));
    dirty = 3;
  }

  /* ---------- Lifting a watch out ---------- */
  let lifted = null, spin = { x: 0, y: 0, vx: 0, vy: 0 };
  const facts = (w) => {
    const p = wearPastYear(w.id), s = stopsAt(w), on = store.get().wear.some((e) => e.watchId === w.id && !e.off);
    return [on ? ['On your wrist', 'now'] : null, [String(p.days), p.days === 1 ? 'day worn, past year' : 'days worn, past year'],
      s ? (s > Date.now() ? [fmtDuration(s - Date.now()), 'until it stops'] : ['Stopped', 'probably']) : null,
      w.reference ? [w.reference, 'reference'] : null, w.caseSize ? [`${w.caseSize} mm`, 'case'] : null, w.year ? [String(w.year), 'made'] : null].filter(Boolean).slice(0, 4);
  };
  function lift(h) {
    if (!h?.w || h === lifted) return;
    tapFeel(); if (!lifted) spin = { x: 0, y: calm ? 0 : -TURN, vx: 0, vy: 0 }; else spin = { x: 0, y: -0.7, vx: 0, vy: 0 };
    lifted = h;
    root.classList.add('lifted');
    const w = h.w;
    sheet.replaceChildren(
      el('div', { class: 'b3-brand' }, w.brand || 'Your watch'), el('div', { class: 'b3-name' }, w.model || w.name),
      el('div', { class: 'b3-facts' }, facts(w).map(([a, b]) => el('div', {}, el('b', {}, a), el('span', {}, b)))),
      el('div', { class: 'b3-btns' },
        el('button', { type: 'button', class: 'icon-btn', 'aria-label': 'Previous watch', onclick: () => step(-1) }, '‹'),
        el('button', { type: 'button', class: 'btn primary', onclick: () => { close(); location.hash = `collection/${w.id}`; } }, 'Open this watch'),
        el('button', { type: 'button', class: 'icon-btn', 'aria-label': 'Next watch', onclick: () => step(1) }, '›')));
  }
  function putBack() { if (!lifted) return; tapFeel(); lifted = null; root.classList.remove('lifted'); }
  function step(n) {
    if (!lifted || watches.length < 2) return;
    const at = (watches.indexOf(lifted.w) + n + watches.length) % watches.length;
    if (Math.floor(at / perPage()) !== page) { page = Math.floor(at / perPage()); lifted = null; fillTray(); }
    lift(holders[at % perPage()]);
  }
  function turn(n) {
    const to = clamp(page + n, 0, pages() - 1);
    if (to === page) return;
    page = to; tapFeel(); fillTray();
  }

  /* ---------- Touch and tilt ---------- */
  let look = { x: 0, y: 0 }, drag = { x: 0, y: 0 }, tilt = { x: 0, y: 0 }, base = null, down = null;
  const ray = new T.Raycaster(), at = new T.Vector2();
  canvas.addEventListener('pointerdown', (e) => { canvas.setPointerCapture(e.pointerId); down = { x: e.clientX, y: e.clientY, px: e.clientX, py: e.clientY, moved: false }; });
  canvas.addEventListener('pointermove', (e) => {
    if (!down) return;
    const dx = e.clientX - down.px, dy = e.clientY - down.py; down.px = e.clientX; down.py = e.clientY;
    if (Math.hypot(e.clientX - down.x, e.clientY - down.y) > 8) down.moved = true;
    if (!down.moved) return;
    if (lifted) { spin.y = clamp(spin.y + dx * 0.009, -TURN, TURN); spin.x = clamp(spin.x + dy * 0.007, -TURN, TURN); spin.vy = dx * 0.011; }
    else { drag.x = clamp(drag.x + dx * 0.004, -0.75, 0.75); drag.y = clamp(drag.y + dy * 0.003, -0.28, 0.3); }
  });
  const release = (e) => {
    const d = down; down = null;
    if (!d) return;
    if (!d.moved) {
      if (opening < 1) { opening = 1; return; }
      const r = canvas.getBoundingClientRect(); at.set(((e.clientX - r.left) / r.width) * 2 - 1, -((e.clientY - r.top) / r.height) * 2 + 1);
      ray.setFromCamera(at, camera);
      const hit = ray.intersectObjects(tray.children, true).find((x) => x.object.userData.holder?.w || x.object.parent?.userData.holder?.w);
      const h = hit?.object.userData.holder;
      if (lifted) { if (h !== lifted) putBack(); } else if (h) lift(h);
    } else if (!lifted) {
      const dx = e.clientX - d.x;
      if (Math.abs(dx) > 90 && Math.abs(dx) > 2 * Math.abs(e.clientY - d.y) && pages() > 1) { turn(dx < 0 ? 1 : -1); }
    }
  };
  canvas.addEventListener('pointerup', release); canvas.addEventListener('pointercancel', () => { down = null; });
  const onTilt = (e) => {
    if (e.gamma == null) return;
    base ??= { b: e.beta, g: e.gamma };
    base.b += (e.beta - base.b) * 0.004; base.g += (e.gamma - base.g) * 0.004;      // however it's held becomes "level"
    const swap = innerWidth > innerHeight;
    const g = clamp((e.gamma - base.g) / 28, -1, 1), b = clamp((e.beta - base.b) / 28, -1, 1);
    tilt = swap ? { x: b, y: -g } : { x: g, y: b };
  };
  if (!calm) {
    const listen = () => addEventListener('deviceorientation', onTilt);
    if (window.DeviceOrientationEvent?.requestPermission) DeviceOrientationEvent.requestPermission().then((r) => { if (r === 'granted' && !done) listen(); }).catch(() => {});
    else if (window.DeviceOrientationEvent) listen();
  }

  /* ---------- Size ---------- */
  let dist = 9;
  function resize() {
    const w = root.clientWidth, h = root.clientHeight;
    if (!w || !h) return;
    const wide = w / h > 1.15, c = wide ? 3 : 2, r = wide ? 2 : 3;
    if (c !== cols || !lid) {
      const keep = lifted?.w || watches[page * perPage()]; cols = c; rows = r;
      page = Math.max(0, Math.floor(watches.indexOf(keep) / perPage())); lifted = null; root.classList.remove('lifted');
      buildBox(); fillTray(true);
    }
    renderer.setPixelRatio(Math.min(devicePixelRatio || 1, 2)); renderer.setSize(w, h, false);
    camera.aspect = w / h; camera.updateProjectionMatrix();
    const t = Math.tan((camera.fov * Math.PI) / 360);
    dist = Math.max((W + 0.75) / 2 / (t * camera.aspect), (D * 0.93 + 0.9) / 2 / t) + D * 0.32;
    dirty = 3;
  }

  /* ---------- Frames ---------- */
  let done = false, dirty = 3, opening = calm ? 1 : 0, raf = 0, last = 0, lidAt = calm ? 1 : 0, clunk = false;
  const q = new T.Quaternion(), qe = new T.Euler(), v = new T.Vector3(), toCam = new T.Quaternion(), flat = new T.Quaternion().setFromAxisAngle(new T.Vector3(1, 0, 0), Math.PI / 2);
  function frame(ms) {
    raf = requestAnimationFrame(frame);
    const dt = Math.min(0.05, (ms - (last || ms)) / 1000); last = ms;
    if (opening < 1) opening = Math.min(1, opening + dt / 2.6);
    lidAt = Math.max(lidAt, ease(clamp((opening - 0.22) / 0.68, 0, 1)));
    if (opening >= 0.22 && !clunk) { clunk = true; tapFeel(); }
    if (lid) lid.rotation.x = -lidAt * 1.78;
    const cam = ease(clamp(opening / 0.9, 0, 1));

    look.x = damp(look.x, drag.x + tilt.x * 0.3, 7, dt); look.y = damp(look.y, drag.y + tilt.y * 0.16, 7, dt);
    if (!down && !lifted) { drag.x = damp(drag.x, 0, 0.7, dt); drag.y = damp(drag.y, 0, 0.7, dt); }
    const pitch = (0.62 + (1.08 - 0.62) * cam) - look.y, yaw = (1 - cam) * -0.55 + look.x;
    const far = dist * (1 + (1 - cam) * (camera.aspect < 1 ? 0.5 : 0.2));
    camera.position.set(Math.sin(yaw) * Math.cos(pitch) * far, 0.25 + Math.sin(pitch) * far, Math.cos(yaw) * Math.cos(pitch) * far);
    camera.lookAt(0, 0.2, (1 - cam) * 0 - 0.12 * cam);
    camera.updateMatrixWorld();
    // The lamp drifts the other way, so highlights slide across the lacquer and glass.
    key.position.x = -2.2 - look.x * 5; key.position.z = 2.4 + look.y * 5;
    scene.environmentRotation.y = look.x * 0.9; scene.environmentRotation.x = look.y * 0.5;

    if (lifted && !down) { spin.y = clamp(spin.y + spin.vy, -TURN, TURN); spin.vy *= 0.94; if (Math.abs(spin.vy) < 0.002) { spin.y = damp(spin.y, (calm ? 0 : Math.sin(ms / 1900) * 0.16) + tilt.x * 0.4, 2.6, dt); spin.x = damp(spin.x, tilt.y * 0.3, 2.6, dt); } }
    const t = Math.tan((camera.fov * Math.PI) / 360), closeUp = Math.max(0.5 / (t * camera.aspect), 0.98 / t) + 0.2;
    for (const h of holders) {
      h.up = damp(h.up, 1, calm ? 60 : 5 - h.i * 0.45, dt);
      const was = h.lift; h.lift = damp(h.lift, h === lifted ? 1 : 0, calm ? 60 : 4.6, dt);
      if (Math.abs(was - h.lift) > 1e-4 || h.up < 0.999) dirty = 2;
      const k = ease(clamp(h.lift, 0, 1));
      v.set(0, 0.27, -closeUp).applyMatrix4(camera.matrixWorld);
      h.g.position.copy(h.home); h.g.position.y -= (1 - h.up) * 0.75;
      h.g.position.lerp(v, k); h.g.position.y += Math.sin(k * Math.PI) * 0.5;
      toCam.copy(camera.quaternion).multiply(q.setFromEuler(qe.set(spin.x, spin.y, 0))).multiply(flat);
      h.g.quaternion.identity().slerp(toCam, k);
      h.plate.scale.setScalar(clamp(h.up, 0.001, 1));
    }
    scene.environmentIntensity = 0.88; box.userData.dim = damp(box.userData.dim ?? 0, lifted ? 1 : 0, 5, dt);
    veil.position.z = -(closeUp + 0.75); veil.material.opacity = 0.74 * box.userData.dim; veil.visible = box.userData.dim > 0.01;

    const now = new Date(), s = now.getSeconds() + now.getMilliseconds() / 1000, m = now.getMinutes() + s / 60;
    for (const c of clocks) { const [hh, mm, ss] = c.userData.hands; hh.rotation.y = -((now.getHours() % 12) + m / 60) * Math.PI / 6; mm.rotation.y = -m * Math.PI / 30; ss.rotation.y = -Math.floor(s * 8) / 8 * Math.PI / 30; }
    renderer.shadowMap.autoUpdate = dirty > 0 || opening < 1 || Math.abs(look.x) + Math.abs(look.y) > 0.01 || !!lifted; if (dirty > 0) dirty--;
    renderer.render(scene, camera);
  }

  /* ---------- Coming and going ---------- */
  const onHide = () => { cancelAnimationFrame(raf); raf = 0; last = 0; if (document.visibilityState === 'visible' && !done) raf = requestAnimationFrame(frame); };
  const onKey = (e) => { if (e.key === 'Escape') (lifted ? putBack() : close()); if (e.key === 'ArrowRight') (lifted ? step(1) : turn(1)); if (e.key === 'ArrowLeft') (lifted ? step(-1) : turn(-1)); };
  const onHash = () => close();
  function close() {
    if (done) return;
    done = true; current = null;
    cancelAnimationFrame(raf);
    removeEventListener('resize', resize); removeEventListener('deviceorientation', onTilt); removeEventListener('keydown', onKey); removeEventListener('hashchange', onHash);
    document.removeEventListener('visibilitychange', onHide); watcher.disconnect();
    root.classList.add('closing');
    setTimeout(() => {
      root.remove();
      scene.traverse((o) => { o.geometry?.dispose(); for (const m of [o.material].flat().filter(Boolean)) { for (const x of Object.values(m)) if (x?.isTexture) x.dispose(); m.dispose(); } });
      env.dispose(); renderer.dispose(); renderer.forceContextLoss();
    }, 280);
  }
  const watcher = new ResizeObserver(resize); watcher.observe(root);
  addEventListener('keydown', onKey); addEventListener('hashchange', onHash); document.addEventListener('visibilitychange', onHide);
  current = { close };
  if (!watches.length) {
    hint.hidden = true;
    sheet.replaceChildren(el('div', { class: 'b3-name' }, 'Your box is empty'), el('div', { class: 'b3-btns' }, el('button', { type: 'button', class: 'btn primary', onclick: () => { close(); addWatch(); } }, 'Add your first watch')));
    root.classList.add('lifted');
  }
  resize();
  raf = requestAnimationFrame(frame);
  root.focus({ preventScroll: true });
  // For automatic checks only.
  return { lift: (i) => lift(holders[i]), putBack, step, turn, skip: () => { opening = 1; }, look: (x, y) => { drag = { x, y }; }, hold: (x, y) => { down = { moved: true }; spin = { x, y, vx: 0, vy: 0 }; }, state: () => ({ page, pages: pages(), lifted: lifted?.w?.name || null, calls: renderer.info.render.calls, triangles: renderer.info.render.triangles }) };
}
onLockChange(() => { if (isLocked()) close3d(); });
