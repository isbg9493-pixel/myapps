/* 결과 읽기, 편지 쓰기, 결과 코드. 화면을 모르는 함수만 둔다.
   기록 한 칸 = {r: a 혼자 | b 힌트로 | c 아직 | d 모르겠어요, c: s 확실 | u 아리송 | g 찍음, w: 첫 오답 까닭, t: 초, k: 필기 획} */
(function (root) {
  const B = root.Bank || require('./bank.js'), { ITEMS, SUB, ORDER } = B;
  function analyse(rec) {
    const L = ITEMS.filter(i => rec.items[i.id]).map(i => ({ i, ...rec.items[i.id] })), by = {};
    ORDER.forEach(s => { const x = L.filter(l => l.i.sub === s); by[s] = { n: x.length, all: B.of(s).length, a: x.filter(l => l.r === 'a' && l.c !== 'g').length, b: x.filter(l => l.r === 'b' || (l.r === 'a' && l.c === 'g')).length, c: x.filter(l => 'cd'.includes(l.r)).length }; });
    // 단원별로 묶는다: 점수 1(혼자) .5(힌트·찍음) 0(아직). 같은 단원을 여러 번 물은 결과를 함께 본다
    const pt = l => l.r === 'a' ? (l.c === 'g' ? .5 : 1) : l.r === 'b' ? .5 : 0, U = [];
    L.forEach(l => { let x = U.find(q => q.un === l.i.un); if (!x) U.push(x = { un: l.i.un, i: B.head(l.i.un), ls: [] }); x.ls.push(l); });
    U.forEach(x => { x.p = x.ls.reduce((n, l) => n + pt(l), 0) / x.ls.length; x.st = x.p >= .75 ? 'know' : x.p >= .45 ? 'near' : 'need'; x.sure = x.ls.filter(l => l.r === 'a' && l.c === 's').length / x.ls.length; });
    const rank = x => (1 - x.p) * 6 + x.i.b + Math.min(x.ls.length, 3) * .3;
    const need = U.filter(x => x.p < .75).sort((p, q) => rank(q) - rank(p) || ITEMS.indexOf(p.i) - ITEMS.indexOf(q.i));
    const pick = (list, n, cap) => { const c = {}, out = []; for (const l of list) if ((c[l.i.sub] || 0) < cap && out.length < n) { c[l.i.sub] = (c[l.i.sub] || 0) + 1; out.push(l); } return out; };
    const strong = U.filter(x => x.p >= .8 && x.sure >= .5).sort((p, q) => q.p + q.sure + q.ls.length * .25 - p.p - p.sure - p.ls.length * .25 || q.i.b - p.i.b);
    const wrong = L.filter(l => l.r !== 'a'), first = L.filter(l => l.r === 'a');
    const habit = L.length < 10 ? '' : L.filter(l => l.c === 'g').length >= L.length * 0.3 ? 'guess' : wrong.filter(l => l.c === 's').length >= Math.max(4, L.length * 0.15) ? 'hasty' : first.filter(l => l.c === 'u').length >= Math.max(4, first.length * 0.3) ? 'shy' : wrong.filter(l => l.r === 'b').length >= 4 ? 'hint' : 'steady';
    return { L, U, by, need, top: pick(need, 3, 2), strong: pick(strong, 3, 1), habit, done: L.length, gems: L.filter(l => 'ab'.includes(l.r)).length };
  }
  const HABIT = {
    guess: '잘 모르는 문제를 얼른 넘긴 때가 많았어요. 모를 때는 찍지 말고 물음표를 그려 두었다가 물어보세요.',
    hasty: '자신 있게 답했는데 아쉽게 틀린 문제가 있었어요. 답을 내기 전에 문제를 한 번만 더 읽으면 훨씬 좋아질 거예요.',
    shy: '맞혀 놓고도 "아리송"을 고른 때가 많았어요. 생각보다 많이 알고 있어요. 조금 더 자신 있게 해도 돼요.',
    hint: '힌트를 읽고 스스로 답을 찾아낸 때가 많았어요. 막혀도 다시 해 보는 힘이 있어요.',
    steady: '차근차근 끝까지 풀었어요. 이 걸음 그대로 가면 돼요.'
  };
  function letter(rec) {
    const a = analyse(rec), T = a.top, plan = [];
    if (T.length) { T.forEach((l, i) => plan.push([`${i + 1}주`, l.i.u, l.i.n])); plan.push([`${T.length + 1}주`, '다시 만나기', `앞에서 공부한 것을 책 없이 누군가에게 설명해 봐요.`]); }
    return { ...a, plan, habitText: HABIT[a.habit] || '', sure: a.done >= ITEMS.length * 0.6 };
  }
  // ── 결과 코드: 문항마다 두 글자(결과·확신도·오답 까닭·걸린 시간 10초 단위) + 확인 숫자
  const RR = 'abcd', CC = ['s', 'u', 'g', ''], b36 = (n, l) => n.toString(36).padStart(l, '0');
  const sum = s => { let h = 7; for (const c of s) h = (h * 31 + c.charCodeAt(0)) % 46656; return b36(h, 3); };
  function encode(rec) { const body = ITEMS.map(i => { const x = rec.items[i.id]; if (!x) return '-'; const w = x.w >= 0 && x.w < 4 ? x.w : 4, t = Math.min(15, Math.round((x.t || 0) / 10)); return b36(((RR.indexOf(x.r) * 4 + Math.max(0, CC.indexOf(x.c || ''))) * 5 + w) * 16 + t, 2); }).join(''); const head = `G2.${rec.hat || 0}.${encodeURIComponent(rec.name).replace(/\./g, '%2E')}.${body}`; return head + '.' + sum(head); }
  function decode(code) {
    let raw = String(code).trim().replace(/^.*#r=/, ''); if (raw === raw.toUpperCase()) raw = raw.replace(/^(G2\.\d\.)([^.]*)(.*)$/, (x, p, q, t) => p + q + t.toLowerCase());
    const m = raw.match(/^(G2\.(\d)\.([^.]*)\.([a-z0-9-]+))\.([a-z0-9]{3})$/); if (!m || sum(m[1]) !== m[5]) return null;
    let name; try { name = decodeURIComponent(m[3]).slice(0, 12); } catch (_) { return null; } const items = {}; let p = 0; const s = m[4];
    for (const i of ITEMS) { if (s[p] === '-') { p++; continue; } const v = parseInt(s.slice(p, p + 2), 36); if (!(v >= 0 && v < 1280) || p + 2 > s.length) return null; const h = Math.floor(v / 16), q = Math.floor(h / 5); items[i.id] = { r: RR[q >> 2], c: CC[q & 3], w: h % 5 === 4 ? 35 : h % 5, t: (v % 16) * 10 }; p += 2; }
    return p === s.length ? { name, hat: +m[2], items } : null;
  }
  // ── 반 전체
  function klass(recs) {
    return ITEMS.map(i => { const x = recs.map(r => r.items[i.id]).filter(Boolean), miss = x.filter(v => 'cd'.includes(v.r)), hint = x.filter(v => v.r === 'b'), c = {}; x.filter(v => v.r !== 'a' && v.w !== 35).forEach(v => { const t = B.causes(i)[v.w]; if (t) c[t] = (c[t] || 0) + 1; });
      const top = Object.entries(c).sort((p, q) => q[1] - p[1])[0]; return { i, n: x.length, miss: miss.length, hint: hint.length, ok: x.length - miss.length - hint.length, why: top && top[1] >= 2 ? top : null }; });
  }
  // 단원마다 몇 명이 도움이 필요한지
  function units(recs) { const A = recs.map(analyse), out = []; ITEMS.filter(i => !i.of).forEach(i => { const x = A.map(a => a.U.find(u => u.un === i.id)).filter(Boolean); if (!x.length) return; const c = {}; x.forEach(u => new Set(u.ls.filter(l => l.r !== 'a').map(l => B.causes(l.i)[l.w]).filter(Boolean)).forEach(t => c[t] = (c[t] || 0) + 1)); const top = Object.entries(c).sort((p, q) => q[1] - p[1])[0]; out.push({ i, n: x.length, need: x.filter(u => u.st === 'need').length, near: x.filter(u => u.st === 'near').length, why: top && top[1] >= 2 ? top : null }); }); return out; }
  // ── 가상 학급 18명: 화면을 미리 보고 시험하려고 만든 예시
  function demo() { let z = 20270102; const R = () => (z = (z * 48271) % 2147483647) / 2147483647;
    return Array.from({ length: 18 }, (_, n) => { const base = 0.35 + R() * 0.5, bias = {}; ORDER.forEach(s => bias[s] = (R() - .5) * 0.35); const mood = ['s', 's', 'u', 'g'][Math.floor(R() * 4)], items = {};
      ITEMS.forEach(i => { const p = Math.min(.97, Math.max(.08, base + bias[i.sub] + (2 - i.b) * 0.06)), ok = R() < p, h = R() < .45, C = B.causes(i), ws = C.map((c, q) => c ? q : -1).filter(q => q >= 0); items[i.id] = { r: ok ? 'a' : h ? 'b' : R() < .2 ? 'd' : 'c', c: ok ? (R() < .75 ? 's' : 'u') : R() < .5 ? mood : 'u', w: ok ? 35 : ws[Math.floor(R() * R() * ws.length)] ?? 35, t: Math.round(12 + R() * 50), k: i.sub === 'm' ? Math.round(R() * 20) : 0 }; });
      return { name: `예시 ${n + 1}번`, hat: n % 4, items, demo: true }; }); }
  root.Result = { analyse, letter, encode, decode, klass, units, demo, HABIT };
  if (typeof module !== 'undefined') module.exports = root.Result;
})(typeof window !== 'undefined' ? window : globalThis);
