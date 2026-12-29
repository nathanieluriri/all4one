// node photograph.js spec.json outDir [name,name] : drives the original controls like a hand would, with every clock stopped, and photographs them at chosen moments.
// Needs playwright, a Chrome (the agent's clips are H.264), ffmpeg, and the five libraries served side by side at BASE (http://127.0.0.1:8123).
// spec: { root, scale, cell, css, setup, shots: [{ name, sel, clip, pad, padx, pady, vw, vh, setup, times: [[t, "label"]], acts, film: { to, fps } }] }
// acts, in seconds: [t, "click" | "down" | "move", at] [t, "up"] [t, "key", "Enter"] [t, "type", "text", gap] [t, "js", "code"]
//   [t, "drag" | "glide", until, from, to] presses and moves, or only moves   [t, "arc" | "turn", until, centre, radius, from, sweep] the same round a circle, degrees clockwise from the right
// at: ">>> .btn" inside the control, "sel >>> .btn" anywhere, [x, y] as parts of the control's box, [x, y, dx, dy] with pixels added, "=js" that gives [x, y] on the page
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), { execFileSync } = require('child_process'), { createHash } = require('crypto');
const [specFile, outDir, only] = process.argv.slice(2), spec = JSON.parse(fs.readFileSync(specFile, 'utf8')), base = process.env.BASE || 'http://127.0.0.1:8123';
const shots = spec.shots.filter((s) => !only || only.split(',').includes(s.name)), out = path.resolve(outDir); fs.mkdirSync(out, { recursive: true });

// One clock for the page: frames, timers, CSS animations and video clips all follow it. It runs by itself until it is stopped.
function clock() {
  let now = 1000, ids = 1, free = true, frames = new Map(), seed = 7; const timers = new Map(), roots = new Set([document]), born = new WeakMap(), clips = new Map(), paper = new Set();
  const raf = window.requestAnimationFrame.bind(window), wait = window.setTimeout.bind(window), date = Date.now();
  performance.now = () => now; Date.now = () => date + now;
  Math.random = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
  window.requestAnimationFrame = (f) => { frames.set(ids, f); return ids++; }; window.cancelAnimationFrame = (i) => frames.delete(i);
  const timer = (every) => (f, ms = 0, ...a) => { ms = Math.max(1, +ms || 0); timers.set(ids, { at: now + ms, f, a, every: every && ms }); return ids++; };
  window.setTimeout = timer(false); window.setInterval = timer(true); window.clearTimeout = window.clearInterval = (i) => timers.delete(i);
  const attach = Element.prototype.attachShadow; Element.prototype.attachShadow = function (o) { const r = attach.call(this, o); roots.add(r); return r; };
  const context = HTMLCanvasElement.prototype.getContext; HTMLCanvasElement.prototype.getContext = function (k, ...a) { const g = context.call(this, k, ...a); if (k === '2d' && g) paper.add(g); return g; };
  const spot = (v) => { const c = clips.get(v); return !c ? 0 : c.from + (c.on ? (now - c.at) / 1000 * c.rate : 0); };
  HTMLMediaElement.prototype.play = function () { clips.set(this, { from: spot(this), at: now, rate: this.playbackRate, on: true }); return Promise.resolve(); };
  HTMLMediaElement.prototype.pause = function () { clips.set(this, { from: spot(this), at: now, rate: 1, on: false }); };
  const css = () => { for (const r of roots) for (const a of r.getAnimations()) {
    if (a.playState === 'finished') continue;
    if (!born.has(a)) { a.pause(); born.set(a, now); }
    const t = (now - born.get(a)) * a.playbackRate, end = a.effect.getComputedTiming().endTime; if (t >= end) a.finish(); else a.currentTime = t;
  } };
  const tick = (ms) => {
    const to = now + ms;
    for (;;) { let id = 0, t = null; for (const [i, x] of timers) if (x.at <= to && (!t || x.at < t.at)) { id = i; t = x; } if (!t) break; now = Math.max(now, t.at); if (t.every) t.at += t.every; else timers.delete(id); t.f(...t.a); }
    now = to; const due = frames; frames = new Map(); for (const f of due.values()) f(now); if (!free) css();
  };
  let last = 0; const loop = (t) => { if (!free) return; if (last) tick(Math.min(50, t - last)); last = t; raf(loop); }; raf(loop);
  const real = () => new Promise((r) => raf(() => raf(r)));
  window.CLOCK = {
    skip: false, css, stop() { free = false; css(); },
    async run(n) { for (let i = 0; i < n; i++) { this.skip = i < n - 1; tick(1000 / 60); for (let k = 0; k < 6; k++) await null; } this.skip = false; },
    async settle() {
      for (const v of clips.keys()) if (clips.get(v).on && v.duration) { const t = spot(v) % v.duration; if (Math.abs(v.currentTime - t) > 0.001) { const done = new Promise((r) => v.addEventListener('seeked', r, { once: true })); v.currentTime = t; await Promise.race([done, new Promise((r) => wait(r, 3000))]); } }
      for (const g of paper) if (g.canvas.isConnected && g.canvas.width) g.putImageData(g.getImageData(0, 0, 1, 1), 0, 0);   // a canvas that was only cleared can otherwise still show its last drawing
      await real();
    },
  };
}

const find = (sel) => `${JSON.stringify(sel)}.split(' >>> ').reduce((r, q, i) => (i ? r.shadowRoot : r).querySelector(q), document)`;
async function open(b, s, scale) {
  const p = await b.newPage({ viewport: { width: s.vw || spec.vw || 760, height: s.vh || spec.vh || 620 }, deviceScaleFactor: scale }), errs = [], sel = s.sel;
  p.on('pageerror', (e) => errs.push(String(e).slice(0, 200))); p.on('console', (m) => { if (m.type() === 'error' || /WebGL/.test(m.text())) errs.push(m.text().slice(0, 200)); });
  await p.addInitScript(clock); await p.goto(base + (s.url || `${spec.root}/${s.page || s.name}/index.html?embed=1`), { waitUntil: 'load' });
  await p.evaluate('document.fonts.ready'); await p.waitForFunction('[...document.querySelectorAll("*")].flatMap((e) => e.shadowRoot ? [...e.shadowRoot.querySelectorAll("video")] : []).every((v) => v.readyState > 1)', null, { polling: 100, timeout: 20000 });
  await p.waitForTimeout(s.wait || 900);
  const box = (q) => p.evaluate(`(() => { const b = ${find(q)}.getBoundingClientRect(); return { x: b.left, y: b.top, width: b.width, height: b.height }; })()`);
  await p.evaluate(`window.el = ${find(sel)}`);
  if (spec.css) await p.addStyleTag({ content: spec.css }); await p.evaluate(`el.scrollIntoView({ block: 'center' })`);
  for (const code of [spec.setup, s.setup]) if (code) await p.evaluate(code);
  await p.evaluate('CLOCK.stop()'); await p.evaluate('CLOCK.run(2)');
  const r = await box(s.clip || sel), pad = s.pad ?? spec.pad ?? 0, px = s.padx ?? pad, py = s.pady ?? pad, W = s.vw || spec.vw || 760, H = s.vh || spec.vh || 620, x = Math.max(0, r.x - px), y = Math.max(0, r.y - py);
  const clip = { x, y, width: Math.min(W, r.x + r.width + px) - x, height: Math.min(H, r.y + r.height + py) - y };
  const js = async (q) => p.evaluate(q.slice(1)), at = async (q) => {
    if (typeof q === 'string' && q[0] === '=') return js(q);
    if (typeof q === 'string') { const b = await box(q.startsWith('>>>') ? `${sel} ${q}` : q); return [b.x + b.width / 2, b.y + b.height / 2]; }
    const b = await box(sel); return [b.x + b.width * q[0] + (q[2] || 0), b.y + b.height * q[1] + (q[3] || 0)];
  };
  const todo = []; let n = 0; const add = (t, k, v) => todo.push({ t, k, v, n: n++ });
  for (const [t, k, ...a] of s.acts || []) if (k === 'type' && a[1]) [...a[0]].forEach((c, i) => add(t + i * a[1], k, c)); else if (k === 'click') { add(t, 'down', a[0]); add(t, 'up'); } else add(t, k, a.length > 1 ? a : a[0]);
  let frame = 0; const order = () => todo.sort((l, m) => l.t - m.t || l.n - m.n);
  order(); const step = async (t) => { const to = Math.round(t * 60); if (to > frame) { await p.evaluate(`CLOCK.run(${to - frame})`); frame = to; } };
  const path_ = async (t, k, v) => {   // a drag becomes one small move for every frame
    const press = k === 'drag' || k === 'arc'; let spotAt;
    if (k === 'drag' || k === 'glide') { const [until, from, to] = v, a = await at(from), c = await at(to); spotAt = (u) => [a[0] + (c[0] - a[0]) * u, a[1] + (c[1] - a[1]) * u]; }
    else { const [, mid, rad, from, sweep] = v, c = await at(mid), R = typeof rad === 'string' ? await js(rad) : rad < 2 ? (await box(sel)).width * rad : rad, a0 = typeof from === 'string' ? await js(from) : from; spotAt = (u) => { const a = (a0 + sweep * u) * Math.PI / 180; return [c[0] + Math.cos(a) * R, c[1] + Math.sin(a) * R]; }; }
    const frames = Math.max(1, Math.round((v[0] - t) * 60)); await p.mouse.move(...spotAt(0)); if (press) await p.mouse.down();
    for (let i = 1; i <= frames; i++) { const u = i / frames; add(t + i / 60, 'to', spotAt(u * u * (3 - 2 * u))); } order();
  };
  const goto = async (t) => {
    while (todo.length && todo[0].t <= t + 1e-6) {
      const { t: when, k, v } = todo.shift(); await step(when);
      if (k === 'down' || k === 'move') { await p.mouse.move(...await at(v)); if (k === 'down') await p.mouse.down(); } else if (k === 'to') await p.mouse.move(...v); else if (k === 'up') await p.mouse.up();
      else if (k === 'key') await p.keyboard.press(v); else if (k === 'type') await p.keyboard.type(v); else if (k === 'js') await p.evaluate(v); else await path_(when, k, v);
      await p.evaluate('CLOCK.css()');
    }
    await step(t); await p.evaluate('CLOCK.settle()');
  };
  return { p, errs, goto, snap: (file, o = {}) => p.screenshot({ path: file, clip, ...o }) };
}

const esc = (t) => String(t).replace(/&/g, '&amp;').replace(/</g, '&lt;');
async function sheet(b, file, rows, cell, wrap) {   // rows: [title, [[file, label]]]
  const bg = '#24242b', html = path.join(out, `.${path.basename(file)}.html`);
  fs.writeFileSync(html, `<meta charset="utf-8"><style>*{box-sizing:border-box}body{margin:0;padding:10px;width:max-content;background:${bg};color:#fff;font:600 15px/1.3 "DejaVu Sans",sans-serif}h2{margin:12px 0 4px;font-size:17px}.r{display:flex;gap:6px;${wrap ? `flex-wrap:wrap;width:${(cell + 6) * wrap}px` : ''}}figure{margin:0;width:${cell}px}img{display:block;width:100%}figcaption{padding:3px 2px 6px;font-size:12px;color:#cfd2dc}</style>`
    + rows.map(([t, list]) => `<h2>${esc(t)}</h2><div class="r">${list.map(([f, l]) => `<figure><img src="file://${f}"><figcaption>${esc(l)}</figcaption></figure>`).join('')}</div>`).join(''));
  const p = await b.newPage({ viewport: { width: 1200, height: 800 } }); await p.goto('file://' + html); await p.waitForFunction('[...document.images].every((i) => i.complete)');
  const [w, h] = await p.evaluate('[document.body.offsetWidth, document.body.offsetHeight]'); await p.setViewportSize({ width: w, height: h }); await p.screenshot({ path: file, type: 'jpeg', quality: 86 }); await p.close(); fs.unlinkSync(html);
}

(async () => {
  const args = ['--force-color-profile=srgb', '--mute-audio', '--disable-accelerated-2d-canvas', '--ignore-gpu-blocklist', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'];
  const b = await chromium.launch({ channel: process.env.CHANNEL || 'chrome', args }), rows = {}, films = {}, work = shots.flatMap((s) => (s.film ? [{ s, film: true }, { s }] : [{ s }])); let bad = 0;
  const lane = async () => { while (work.length) {
    const { s, film } = work.shift(), t0 = Date.now(), dir = path.join(out, s.name); fs.mkdirSync(dir, { recursive: true }); let o;
    try {
      const files = [], seen = new Set();
      if (!film) {
        o = await open(b, s, s.scale || spec.scale || 1);
        for (const m of s.times) { const [t, label] = Array.isArray(m) ? m : [m, '']; await o.goto(t); const f = path.join(dir, `${String(files.length + 1).padStart(2, '0')}-${t.toFixed(2)}s${label ? '-' + label.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/-$/, '') : ''}.png`); seen.add(createHash('md5').update(await o.snap(f)).digest('hex')); files.push([f, `${t.toFixed(2)} s  ${label}`]); }
        rows[s.name] = files; await sheet(b, path.join(dir, 'moments.jpg'), [[s.name, files]], 300, 6);
      } else {
        o = await open(b, s, s.film.scale || 1); const fps = s.film.fps || 20, n = Math.round(s.film.to * fps), tmp = path.join(dir, 'frames'); fs.mkdirSync(tmp, { recursive: true });
        for (let i = 0; i <= n; i++) { await o.goto(i / fps); const f = path.join(tmp, `${String(i).padStart(4, '0')}.png`); seen.add(createHash('md5').update(await o.snap(f)).digest('hex')); files.push([f, `${(i / fps).toFixed(2)} s`]); }
        execFileSync('ffmpeg', ['-v', 'error', '-y', '-framerate', String(fps), '-i', path.join(tmp, '%04d.png'), '-vf', 'pad=ceil(iw/2)*2:ceil(ih/2)*2', '-c:v', 'libvpx-vp9', '-crf', '30', '-b:v', '0', '-pix_fmt', 'yuv420p', path.join(dir, 'film.webm')]);
        const pick = Array.from({ length: 16 }, (_, i) => files[Math.round(i * n / 15)]); films[s.name] = pick; await sheet(b, path.join(dir, 'strip.jpg'), [[s.name, pick]], 300, 8);
      }
      console.log(s.name, film ? 'film' : 'moments', `${seen.size} different of ${files.length}`, ((Date.now() - t0) / 1000).toFixed(1) + 's', [...new Set(o.errs)].slice(0, 3).join(' | '));
    } catch (e) { bad++; console.log(s.name, film ? 'film' : 'moments', 'FAILED', String(e).slice(0, 400), o ? o.errs.slice(0, 2).join(' | ') : ''); }
    if (o) await o.p.close(); } };
  await Promise.all(Array.from({ length: spec.lanes || 4 }, lane));
  const inOrder = (m) => shots.filter((s) => m[s.name]).map((s) => [s.name, m[s.name]]), cell = spec.cell || 230;
  await sheet(b, path.join(out, 'sheet.jpg'), inOrder(rows), cell); if (Object.keys(films).length) await sheet(b, path.join(out, 'films.jpg'), inOrder(films), Math.min(cell, 220), 16);
  await b.close(); for (const s of shots) fs.rmSync(path.join(out, s.name, 'frames'), { recursive: true, force: true });
  process.exit(bad ? 1 : 0);
})();
