/**
 * 새 학년 반 편성 학생 자기 설문 — 구글 설문지를 한 번에 만드는 스크립트
 *
 * 쓰는 법
 *  1) script.google.com → 새 프로젝트 → 이 코드를 통째로 붙여 넣기
 *  2) 아래 설정(학년·학급 수·한 반 최대 번호)을 우리 학년에 맞게 고치기
 *  3) 위쪽 함수 선택에서 makeSurvey 고르고 ▶ 실행 (처음 한 번 권한 허용)
 *  4) 아래 '실행 로그'에 나오는 주소 두 개 확인
 *     - 학생용 주소: 아이들에게 줄 주소
 *     - 편집 주소: 선생님이 문항을 고치는 주소
 *  응답은 설문지와 같은 이름의 스프레드시트에 쌓인다(내 드라이브).
 *
 * 다시 실행하면 설문지가 하나 더 만들어진다. 한 번만 실행할 것.
 */

// ───── 설정 ─────
var GRADE = 5;          // 지금 학년
var CLASS_COUNT = 3;    // 지금 학년 학급 수
var MAX_NUMBER = 30;    // 한 반 최대 번호
var PICK_COUNT = 3;     // '같은 반이 되고 싶은 친구'를 몇 명까지 적게 할지

// 4단계 답 (가운데 값이 없어 아이들이 한쪽을 고르게 된다)
var SCALE = ['전혀 아니다', '아닌 편이다', '그런 편이다', '매우 그렇다'];

function makeSurvey() {
  var title = GRADE + '학년 새 학년 준비 설문';
  var form = FormApp.create(title);

  form.setDescription(
    '새 학년 반을 정할 때 참고만 하는 설문이에요.\n\n' +
    '· 정답이 없어요. 요즘의 내 모습을 솔직하게 골라 주세요.\n' +
    '· 장난으로 답하지 마세요. 반을 정하는 데 쓰는 중요한 자료예요.\n' +
    '· 내가 쓴 내용은 선생님만 봐요. 친구들에게 알려 주지 않아요.\n' +
    '· 5분쯤 걸려요.'
  );
  form.setProgressBar(true);
  form.setCollectEmail(false);
  form.setAllowResponseEdits(false);
  form.setShowLinkToRespondAgain(false);
  form.setConfirmationMessage('다 했어요. 솔직하게 답해 줘서 고마워요!');

  // ───── 나는 누구 ─────
  var classes = [];
  for (var c = 1; c <= CLASS_COUNT; c++) classes.push(c + '반');
  form.addListItem().setTitle('나는 몇 반인가요?').setChoiceValues(classes).setRequired(true);

  var numbers = [];
  for (var n = 1; n <= MAX_NUMBER; n++) numbers.push(n + '번');
  form.addListItem().setTitle('나는 몇 번인가요?').setChoiceValues(numbers).setRequired(true);

  form.addTextItem().setTitle('내 이름').setRequired(true);

  form.addMultipleChoiceItem()
    .setTitle('나는 학교 오케스트라부원인가요?')
    .setChoiceValues(['예', '아니요'])
    .setRequired(true);

  // ───── 1. 친구 관계 ─────
  form.addPageBreakItem()
    .setTitle('1. 친구')
    .setHelpText('요즘 친구들과 지내는 내 모습을 떠올리며 골라 주세요.');

  form.addGridItem()
    .setTitle('친구와 지내는 나')
    .setRows([
      '우리 반에 마음 편히 이야기할 수 있는 친구가 있다.',
      '쉬는 시간에 함께 노는 친구가 있다.',
      '새로운 친구를 사귀는 것이 어렵지 않다.',
      '친구와 다투어도 다시 잘 지내게 된다.',
      '요즘 친구 때문에 속상하거나 힘들 때가 많다.'
    ])
    .setColumns(SCALE)
    .setRequired(true);

  form.addMultipleChoiceItem()
    .setTitle('쉬는 시간에 나는 주로')
    .setChoiceValues([
      '여러 친구와 어울려 논다.',
      '친한 친구 한두 명과 논다.',
      '혼자 있는 것이 편하다.',
      '함께 놀고 싶은데 혼자 있을 때가 많다.'
    ])
    .setRequired(true);

  // ───── 2. 공부 ─────
  form.addPageBreakItem()
    .setTitle('2. 공부')
    .setHelpText('잘하고 못하고를 보려는 것이 아니에요. 내가 느끼는 대로 골라 주세요.');

  form.addGridItem()
    .setTitle('공부하는 나')
    .setRows([
      '수업 내용을 대부분 이해한다.',
      '모르는 것이 있으면 선생님이나 친구에게 물어본다.',
      '숙제나 해야 할 공부를 스스로 챙긴다.',
      '수업 시간에 집중하는 편이다.',
      '공부가 어려워서 도움이 필요하다고 느낀다.'
    ])
    .setColumns(SCALE)
    .setRequired(true);

  var subjects = ['국어', '수학', '사회', '과학', '영어', '음악', '미술', '체육', '실과', '없다'];
  form.addCheckboxItem()
    .setTitle('자신 있는 과목을 골라 주세요. (여러 개 골라도 돼요)')
    .setChoiceValues(subjects)
    .setRequired(true);
  form.addCheckboxItem()
    .setTitle('어렵게 느끼는 과목을 골라 주세요. (여러 개 골라도 돼요)')
    .setChoiceValues(subjects)
    .setRequired(true);

  // ───── 3. 함께 지내기 ─────
  form.addPageBreakItem()
    .setTitle('3. 함께 지내기')
    .setHelpText('우리 반에서 지내는 내 모습을 떠올리며 골라 주세요.');

  form.addGridItem()
    .setTitle('반에서 지내는 나')
    .setRows([
      '모둠 활동을 할 때 내 생각을 말한다.',
      '친구 생각이 나와 달라도 끝까지 듣는다.',
      '화가 나도 말과 행동을 조절할 수 있다.',
      '우리 반 규칙과 약속을 잘 지킨다.',
      '도움이 필요한 친구를 보면 먼저 돕는다.',
      '앞에 나서서 친구들을 이끄는 것을 좋아한다.'
    ])
    .setColumns(SCALE)
    .setRequired(true);

  // ───── 4. 새 학년 ─────
  form.addPageBreakItem()
    .setTitle('4. 새 학년')
    .setHelpText('선생님이 반을 정할 때 참고해요. 적은 대로 꼭 되는 것은 아니에요.\n\n' +
      '※ 친구 이름을 장난으로 적지 마세요. 적은 내용은 선생님이 하나하나 확인해요.');

  for (var p = 1; p <= PICK_COUNT; p++) {
    form.addTextItem()
      .setTitle('새 학년에 같은 반이 되면 좋겠는 친구 ' + p)
      .setHelpText('한 칸에 한 명만, 반과 이름을 정확하게 적어 주세요. 예) 2반 김하늘' + (p === 1 ? '\n적은 친구 가운데 한 명 이상과 같은 반이 되도록 선생님이 살펴봐요. 그래서 정말 친한 친구를 적어야 해요.' : '  (없으면 비워 두세요)'))
      .setRequired(p === 1);
  }

  form.addParagraphTextItem()
    .setTitle('지금 우리 반에서 함께 지내기 힘든 친구가 있나요?')
    .setHelpText('있으면 이름을 적어 주세요. 여러 명이면 쉼표(,)로 나눠요. 없으면 비워 두세요. 선생님만 보고, 그 친구에게 알리지 않아요.')
    .setRequired(false);

  form.addParagraphTextItem()
    .setTitle('(우리 반) 그 친구와 어떤 점이 힘든가요?')
    .setHelpText('위에 친구를 적었다면 까닭을 꼭 적어 주세요. 있었던 일을 사실대로, 장난스럽지 않게 써요.')
    .setRequired(false);

  form.addParagraphTextItem()
    .setTitle('다른 반에서 함께 지내기 힘든 친구가 있나요?')
    .setHelpText('있으면 반과 이름을 적어 주세요. 예) 2반 김하늘   없으면 비워 두세요. 선생님만 보고, 그 친구에게 알리지 않아요.')
    .setRequired(false);

  form.addParagraphTextItem()
    .setTitle('(다른 반) 그 친구와 어떤 점이 힘든가요?')
    .setHelpText('위에 친구를 적었다면 까닭을 꼭 적어 주세요. 있었던 일을 사실대로, 장난스럽지 않게 써요.')
    .setRequired(false);

  form.addParagraphTextItem()
    .setTitle('새 학년을 앞두고 선생님께 하고 싶은 말이 있으면 적어 주세요.')
    .setHelpText('걱정되는 것, 기대되는 것, 무엇이든 좋아요. 없으면 비워 두세요.')
    .setRequired(false);

  // ───── 응답 시트 연결 ─────
  var ss = SpreadsheetApp.create(title + ' (응답)');
  form.setDestination(FormApp.DestinationType.SPREADSHEET, ss.getId());

  // 새 설문지는 '게시'해야 응답을 받는 경우가 있어 한 번 눌러 준다(지원하지 않는 환경이면 건너뜀).
  try {
    if (typeof form.setPublished === 'function') form.setPublished(true);
  } catch (e) {
    Logger.log('게시 설정은 건너뜀: 편집 화면 오른쪽 위 [게시] 버튼을 직접 눌러 주세요.');
  }

  Logger.log('학생용 주소: ' + form.getPublishedUrl());
  Logger.log('편집 주소: ' + form.getEditUrl());
  Logger.log('응답 시트: ' + ss.getUrl());
}
