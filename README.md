# 자체개발앱

- 배포버전: https://isbg9493-pixel.github.io/myapps/
- 관리 버전: https://isbg9493-pixel.github.io/myapps/admin.html
- 운영실: https://isbg9493-pixel.github.io/myapps/ops.html — 🛡️ 보안 규칙 상태판(앱마다 게시된 규칙이 최신인지) · 🔁 학년말·새 학년 순서표 · 🗺️ 개인정보 지도 · 🤝 처음 쓰는 선생님 순서. 새 앱을 만들면 ops.html 의 `APPS`·`TODO`·`PV` 에 한 줄씩 더한다(규칙 파일 맨 끝에 `_rv` 필요).

## 2026-12-16 손본 것
- 글꼴을 다른 앱들과 같은 짝으로: 제목 **Jua**, 본문 **Pretendard** (전에는 Black Han Sans + Gowun Dodum).
- 홈 화면 아이콘 `icons/` + `manifest.webmanifest` (display browser — 사파리로 열림).
- `appkit.js`(자체개발앱 공용): 운영실의 확인 창을 앱 안 창으로.

## 2026-12-22 손본 것
- 분류를 나눔: **업무**(학교 업무 · 학급 운영 · 수업·학습 · 놀이·게임) / **개인**. 새 앱을 만들면 `index.html`·`admin.html` 의 `CAT` 에 한 줄 더한다.
- 가족 건강기록(familylog)을 넣음 — 관리 버전의 개인 분류에만 보이고 배포버전에는 넣지 않음.

## 2026-12-24 손본 것
- **고루고루 반 편성**(`classmaker/`)을 넣음 — 이 저장소 안 폴더에 사는 한 파일짜리 앱(Firebase 없음, 저장·전송 없음). 업무 > 학교 업무, 배포·관리 버전 둘 다. 운영실 개인정보 지도에 한 줄.
- 작은 한 파일짜리 앱은 앞으로 이 저장소에 폴더로 올린다(주소: `/myapps/폴더이름/`).
