/* 공용 화면 조각: 글자 처리, 세로 분수, 분수 막대, 답 입력판 */
(function () {
  const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  // {1 2/3} → 세로 분수. 읽어 주기 이름도 붙인다.
  const glue = s => s.replace(/\} (?=(?:을|를|은|는|이|과|와|으?로|보다|예요|이에요|만큼)(?:[\s.,!?"]|$))/g, '}');
  const fx = s => glue(esc(s)).replace(/\{(?:(\d+) )?([\d□?]+)\/([\d□?]+)\}/g, (m, w, n, d) =>
    `<span class="fr" role="img" aria-label="${w ? w + window.Bank.J(w, '과', '와') + ' ' : ''}${d}분의 ${n}">${w ? `<b>${w}</b>` : ''}<span class="nd"><i>${n}</i><i>${d}</i></span></span>`);
  const fOf = a => !a ? '' : a.skip ? '모르겠어요' : a.v !== undefined ? String(a.v) : a.n !== undefined ? `{${a.w ? a.w + ' ' : ''}${a.n}/${a.d}}` : '';
  const ansText = (it, a) => a && a.c !== undefined ? it.opts[a.c].t : fOf(a);
  // 분수 막대: n칸 색칠, 전체 d칸. tone a|b|c, seg=[[개수,tone],...] 도 가능
  const bar = (d, seg, label) => { const cells = []; seg.forEach(([n, t]) => { for (let i = 0; i < n; i++) cells.push(t); }); const wholes = Math.max(1, Math.ceil(cells.length / d));
    return Array.from({ length: wholes }, (_, w) => `<div class="bar" role="img" aria-label="${esc(label || `${d}칸 가운데 ${cells.length}칸`)}">${Array.from({ length: d }, (_, i) => `<span class="${cells[w * d + i] ? 'on ' + cells[w * d + i] : ''}"></span>`).join('')}</div>`).join(''); };

  /* 답 입력판. type: frac|num|mc. 바뀔 때 onChange(답 또는 null) */
  function answerPad(host, it, onChange, init) {
    if (it.type === 'mc') {
      host.innerHTML = `<div class="opts" role="radiogroup" aria-label="보기">${it.opts.map((o, i) => `<button type="button" class="opt" role="radio" aria-checked="false" data-i="${i}">${fx(o.t)}</button>`).join('')}</div>`;
      const pick = i => { $$('.opt', host).forEach((b, j) => b.setAttribute('aria-checked', i === j)); onChange({ c: i }); };
      $$('.opt', host).forEach(b => b.onclick = () => pick(+b.dataset.i)); if (init && init.c !== undefined) pick(init.c); return { key() {} };
    }
    const names = it.type === 'num' ? ['v'] : ['w', 'n', 'd'], v = { v: '', w: '', n: '', d: '' }; let cur = it.type === 'num' ? 'v' : 'n';
    if (init) names.forEach(k => v[k] = init[k] ? String(init[k]) : '');
    const box = (k, l) => `<button type="button" class="box" data-k="${k}" aria-label="${l}"></button>`;
    host.innerHTML = `<div class="ansrow">${it.type === 'num' ? box('v', '답') : `<span class="whole">${box('w', '자연수 칸, 없으면 비워요')}<small>자연수<br>없으면 비워요</small></span><span class="nd big">${box('n', '분자 칸')}${box('d', '분모 칸')}</span>`}</div>
      <div class="keys">${[1, 2, 3, 4, 5, 6, 7, 8, 9].map(n => `<button type="button" data-n="${n}">${n}</button>`).join('')}<button type="button" data-n="del" aria-label="한 글자 지우기">지우기</button><button type="button" data-n="0">0</button>${it.type === 'num' ? '<span></span>' : '<button type="button" data-n="next">다음 칸</button>'}</div>`;
    const paint = () => { $$('.box', host).forEach(b => { b.textContent = v[b.dataset.k]; b.classList.toggle('cur', b.dataset.k === cur); });
      const a = it.type === 'num' ? (v.v ? { v: +v.v } : null) : (v.n && +v.d > 0 ? { w: +v.w || 0, n: +v.n, d: +v.d } : null); onChange(a); };
    const key = k => { if (k === 'next') cur = names[(names.indexOf(cur) + 1) % names.length]; else if (k === 'del') v[cur] = v[cur].slice(0, -1); else if (/^\d$/.test(k) && v[cur].length < 3) v[cur] = (v[cur] + k).replace(/^0+(?=\d)/, ''); paint(); };
    $$('.box', host).forEach(b => b.onclick = () => { cur = b.dataset.k; paint(); }); $$('.keys button', host).forEach(b => b.onclick = () => key(b.dataset.n)); paint(); return { key };
  }
  let tt; const toast = t => { const e = $('#toast'); e.textContent = t; e.classList.add('on'); clearTimeout(tt); tt = setTimeout(() => e.classList.remove('on'), 2600); };
  const NOW = () => Date.now();
  const day = t => { const d = new Date(t); return `${d.getMonth() + 1}월 ${d.getDate()}일 ${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}`; };
  window.UI = { $, $$, esc, fx, fOf, ansText, bar, answerPad, toast, NOW, day };
})();
