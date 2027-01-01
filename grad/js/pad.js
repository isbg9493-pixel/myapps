/* 필기판: 획마다 언제 썼는지 기록하고, 다시 재생하고, 그림으로 뽑는다.
   획 = {t:시작ms, p:[x,y,dt,...], x:지운ms}. 가로를 1000으로 맞춘 좌표라 기기가 달라도 같은 모양. */
(function () {
  const INK = '#1d2733', MUTE = '#c3cad3';
  function draw(ctx, S, k, now, showGone) {
    for (const s of S) { if (s.t > now) continue; const gone = s.x && s.x <= now; if (gone && !showGone) continue;
      ctx.strokeStyle = gone ? MUTE : INK; ctx.lineWidth = Math.max(1.6, 4.6 * k); ctx.lineCap = ctx.lineJoin = 'round'; ctx.beginPath(); const p = s.p; ctx.moveTo(p[0] * k, p[1] * k); let any = false;
      for (let i = 3; i < p.length; i += 3) { if (s.t + p[i + 2] > now) break; ctx.lineTo(p[i] * k, p[i + 1] * k); any = true; } if (!any) ctx.lineTo(p[0] * k + .1, p[1] * k); ctx.stroke(); }
  }
  function fit(cv) { const r = cv.getBoundingClientRect(), q = Math.min(window.devicePixelRatio || 1, 2); cv.width = Math.round(r.width * q); cv.height = Math.round(r.height * q); const c = cv.getContext('2d'); c.setTransform(q, 0, 0, q, 0, 0); c.clearRect(0, 0, r.width, r.height); return { c, k: r.width / 1000, h: r.height }; }

  function recorder(cv, clock) {
    const S = []; let cur = null, pen = false, mode = 'pen', maxH = 0, last = [];
    const paint = () => { const f = fit(cv); maxH = Math.max(maxH, f.h / f.k); draw(f.c, S, f.k, Infinity, false); };
    const at = e => { const r = cv.getBoundingClientRect(), k = 1000 / r.width; return [Math.round((e.clientX - r.left) * k), Math.round((e.clientY - r.top) * k)]; };
    const wipe = (x, y) => { let n = 0; for (const s of S) if (!s.x) for (let i = 0; i < s.p.length; i += 3) if (Math.hypot(s.p[i] - x, s.p[i + 1] - y) < 26) { s.x = clock(); last.push([s]); n++; break; } if (n) paint(); };
    cv.onpointerdown = e => { if (e.pointerType === 'pen') pen = true; if (pen && e.pointerType === 'touch') return; if (e.button > 0 || cur) return; e.preventDefault(); try { cv.setPointerCapture(e.pointerId); } catch (_) {}
      const [x, y] = at(e); if (mode === 'erase') { cur = { id: e.pointerId, er: 1 }; wipe(x, y); return; } cur = { id: e.pointerId, s: { t: clock(), p: [x, y, 0] } }; S.push(cur.s); };
    cv.onpointermove = e => { if (!cur || e.pointerId !== cur.id) return; const evs = e.getCoalescedEvents ? e.getCoalescedEvents() : []; (evs.length ? evs : [e]).forEach(v => { const [x, y] = at(v); if (cur.er) return wipe(x, y); const p = cur.s.p, n = p.length; if (Math.hypot(x - p[n - 3], y - p[n - 2]) >= 3) p.push(x, y, Math.max(0, clock() - cur.s.t)); }); if (!cur.er) paint(); };
    const up = e => { if (!cur || e.pointerId !== cur.id) return; if (cur.s) last.push(cur.s); cur = null; paint(); }; cv.onpointerup = up; cv.onpointercancel = up;
    const ro = new ResizeObserver(paint); ro.observe(cv);
    return { S, height: () => Math.round(maxH), mode: m => { mode = m; },
      undo() { const z = last.pop(); if (!z) return; if (Array.isArray(z)) z.forEach(s => delete s.x); else z.x = clock(); paint(); },
      clear() { const g = S.filter(s => !s.x); if (!g.length) return; g.forEach(s => s.x = clock()); last.push(g); paint(); }, stop() { ro.disconnect(); } };
  }
  function still(cv, att, now = Infinity, gone = true) { const f = fit(cv); draw(f.c, att.strokes || [], f.k, now, gone); }
  function toBlob(att) { const c = document.createElement('canvas'), b = (att.strokes || []).reduce((m, s) => { for (let i = 1; i < s.p.length; i += 3) m = Math.max(m, s.p[i]); return m; }, 300); c.width = 1000; c.height = Math.min(1600, b + 60); const x = c.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, c.width, c.height); draw(x, att.strokes || [], 1, Infinity, true); return new Promise(r => c.toBlob(r, 'image/png')); }
  window.Pad = { recorder, still, toBlob };
})();
