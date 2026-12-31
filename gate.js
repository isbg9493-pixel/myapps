/**
 * 자체개발앱 — 구글 로그인 문 (admin.html · ops.html)
 *
 * 하는 일: 허용한 구글 계정으로 로그인해야 화면을 보여 준다.
 *   - 페이지 <head> 에서 <html> 에 class="locked" 를 붙여 두고(내용 숨김), 여기서 확인이 끝나면 뗀다.
 *   - 로그인은 Firebase Auth(구글). 프로젝트는 기기 수리 요청 것(schoolrepair-1f7b4)을 빌려 쓴다.
 *     앱 이름을 'hubgate' 로 따로 두어서, 같은 주소(github.io)에서 도는 기기 수리 요청의 익명 로그인과 섞이지 않는다.
 *
 * 알아 둘 것: 이 저장소는 공개라서 이 문은 "화면 잠금"이다. 주소만 알고 들어오는 것을 막을 뿐,
 *   GitHub 에서 admin.html 소스를 열면 링크 목록은 보인다. 각 앱의 관리자 화면은 저마다 따로 잠겨 있다.
 *
 * 계정을 바꾸려면 ALLOW 를 고친다. Firebase 콘솔에서 해 둘 것(한 번):
 *   Authentication > 로그인 방법 > Google 사용 설정, 설정 > 승인된 도메인에 isbg9493-pixel.github.io
 */
import { initializeApp } from 'https://www.gstatic.com/firebasejs/12.19.0/firebase-app.js';
import {
  getAuth, GoogleAuthProvider, signInWithPopup, signOut, onAuthStateChanged,
  setPersistence, browserLocalPersistence
} from 'https://www.gstatic.com/firebasejs/12.19.0/firebase-auth.js';

const ALLOW = ['isbg9493@gmail.com'];
const PROJECT = 'schoolrepair-1f7b4';
const CFG = { apiKey: 'AIzaSyB8suzDx9adcpuwZp4a3zjKIIFeS1mHOkk', authDomain: PROJECT + '.firebaseapp.com', projectId: PROJECT };
const CONSOLE = 'https://console.firebase.google.com/project/' + PROJECT + '/authentication/';

const root = document.documentElement;
const esc = s => String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

/** 허용한 계정인가: 구글로 로그인했고, 구글이 확인한 메일이 목록에 있어야 한다 */
export function allowed(user) {
  if (!user || !user.email || !user.emailVerified) return false;
  const viaGoogle = (user.providerData || []).some(p => p.providerId === 'google.com');
  return viaGoogle && ALLOW.indexOf(String(user.email).toLowerCase()) >= 0;
}

const css = `
#gate{position:fixed;inset:0;z-index:2147483000;display:grid;place-items:center;padding:24px;background:var(--bg,#f4f1ea);color:var(--ink,#18181b);font:16px/1.55 "Pretendard",system-ui,sans-serif}
#gate .box{width:min(100%,380px);background:var(--card,#fff);border:1px solid var(--line,#e3dfd5);border-radius:22px;padding:28px 24px;text-align:center}
#gate h1{font:400 30px/1.15 "Jua","Pretendard",sans-serif;margin:0 0 8px}
#gate p{margin:0 0 14px;color:var(--mut,#5d5d66);word-break:keep-all}
#gate button{font:inherit;font-weight:700;min-height:48px;border-radius:14px;border:1px solid var(--line,#e3dfd5);background:var(--ink,#18181b);color:var(--bg,#fff);padding:0 20px;width:100%;cursor:pointer}
#gate button.sub{background:none;color:var(--ink,#18181b);margin-top:8px;font-weight:600}
#gate button:disabled{opacity:.55;cursor:default}
#gate .msg{font-size:14px;margin:14px 0 0;text-align:left;background:var(--bg,#f4f1ea);border-radius:12px;padding:12px 14px;color:var(--ink,#18181b)}
#gate .msg a{color:inherit;font-weight:700}
#gate .who{font-size:13px;margin:12px 0 0}
.gate-out{position:fixed;right:12px;bottom:12px;z-index:50;font:13px "Pretendard",system-ui,sans-serif;min-height:36px;padding:0 12px;border-radius:999px;border:1px solid var(--line,#e3dfd5);background:var(--card,#fff);color:var(--mut,#5d5d66);cursor:pointer}
@media print{.gate-out{display:none}}
`;

function mount() {
  const st = document.createElement('style'); st.textContent = css; document.head.appendChild(st);
  const g = document.createElement('div');
  g.id = 'gate';
  g.innerHTML = '<div class="box" role="dialog" aria-modal="true" aria-labelledby="gateT">' +
    '<h1 id="gateT">관리자만 들어가요</h1>' +
    '<p id="gateP">확인하고 있어요…</p>' +
    '<button type="button" id="gateIn" hidden>Google 계정으로 로그인</button>' +
    '<button type="button" id="gateSw" class="sub" hidden>다른 계정으로 로그인</button>' +
    '<div class="msg" id="gateM" hidden></div>' +
    '<p class="who"><a href="./">배포버전으로 가기</a></p></div>';
  document.body.appendChild(g);
  return g;
}

function explain(e) {
  const c = (e && e.code) || '';
  if (c === 'auth/popup-closed-by-user' || c === 'auth/cancelled-popup-request') return '로그인 창이 닫혔어요. 다시 눌러 주세요.';
  if (c === 'auth/popup-blocked') return '브라우저가 로그인 창을 막았어요. 주소창 옆의 팝업 차단을 풀고 다시 눌러 주세요.';
  if (c === 'auth/operation-not-allowed') return 'Firebase에서 구글 로그인이 아직 꺼져 있어요. <a target="_blank" rel="noopener" href="' + CONSOLE + 'providers">로그인 방법</a>에서 Google을 사용 설정해 주세요.';
  if (c === 'auth/unauthorized-domain') return '이 주소가 승인된 도메인에 없어요. <a target="_blank" rel="noopener" href="' + CONSOLE + 'settings">Authentication 설정</a>의 승인된 도메인에 <b>' + esc(location.hostname) + '</b> 를 더해 주세요.';
  if (c === 'auth/network-request-failed') return '인터넷 연결을 확인하고 다시 눌러 주세요.';
  return '로그인하지 못했어요. (' + esc(c || (e && e.message) || '알 수 없는 오류') + ')';
}

function start() {
  const g = mount();
  const $ = id => document.getElementById(id);
  const say = (html) => { $('gateM').innerHTML = html; $('gateM').hidden = !html; };
  let auth;
  try {
    auth = getAuth(initializeApp(CFG, 'hubgate'));
  } catch (e) {
    $('gateP').textContent = '로그인 준비를 하지 못했어요.'; say(explain(e)); return;
  }
  const provider = new GoogleAuthProvider();
  provider.setCustomParameters({ prompt: 'select_account' });

  async function login() {
    $('gateIn').disabled = true; $('gateSw').disabled = true; say('');
    try {
      await setPersistence(auth, browserLocalPersistence);
      await signInWithPopup(auth, provider);
    } catch (e) { say(explain(e)); }
    $('gateIn').disabled = false; $('gateSw').disabled = false;
  }
  $('gateIn').addEventListener('click', login);
  $('gateSw').addEventListener('click', async () => { try { await signOut(auth); } catch (e) {} login(); });

  onAuthStateChanged(auth, user => {
    if (allowed(user)) {
      root.classList.remove('locked');
      g.hidden = true; g.style.display = 'none';
      if (!document.querySelector('.gate-out')) {
        const b = document.createElement('button');
        b.type = 'button'; b.className = 'gate-out'; b.textContent = '로그아웃';
        b.title = user.email;
        b.addEventListener('click', () => signOut(auth));
        document.body.appendChild(b);
      }
      return;
    }
    root.classList.add('locked');
    g.hidden = false; g.style.display = '';
    const out = document.querySelector('.gate-out'); if (out) out.remove();
    if (user) {
      $('gateP').textContent = (user.email || '이 계정') + ' 은(는) 들어올 수 없는 계정이에요.';
      $('gateIn').hidden = true; $('gateSw').hidden = false;
    } else {
      $('gateP').textContent = '허용한 구글 계정으로 로그인해야 열려요.';
      $('gateIn').hidden = false; $('gateSw').hidden = true;
    }
  }, e => { $('gateP').textContent = '로그인 상태를 확인하지 못했어요.'; $('gateIn').hidden = false; say(explain(e)); });
}

if (typeof document !== 'undefined') {
  if (document.body) start(); else document.addEventListener('DOMContentLoaded', start);
}
