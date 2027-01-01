/* 저장: 이 기기 안에만 둔다. 서버로 보내는 것은 없다. mine=이 기기에서 푼 기록, klass=선생님이 모은 결과 */
(function () {
  const K = 'grad.v1'; let d = { mine: {}, klass: {}, memo: {}, cur: '' }, ok = true;
  try { const x = JSON.parse(localStorage.getItem(K) || 'null'); if (x && x.mine) d = { ...d, ...x }; } catch (_) {}
  const save = () => { try { localStorage.setItem(K, JSON.stringify(d)); ok = true; } catch (_) { ok = false; } return ok; };
  window.Store = { d, save, cur: () => d.mine[d.cur] || null, start(name, hat) { d.cur = name; d.mine[name] ||= { name, hat, items: {}, at: Date.now() }; d.mine[name].hat = hat; save(); return d.mine[name]; } };
})();
