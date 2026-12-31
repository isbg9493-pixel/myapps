/* 안내 페이지 공통 동작 — pcmove · newterm.
   탭: .tabs [data-go=이름] ↔ #p-이름 / 고르기: [data-group] 안의 [data-show=아이디] / 확인 목록: ul.check (저장 키는 body[data-key]) */
(function(){
  var $=function(s,r){return [].slice.call((r||document).querySelectorAll(s))};
  var KEY=document.body.dataset.key, saved={};
  try{saved=JSON.parse(localStorage.getItem(KEY)||'{}')||{}}catch(e){saved={}}

  /* 탭 */
  var tabs=$('.tabs [data-go]'), names=tabs.map(function(t){return t.dataset.go});
  tabs.forEach(function(t){
    var p=document.getElementById('p-'+t.dataset.go);
    t.id='t-'+t.dataset.go;t.setAttribute('aria-controls',p.id);
    p.setAttribute('role','tabpanel');p.setAttribute('aria-labelledby',t.id);
  });
  function show(name,how){
    if(names.indexOf(name)<0)name=names[0];
    tabs.forEach(function(t){
      var on=t.dataset.go===name;
      t.setAttribute('aria-selected',String(on));t.tabIndex=on?0:-1;
      document.getElementById('p-'+t.dataset.go).hidden=!on;
    });
    if(how==='first')return;
    window.scrollTo(0,0);
    if(how!=='hash')try{history.replaceState(null,'','#'+name)}catch(e){}
    if(how!=='tab'){ /* 단추로 넘어가면 화면 읽기 프로그램과 키보드도 새 단계 제목으로 옮긴다 */
      var h=document.querySelector('#p-'+name+' h2');
      if(h){h.tabIndex=-1;h.focus({preventScroll:true})}
    }
  }
  document.addEventListener('click',function(e){
    var t=e.target.closest('[data-go]');if(!t)return;
    if(t.getAttribute('aria-disabled')==='true'){
      var m=$('#'+t.dataset.need+' input').filter(function(x){return !x.checked})[0];
      if(m){m.scrollIntoView({block:'center'});m.focus({preventScroll:true})}
      return;
    }
    show(t.dataset.go,t.closest('.tabs')?'tab':'next');
  });
  document.querySelector('.tabs').addEventListener('keydown',function(e){
    var i=tabs.indexOf(document.activeElement), n=tabs.length;if(i<0)return;
    var j={ArrowRight:(i+1)%n,ArrowLeft:(i+n-1)%n,Home:0,End:n-1}[e.key];
    if(j===undefined)return;
    e.preventDefault();show(names[j],'tab');tabs[j].focus();
  });
  window.addEventListener('hashchange',function(){
    var h=location.hash.slice(1);if(names.indexOf(h)>=0)show(h,'hash');
  });

  /* 둘 이상 가운데 하나 고르기 */
  function pick(b){
    $('[data-show]',b.closest('[data-group]')).forEach(function(x){
      x.setAttribute('aria-pressed',String(x===b));
      document.getElementById(x.dataset.show).hidden=x!==b;
    });
  }
  $('[data-group] [data-show]').forEach(function(b){b.addEventListener('click',function(){pick(b)})});

  /* 확인 목록: 진행 막대 · 남은 개수 · 다음 단추 · 탭의 ✓ */
  var lists=$('ul.check').map(function(ul){
    var box=document.createElement('div');box.className='noprint';
    box.innerHTML='<div class="bar" aria-hidden="true"><i></i></div><p class="count" role="status"></p>';
    ul.parentNode.insertBefore(box,ul);
    return {ul:ul,bar:box.querySelector('i'),count:box.querySelector('.count'),
      tab:document.querySelector('.tabs [data-go="'+ul.closest('.panel').id.slice(2)+'"]'),
      next:document.querySelector('[data-need="'+ul.id+'"]'),done:document.getElementById(ul.dataset.done||'-')};
  });
  tabs.forEach(function(t){var n=t.querySelector('.n');if(n)n.dataset.no=n.textContent});
  function paint(){
    lists.forEach(function(l){
      var a=$('input',l.ul), k=a.filter(function(x){return x.checked}).length, all=k===a.length;
      l.bar.style.width=(k/a.length*100)+'%';
      l.count.textContent=all?a.length+'개를 모두 확인했습니다.':a.length+'개 중 '+k+'개 확인';
      l.tab.classList.toggle('done',all);
      var n=l.tab.querySelector('.n');
      n.innerHTML=all?'<span aria-hidden="true">✓</span><span class="vh">'+n.dataset.no+' 확인 끝남</span>':n.dataset.no;
      if(l.done)l.done.hidden=!all;
      if(l.next){
        l.next.dataset.label=l.next.dataset.label||l.next.textContent;
        l.next.setAttribute('aria-disabled',String(!all));
        l.next.textContent=all?l.next.dataset.label:(a.length-k)+'개 더 확인하면 넘어갑니다';
      }
    });
  }
  $('ul.check input').forEach(function(x){
    x.checked=!!saved[x.id];
    x.addEventListener('change',function(){
      saved[x.id]=x.checked;try{localStorage.setItem(KEY,JSON.stringify(saved))}catch(e){}
      paint();
    });
  });
  paint();

  /* 인쇄할 때는 접힌 답도 펴서 낸다 */
  var shut=[];
  window.addEventListener('beforeprint',function(){shut=$('details:not([open])');shut.forEach(function(d){d.open=true})});
  window.addEventListener('afterprint',function(){shut.forEach(function(d){d.open=false})});

  show(location.hash.slice(1)||names[0],'first');

  /* 윈도우 10이면 10 안내를 먼저 보여 준다 */
  var w10=document.querySelector('[data-show=os10]'), ua=navigator.userAgentData;
  if(w10&&ua&&ua.platform==='Windows'&&ua.getHighEntropyValues)
    ua.getHighEntropyValues(['platformVersion']).then(function(v){if(parseInt(v.platformVersion,10)<13)pick(w10)}).catch(function(){});
})();
