/* 시작점. #teacher 선생님 화면, #r=코드 는 QR로 들어온 결과 */
(function () {
  const { $, toast } = window.UI;
  const route = () => { window.Game.stop(); const h = location.hash; let msg = '';
    if (h.startsWith('#r=')) { const r = window.Teacher.add(h); window.Teacher.real(); history.replaceState(null, '', location.pathname + '#teacher'); msg = r ? `${r.name}번의 결과를 받았습니다.` : '결과를 읽지 못했습니다. QR을 다시 찍어 주세요.'; }
    const t = location.hash === '#teacher'; document.body.dataset.view = t ? 'teacher' : 'student'; $('#sw').textContent = t ? '학생 화면' : '선생님'; $('#sw').href = t ? '#student' : '#teacher'; (t ? window.Teacher : window.Game).show(); if (msg) toast(msg); };
  addEventListener('hashchange', route); try { speechSynthesis.getVoices(); } catch (_) {} route();
})();
