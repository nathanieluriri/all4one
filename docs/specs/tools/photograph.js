// node ref.js spec.json outDir : photographs each control at chosen moments with its clock stopped.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const [specFile, outDir] = process.argv.slice(2); const spec = JSON.parse(fs.readFileSync(specFile, 'utf8')); fs.mkdirSync(outDir, { recursive: true });
const GL = { SakugaFX: ['SakugaFX.paused=true', 'SakugaFX.advance(1/60)'], RubberHose: ['RubberHose.paused=true', 'RubberHose.advance(1/60)'], };
(async () => {
  const b = await chromium.launch({ args: ['--force-color-profile=srgb', '--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
  const work = [...spec.shots]; const base = spec.base || 'http://127.0.0.1:8123';
  const lane = async () => { while (work.length) { const s = work.shift(); const t0 = Date.now();
    const p = await b.newPage({ viewport: { width: s.vw || 760, height: s.vh || 620 }, deviceScaleFactor: 1 }); const errs = []; p.on('pageerror', (e) => errs.push(String(e).slice(0, 160)));
    try {
      if (s.init || spec.init) await p.addInitScript((spec.init || '') + ';' + (s.init || ''));
      await p.goto(base + s.url, { waitUntil: 'load' }); await p.waitForTimeout(s.wait || 500);
      const stop = s.stop || spec.stop, step = s.step || spec.step;
      if (spec.setup) await p.evaluate(spec.setup); if (s.setup) await p.evaluate(s.setup);
      if (stop) await p.evaluate(stop);
      const box = await p.evaluate((sel) => { const e = sel.split(' >>> ').reduce((r, q, i) => (i ? r.shadowRoot : r).querySelector(q), document); e.scrollIntoView({ block: 'center' }); const r = e.getBoundingClientRect(); return { x: r.left, y: r.top, width: r.width, height: r.height }; }, s.sel);
      const pad = s.pad ?? 90, px = s.padx ?? pad, clip = { x: Math.max(0, box.x - px), y: Math.max(0, box.y - pad) }; clip.width = Math.min((s.vw || 760) - clip.x, box.width + px * 2); clip.height = Math.min((s.vh || 620) - clip.y, box.height + pad * 2);
      let now = 0; const acts = (s.acts || []).slice(), files = [];
      const go = async (t) => { const n = Math.round((t - now) * 60); if (step && n > 0) await p.evaluate(`(()=>{for(let i=0;i<${n};i++){${step}}})()`); else if (n > 0) await p.waitForTimeout((t - now) * 1000); now = t; };
      const act = async (a) => { const [, k, ...r] = a; if (k === 'js') await p.evaluate(r[0]); else { const q = r[0] && typeof r[0] === 'string' && k !== 'key' && k !== 'type' ? await p.evaluate(([sel, fx, fy]) => { const e = sel.split(' >>> ').reduce((r, q, i) => (i ? r.shadowRoot : r).querySelector(q), document), b = e.getBoundingClientRect(); return [b.left + b.width * fx, b.top + b.height * fy]; }, [r[0], r[1] ?? .5, r[2] ?? .5]) : null;
        if (k === 'down') { await p.mouse.move(...q); await p.mouse.down(); } if (k === 'move') await p.mouse.move(...q); if (k === 'up') await p.mouse.up(); if (k === 'click') { await p.mouse.move(...q); await p.mouse.down(); await p.mouse.up(); } if (k === 'key') await p.keyboard.press(r[0]); if (k === 'type') await p.keyboard.type(r[0]); } };
      for (const t of s.times) { while (acts.length && acts[0][0] <= t) { const a = acts.shift(); await go(a[0]); await act(a); } await go(t); await p.waitForTimeout(30); const f = path.join(outDir, `${s.name}-${files.length}.png`); await p.screenshot({ path: f, clip }); files.push(f); }
      console.log(s.name, files.length, 'frames', ((Date.now() - t0) / 1000).toFixed(1) + 's', errs.slice(0, 2).join(' | '));
    } catch (e) { console.log(s.name, 'FAILED', String(e).slice(0, 220)); }
    await p.close(); } };
  await Promise.all(Array.from({ length: spec.lanes || 4 }, lane)); await b.close();
})();
