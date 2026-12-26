/* 부의금 장부 — 저장과 글자 읽기를 맡는 파일. 서버 없이 이 기기(IndexedDB)에만 저장한다.
   index.html 은 window.claude.use(이름) 으로 아래 네 가지를 꺼내 쓴다: db(명단) · assets(사진) · downloads(파일 저장) · sample(글자 읽기) */
(() => {
  const KEY = 'buui-gemini-key';
  const MODELS = ['gemini-3.8-flash', 'gemini-flash-latest']; // 앞 모델이 없어지면 뒤 이름으로 다시 시도

  /* ── 저장소 ── */
  const open = new Promise((ok, no) => {
    const q = indexedDB.open('buui-ledger', 1);
    q.onupgradeneeded = () => { q.result.createObjectStore('gifts'); q.result.createObjectStore('photos'); };
    q.onsuccess = () => ok(q.result);
    q.onerror = () => no(q.error);
  });
  open.catch(() => {});
  const run = async (name, mode, fn) => {
    const t = (await open).transaction(name, mode), q = fn(t.objectStore(name));
    return new Promise((ok, no) => { t.oncomplete = () => ok(q.result); t.onerror = t.onabort = () => no(t.error); });
  };
  const newId = () => Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, '0')).join('');

  let listeners = [];
  const all = () => run('gifts', 'readonly', o => o.getAll());
  const keys = () => run('gifts', 'readonly', o => o.getAllKeys());
  async function fire() {
    const [v, k] = await Promise.all([all(), keys()]);
    const docs = k.map((id, i) => ({ id, data: () => v[i] }));
    listeners.forEach(f => f({ docs }));
  }
  /* 다른 탭에서 고친 것도 돌아왔을 때 보이게 */
  document.addEventListener('visibilitychange', () => { if (!document.hidden && listeners.length) fire().catch(() => {}); });

  let asked = false;
  const db = {
    collection: () => ({ onSnapshot(ok, no) { listeners.push(ok); fire().catch(e => no && no(e)); } }),
    doc: path => {
      const id = path.split('/')[1];
      return {
        async set(v) {
          await run('gifts', 'readwrite', o => o.put(v, id));
          if (!asked) { asked = true; navigator.storage?.persist?.().catch(() => {}); } // 브라우저가 함부로 지우지 않게 부탁
          await fire();
        },
        async delete() { await run('gifts', 'readwrite', o => o.delete(id)); await fire(); }
      };
    }
  };

  /* ── 사진 ── */
  const urls = new Map();
  const url = id => {
    if (!urls.has(id)) urls.set(id, run('photos', 'readonly', o => o.get(id)).then(b => {
      if (!b) throw new Error('사진 없음');
      return URL.createObjectURL(new Blob([b], { type: 'image/jpeg' }));
    }).catch(e => { urls.delete(id); throw e; }));
    return urls.get(id);
  };
  const assets = {
    async upload(blob) { const id = newId(), b = await blob.arrayBuffer(); await run('photos', 'readwrite', o => o.put(b, id)); return { id }; },
    async delete(id) {
      await run('photos', 'readwrite', o => o.delete(id));
      const u = urls.get(id); urls.delete(id); if (u) u.then(URL.revokeObjectURL, () => {});
    }
  };
  const seen = new IntersectionObserver(list => list.forEach(e => {
    if (!e.isIntersecting) return;
    seen.unobserve(e.target);
    url(e.target.dataset.pic).then(u => { e.target.src = u; }, () => { e.target.alt = '사진 없음'; });
  }), { rootMargin: '300px' });

  /* ── 파일 저장 ── */
  const downloads = {
    async save({ filename, data }) {
      const file = new File([data], filename, { type: data.type });
      /* 휴대폰·아이패드는 공유 창(파일에 저장), 안 되면 보통 내려받기 */
      if (matchMedia('(pointer:coarse)').matches && navigator.canShare?.({ files: [file] })) {
        try { await navigator.share({ files: [file] }); return; }
        catch (e) { if (e.name === 'AbortError') throw e; }
      }
      const u = URL.createObjectURL(file), a = document.createElement('a');
      a.href = u; a.download = filename; document.body.append(a); a.click(); a.remove();
      setTimeout(() => URL.revokeObjectURL(u), 60000);
    }
  };

  /* ── 글자 읽기 (Gemini) ── */
  const b64 = blob => new Promise((ok, no) => { const r = new FileReader(); r.onload = () => ok(r.result.split(',')[1]); r.onerror = no; r.readAsDataURL(blob); });
  const say = ko => Object.assign(new Error(ko), { ko });
  /* Gemini 는 위치를 [위, 왼쪽, 아래, 오른쪽] 순서로 답하도록 배웠다. 그 순서로 묻고 앱 순서로 바꾼다 */
  const boxLine = "- box_2d: 그 봉투(또는 속지, 명단이면 그 사람 줄 전체) 바깥 테두리의 위치 [위, 왼쪽, 아래, 오른쪽]. 사진 전체 높이와 너비를 각각 1000으로 본 정수. 봉투 전체가 들어가고 옆 봉투는 들어가지 않게.";
  const ask = p => p.split('\n').map(l => l.startsWith('- box:') ? boxLine : l).join('\n').replace('"box":[0,0,1000,1000]', '"box_2d":[0,0,1000,1000]');
  const sample = {
    limits: async () => ({ images: {} }),
    async json(prompt, { images }) {
      const key = LocalApp.key;
      if (!key) throw say('자동 읽기가 꺼져 있어요. 맨 아래 자동 읽기 설정에서 켤 수 있어요.');
      const parts = [];
      for (const b of images) parts.push({ inlineData: { mimeType: 'image/jpeg', data: await b64(b) } });
      parts.push({ text: ask(prompt) });
      let r;
      for (const m of MODELS) {
        const stop = new AbortController(), t = setTimeout(() => stop.abort(), 120000);
        try {
          r = await fetch('https://generativelanguage.googleapis.com/v1beta/models/' + m + ':generateContent', {
            method: 'POST', signal: stop.signal, headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
            body: JSON.stringify({ contents: [{ role: 'user', parts }], generationConfig: { responseMimeType: 'application/json' } })
          });
        } catch { throw say(stop.signal.aborted ? '읽는 데 너무 오래 걸려서 멈췄어요.' : '인터넷에 연결되지 않았어요.'); }
        finally { clearTimeout(t); }
        if (r.status !== 404) break;
      }
      const j = await r.json().catch(() => ({}));
      if (!r.ok) {
        const why = JSON.stringify(j.error || '');
        if (r.status === 401 || r.status === 403 || /API_KEY|API key/i.test(why)) throw say('키가 맞지 않거나 막혀 있어요. 자동 읽기 설정에서 키를 확인해 주세요.');
        if (r.status === 429) throw say('오늘 쓸 수 있는 양을 넘었거나 요청이 몰렸어요. 잠시 뒤 다시 읽기를 눌러 주세요.');
        if (r.status >= 500) throw say('Gemini가 바빠요. 잠시 뒤 다시 읽기를 눌러 주세요.');
        throw say('Gemini가 사진을 읽지 못했어요(오류 ' + r.status + ').');
      }
      const c = j.candidates?.[0];
      if (c?.finishReason === 'MAX_TOKENS') throw say('한 쪽에 사람이 너무 많아요. 반씩 나눠 찍어 주세요.');
      const text = (c?.content?.parts || []).filter(p => !p.thought).map(p => p.text || '').join('');
      const v = JSON.parse(text.replace(/^\s*```(?:json)?|```\s*$/g, '')), list = Array.isArray(v) ? v : v.envelopes || [];
      return { envelopes: list.map(e => {
        const b = e.box_2d; if (Array.isArray(b) && b.length === 4) e.box = [b[1], b[0], b[3], b[2]];
        return e;
      }) };
    }
  };

  let mem = '';
  window.LocalApp = {
    get key() { try { return localStorage.getItem(KEY) || mem; } catch { return mem; } },
    set key(v) { mem = v; try { v ? localStorage.setItem(KEY, v) : localStorage.removeItem(KEY); } catch {} },
    url,
    show(im, id) { im.dataset.pic = id; seen.observe(im); }
  };
  const caps = { db, assets, downloads, sample };
  window.claude = { use: async n => { if (n === 'db' || n === 'assets') { try { await open; } catch { return null; } } return caps[n] || null; } };
})();
