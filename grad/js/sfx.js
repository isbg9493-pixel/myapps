/* 짧은 효과음. 누른 뒤에만 나고 끌 수 있다. 문제를 푸는 동안에는 조용하다. */
(function () {
  let ac, on = true; try { on = localStorage.getItem('grad.sound') !== 'off'; } catch (_) {}
  const note = (f, t, d, type = 'sine', v = .12) => { const o = ac.createOscillator(), g = ac.createGain(); o.type = type; o.frequency.value = f; g.gain.setValueAtTime(v, ac.currentTime + t); g.gain.exponentialRampToValueAtTime(.001, ac.currentTime + t + d); o.connect(g).connect(ac.destination); o.start(ac.currentTime + t); o.stop(ac.currentTime + t + d); };
  const P = { dig: () => [0, .11, .22].forEach(t => note(130 + Math.random() * 50, t, .08, 'triangle', .22)), gem: () => [660, 880, 1175].forEach((f, i) => note(f, .3 + i * .09, .3)), rock: () => { note(95, 0, .16, 'triangle', .28); note(75, .09, .18, 'triangle', .22); }, done: () => [523, 659, 784, 1047].forEach((f, i) => note(f, i * .13, .45)) };
  window.Sfx = { play(n) { if (!on) return; try { ac ||= new (window.AudioContext || window.webkitAudioContext)(); ac.resume(); P[n](); } catch (_) {} }, get on() { return on; }, toggle() { on = !on; try { localStorage.setItem('grad.sound', on ? 'on' : 'off'); } catch (_) {} return on; } };
})();
