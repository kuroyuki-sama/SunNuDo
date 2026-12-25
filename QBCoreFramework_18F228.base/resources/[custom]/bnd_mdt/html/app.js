'use strict';
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const root = $('#root'), content = $('#content'), nav = $('#nav'), rail = $('#rail'), appHeader = $('#appHeader');
const state = { open:false, role:null, ctx:null, tab:'home', cache:{}, gallery:[], incoming:null, timer:null, bootSeq:0, renderSeq:0, pendingPropertyId:null, toastTimer:null };
const roleConfig = {
  police:{ label:'경찰청', sub:'출동 · 수배 · 인원 · 지휘', color:'#2d63d8', icon:'🚓' },
  press:{ label:'방송국', sub:'기사 · 편집 · 사진 자료', color:'#b84d7c', icon:'📺' },
  traffic:{ label:'교통공사', sub:'택시 · 차량 수리 · 현장 호출', color:'#cf4c4c', icon:'🚕' },
  ems:{ label:'EMS', sub:'구조 · 의료 · 병원 이송', color:'#d93636', icon:'🚑' },
  cityhall:{ label:'시청', sub:'민원 · 운영 문의 · 불편 신고', color:'#2e8b57', icon:'🏛️' },
  property:{ label:'선누도 부동산', sub:'매물 사진 · 구매 · 내 집 관리', color:'#3ddc84', icon:'🏠' },
  group:{ label:'그룹', sub:'구성원 · 공지 · 게시판 · 채팅 · 공용 계좌 · 인사', color:'#8a4fd6', icon:'👥' },
};
const navs = {
  police:[['home','대시보드','▦'],['_g','업무'],['dispatch','출동','🚨'],['wanted','수배','🎯'],['fine','벌금 · 면허','🧾'],['_g','조직'],['crew','인원','👥'],['comms','통신','💬'],['joint','합동 채팅','🤝'],['chief','청장','▣'],['bonus','보너스','🎁']],
  press:[['home','대시보드','▦'],['_g','보도'],['live','라이브','●'],['write','기사 작성','✎'],['mine','작성한 기사','▤'],['_g','조직'],['comms','통신','💬'],['desk','편집국 데스크','▣'],['bonus','보너스','🎁']],
  traffic:[['home','대시보드','▦'],['_g','업무'],['calls','디스패치','⌖'],['comms','통신','💬'],['_g','조회'],['blacklist','블랙리스트 조회','⊕'],['bonus','보너스','🎁']],
  ems:[['home','대시보드','▦'],['_g','업무'],['calls','디스패치','⌖'],['tasks','내 담당','✓'],['_g','조직'],['comms','통신','💬'],['joint','합동 채팅','🤝'],['bonus','보너스','🎁']],
  cityhall:[['home','대시보드','⌂'],['calls','민원 호출','📞'],['tasks','내 담당','✓'],['history','업무 기록','◷']],
  property:[['home','매물','🏠'],['my','내 집','🔑'],['detail','선택한 매물','▣']],
  biz:[['home','대시보드','▦'],['_g','업무'],['notice','공지 사항','📢'],['chat','직원 통신','💬'],['cook','요리 메뉴','🍳'],['deliv','배달','🛵'],['salvage','폐차 수리','🔧'],['_g','운영'],['members','직원','👥'],['account','공용 계좌','₩'],['hr','인사 관리','✎'],['admin','관리자','▣']],
  group:[['home','내 정보','⌂'],['members','구성원','👥'],['notice','공지 사항','📢'],['chat','전체 채팅방','💬'],['account','공용 계좌','₩'],['hr','인사 관리','✎'],['admin','관리자','▣']],
};

function esc(v){return String(v ?? '').replace(/[&<>'"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;',"'":'&#39;','"':'&quot;'}[c]));}
function fmtPhone(n){n=String(n||'');if(/^\d{10}$/.test(n))return `${n.slice(0,3)}-${n.slice(3,6)}-${n.slice(6)}`;if(/^\d{11}$/.test(n))return `${n.slice(0,3)}-${n.slice(3,7)}-${n.slice(7)}`;return n;}
function ago(ts){const d=Math.max(0,Math.floor(Date.now()/1000-(Number(ts)||0)));if(d<60)return '방금';if(d<3600)return `${Math.floor(d/60)}분 전`;if(d<86400)return `${Math.floor(d/3600)}시간 전`;return `${Math.floor(d/86400)}일 전`;}
function fmtDate(ts){if(!ts)return '';const d=new Date(Number(ts)*1000);return `${d.getFullYear()}.${String(d.getMonth()+1).padStart(2,'0')}.${String(d.getDate()).padStart(2,'0')} ${String(d.getHours()).padStart(2,'0')}:${String(d.getMinutes()).padStart(2,'0')}`;}
function money(n){return `${Math.floor(Number(n)||0).toLocaleString('ko-KR')}원`;}
function pct(n){return `${Math.max(0,Math.min(100,Number(n)||0))}%`;}
function post(name,data={}){return fetch(`https://${GetParentResourceName()}/${name}`,{method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},body:JSON.stringify(data)}).then(r=>r.json()).catch(()=>({ok:false,error:'서버와 연결하지 못했어요.'}));}
function phoneRpc(name,data={},quiet=false){return post('phoneRpc',{name,data}).then(r=>{if(!r.ok&&!quiet)toast(r.error||'처리하지 못했어요.',true);return r;});}
function pressRpc(name,data={},quiet=false){return post('pressRpc',{name,data}).then(r=>{if(!r.ok&&!quiet)toast(r.error||'방송국 서버 오류가 났어요.',true);return r;});}
function propertyRpc(name,data={},quiet=false){return post('propertyRpc',{name,data}).then(r=>{if(!r.ok&&!quiet)toast(r.error||'부동산 서버 오류가 났어요.',true);return r;});}
function toast(msg,error=false){const t=$('#toast');t.textContent=msg||'';t.className='toast'+(error?' error':'');t.classList.remove('hidden');clearTimeout(state.toastTimer);state.toastTimer=setTimeout(()=>t.classList.add('hidden'),4200);}
function setClock(){const d=new Date();$('#clock').textContent=`${String(d.getHours()).padStart(2,'0')}:${String(d.getMinutes()).padStart(2,'0')}`;}
setInterval(setClock,1000);setClock();
// 확인 창 (confirm/prompt 대신). ask() → true/false, askText() → 글자 또는 null
let askDone=null;
function ask(msg,withText=false){return new Promise(res=>{const box=$('#askbox');if(askDone)askDone(false);$('.ask-msg',box).textContent=msg||'';const inp=$('.ask-input',box);inp.value='';inp.classList.toggle('hidden',!withText);box.classList.remove('hidden');askDone=v=>{askDone=null;box.classList.add('hidden');res(v);};if(withText)setTimeout(()=>inp.focus(),30);else setTimeout(()=>$('[data-ask="yes"]',box).focus(),30);});}
async function askText(msg){const v=await ask(msg,true);if(v===false)return null;const t=String(v||'').trim();return t||null;}
document.addEventListener('click',e=>{const b=e.target.closest&&e.target.closest('[data-ask]');if(!b||!askDone)return;if(b.dataset.ask==='yes'){const inp=$('#askbox .ask-input');askDone(inp.classList.contains('hidden')?true:inp.value);}else askDone(false);});

function viewActive(seq, role, tab){return state.open && state.renderSeq===seq && state.role===role && (tab==null || state.tab===tab);}

// CEF/FiveM에서 휠 이벤트가 자식 요소에 걸려도 해당 MDT 스크롤 컨테이너가 움직이도록 보완해요.
document.addEventListener('wheel', e => {
  if (!state.open) return;
  const target = e.target instanceof Element ? e.target : null;
  if (!target) return;
  if (target.closest('input, textarea, select')) return;
  let el = target;
  while (el && el !== document.body) {
    const style = getComputedStyle(el);
    const canScroll = (style.overflowY === 'auto' || style.overflowY === 'scroll') && el.scrollHeight > el.clientHeight + 1;
    if (canScroll) {
      const delta = e.deltaMode === 1 ? e.deltaY * 16 : (e.deltaMode === 2 ? e.deltaY * el.clientHeight : e.deltaY);
      if (delta !== 0) {
        const before = el.scrollTop;
        el.scrollTop += delta;
        if (el.scrollTop !== before || Math.abs(delta) > 0) e.preventDefault();
      }
      return;
    }
    el = el.parentElement;
  }
}, {passive:false});


function close(){post('close');}
function showIncoming(d){
  state.incoming=d||{};
  $('#incomingIcon').textContent=d?.icon||'📞';
  $('#incomingTitle').textContent=`새 호출 · ${d?.label||'업무'}`;
  $('#incomingBody').textContent=`${d?.reasonLabel||'호출'} · ${fmtPhone(d?.number||'')}`;
  $('#incoming').classList.remove('hidden');
}
$('#incomingClose').onclick=()=>$('#incoming').classList.add('hidden');
$('#incomingOpen').onclick=()=>{ $('#incoming').classList.add('hidden'); if(state.incoming) post('openFromUi',{}); };
$('#closeBtn').onclick=close;
document.addEventListener('keydown',e=>{if(askDone){if(e.key==='Escape'){e.preventDefault();askDone(false);}else if(e.key==='Enter'&&$('#askbox .ask-input').classList.contains('hidden')){e.preventDefault();askDone(true);}return;}if(e.key==='Escape'){const incoming=!$('#incoming').classList.contains('hidden');if(incoming){$('#incoming').classList.add('hidden');return;}close();}});

function setContext(ctx){
  state.ctx=ctx; state.role=ctx.role;
  const app=roleConfig[state.role]||roleConfig.police;
  const propertyMode=state.role==='property';
  $('#avatar').textContent=(ctx.name||app.label||'S').slice(0,1);
  $('#meName').textContent=ctx.name||'선누도';
  $('#meGrade').textContent=propertyMode?'부동산 관리':`${ctx.grade||'직원'}${ctx.onduty?' · 근무 중':' · 퇴근 상태'}`;
  $('#roleLabel').textContent=app.label;
  const biz=state.role==='group'&&ctx.groupKind==='business';
  const ob=biz?['🏪',ctx.groupLabel||'사업체','사업체 업무 단말']:(typeof ORG_BRAND!=='undefined')&&ORG_BRAND[state.role];
  $('#sideBrand').innerHTML=ob?`<div class="sb-ic">${ob[0]}</div><div><b>${esc(ob[1])}</b><span>${esc(ob[2])}</span></div>`:'';
  document.body.classList.toggle('themed',!!ob);
  $('#dutyPill').textContent=propertyMode?'매물 관리':(ctx.onduty?'근무 중':'퇴근 상태');
  $('#dutyPill').className='pill '+((propertyMode||ctx.onduty)?'good':'');
}
function renderNav(){
  nav.innerHTML=(navs[(typeof grpBiz==='function'&&grpBiz())?'biz':state.role]||navs.police).map(x=>x).filter(x=>x[0]!=='chief'||state.cache.police?.chief).filter(x=>x[0]!=='bonus'||state.ctx?.bonus).filter(x=>state.role!=='group'||typeof grpNavAllowed!=='function'||grpNavAllowed(x[0])).map(x=>x[0]==='_g'?`<div class="nav-group">${esc(x[1])}</div>`:`<button class="${state.tab===x[0]?'on':''}" data-tab="${x[0]}"><span class="ni">${x[2]}</span>${x[1]}${((typeof orgThemed==='function'&&orgThemed())||(typeof grpBiz==='function'&&grpBiz()))?'<span class="nchev">›</span>':''}</button>`).join('');
  $$('.nav button').forEach(b=>b.onclick=()=>{state.tab=b.dataset.tab;render();});
}
function header(title,sub,actions=''){
  if(typeof grpBiz==='function'&&grpBiz())return bizHeader(title,actions);
  if(typeof orgThemed==='function'&&orgThemed())return trafHeader(title,actions);
  const app=roleConfig[state.role]||roleConfig.police;
  appHeader.innerHTML=`<div><div class="eyebrow">${esc(app.label)} · MOBILE DATA TERMINAL</div><div class="app-title">${esc(title)}</div><div class="app-sub">${esc(sub||app.sub)}</div></div><div class="head-actions">${actions}</div>`;
}
function action(label,fn,cls='btn'){const b=document.createElement('button');b.className=cls;b.textContent=label;b.onclick=fn;return b;}
function btns(items){return items.map(x=>`<button class="${x.cls||'mini'}" data-act="${x.id}">${x.label}</button>`).join('');}
function clearUiState(){
  state.role=null; state.ctx=null; state.tab='home'; state.cache={}; state.gallery=[];
  document.body.dataset.role=''; document.body.classList.remove('themed');
  nav.innerHTML=''; content.innerHTML=''; rail.innerHTML=''; appHeader.innerHTML='';
}
function hideMdt(){
  state.renderSeq++;
  $('#mdt').classList.add('hidden');
  state.open=false;
  clearUiState();
}
function renderError(err){
  console.error('[bnd_mdt] render error', err);
  header('MDT 오류','화면을 초기화했어요. 현재 직업 정보를 다시 불러오는 중이에요.');
  content.innerHTML='<div class="empty">MDT 화면을 불러오는 중 오류가 발생했어요. MDT를 다시 열어 주세요.</div>';
}
function render(){
  const seq=++state.renderSeq;
  try {
    const viewRole=state.role;
    const viewTab=state.tab;
    renderNav();
    const fn=({
      police:{home:orgPolHome,dispatch:polDispatch,wanted:polWanted,fine:polFine,crew:polCrew,comms:trafComms,joint:jointComms,chief:polChief,bonus:bonusTab},
      press:{home:orgPressHome,live:pressLive,write:pressWrite,mine:pressMine,comms:trafComms,desk:pressDesk,bonus:bonusTab},
      traffic:{home:trafHome,calls:trafDispatch,comms:trafComms,blacklist:trafBlacklist,bonus:bonusTab},
      ems:{home:orgEmsHome,calls:trafDispatch,tasks:jobTasks,comms:trafComms,joint:jointComms,bonus:bonusTab},
      cityhall:{home:jobHome,calls:jobCalls,tasks:jobTasks,history:jobHistory},
      property:{home:propertyHome,my:propertyMy,detail:propertyDetail},
            group:{home:grpHome,members:grpMembers,notice:grpNotice,chat:grpChat,cook:grpCook,deliv:grpDeliv,salvage:grpSalvage,account:grpAccount,hr:grpHr,admin:grpAdmin},
    }[viewRole]||{})[viewTab]||null;
    if(!fn){
      state.tab='home';
      return render();
    }
    const r=fn(seq, viewRole, viewTab);
    if(r && typeof r.catch==='function') r.catch(err=>{if(viewActive(seq, viewRole, viewTab)) renderError(err);});
  } catch(err) {
    if(viewActive(seq, state.role, state.tab)) renderError(err);
  }
}
async function boot(roleHint){
  const seq=++state.bootSeq;
  state.renderSeq++;
  clearUiState();
  const ctx=await post('getContext');
  if(seq!==state.bootSeq)return;
  if(!ctx.ok||!ctx.role){
    hideMdt();
    toast('직업용 MDT를 사용할 수 없어요.',true);
    return;
  }
  if(roleHint && roleHint!==ctx.role){
    hideMdt();
    toast('현재 직업의 전용 MDT만 열 수 있어요.',true);
    return;
  }
  state.role=ctx.role; state.open=true; state.tab=(ctx.role==='property' && state.pendingPropertyId)?'detail':'home'; setContext(ctx);
  if(ctx.role==='property' && state.pendingPropertyId) state.cache.propertySelected=state.pendingPropertyId;
  state.pendingPropertyId=null;
  $('#mdt').classList.remove('hidden');
  document.body.dataset.role=state.role;
  render();
}
window.addEventListener('message',e=>{
  const m=e.data||{};
  if(m.action==='open'){boot(m.role);}
  if(m.action==='close'){state.bootSeq++; hideMdt();}
  if(m.action==='incoming'){showIncoming(m.data);if(state.open){state.cache.serviceManage=null;render();}}
  if(m.action==='serviceUpdate'){state.cache.calls=null;if(state.open)render();}
  if(m.action==='trafficMsg'&&state.open&&state.tab==='comms'&&(!m.data||!m.data.org||m.data.org===state.role)){render();}
  if(m.action==='trafficMsg'&&state.open&&state.tab==='joint'&&m.data&&m.data.org==='joint'){render();}
  if(m.action==='refresh'){state.cache={};if(state.open)render();}
  if(m.action==='jobUpdate'){if(state.open)boot();}
  if(m.action==='gotoTab'&&state.open&&typeof grpBiz==='function'&&grpBiz()){state.tab=m.tab;render();}
  if(m.action==='groupUpdate'&&state.open&&state.role==='group'&&typeof grpOnUpdate==='function'){grpOnUpdate(m.kind,m.data);}
  if(m.action==='propertySelect'){state.pendingPropertyId=m.id; if(state.open&&state.role==='property'){state.cache.propertySelected=m.id;state.tab='detail';render();}}
});

// ---------------- shared service calls ----------------
function serviceAllowed(){
  return {traffic:'traffic',ems:'ems',cityhall:'cityhall'}[state.role] || null;
}
async function getServiceManage(seq=state.renderSeq, role=state.role){
  const r=await phoneRpc('service.manage',{},true);
  if(!viewActive(seq, role)) return null;
  state.cache.serviceManage=r;
  return r;
}
function requestCard(e){
  const mine=e.mine===true;
  const status=mine?'<span class="pill good">내 담당</span>':'<span class="pill yellow">대기</span>';
  return `<div class="call ${mine?'mine':''}" data-id="${e.id}">
    <div class="call-head"><div class="call-ic">${esc(e.icon||'📞')}</div><div style="flex:1"><div class="call-title">${esc(e.label||'호출')} · ${esc(e.reasonLabel||'')}</div><div class="call-sub">${esc(e.number?fmtPhone(e.number):'번호 없음')} · ${ago(e.at)} ${status}</div></div></div>
    ${e.body?`<div class="call-body">${esc(e.body)}</div>`:''}
    <div class="call-actions">${mine?`<button class="mini" data-k="gps">위치</button><button class="mini" data-k="release">넘기기</button><button class="mini" data-k="done">완료</button>`:`<button class="mini" data-k="gps">위치 보기</button><button class="mini" data-k="decline">거부</button><button class="mini" data-k="accept">수락</button>`}</div>
    ${mine&&e.doneHint?`<div class="muted" style="margin-top:8px">✔ ${esc(e.doneHint)}</div>`:''}
  </div>`;
}
async function handleCallButtons(){
  $$('.call').forEach(c=>{
    const id=Number(c.dataset.id); const e=(state.cache.serviceManage?.list||[]).find(x=>Number(x.id)===id); if(!e)return;
    const on=(k,fn)=>{const b=$(`[data-k="${k}"]`,c);if(b)b.onclick=fn;};
    on('gps',()=>post('waypoint',{x:e.x,y:e.y}));
    on('accept',async()=>{const r=await phoneRpc('service.accept',{id});if(r.ok){post('waypoint',{x:e.x,y:e.y});toast('호출을 수락했어요.');state.cache.serviceManage=null;render();}});
    on('decline',async()=>{if(await ask('이 호출을 거부할까요?')){await phoneRpc('service.decline',{id});state.cache.serviceManage=null;render();}});
    on('done',async()=>{if(await ask('내 담당 호출을 완료할까요?')){await phoneRpc('service.finish',{id});state.cache.serviceManage=null;render();}});
    on('release',async()=>{if(await ask('다른 직원에게 넘길까요?')){await phoneRpc('service.release',{id});state.cache.serviceManage=null;render();}});
  });
}
async function jobCalls(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!viewActive(seq, role, tab)) return;
  const app=roleConfig[role]; header(`${app.label} 호출 관리`,`${app.sub} · 기존 서비스 호출 백엔드를 전용 MDT에서 사용해요.`);
  const r=state.cache.serviceManage||await getServiceManage(seq, role);
  if(!viewActive(seq, role, tab) || !r) return;
  if(!r.ok){content.innerHTML=`<div class="empty">${esc(r.error||'호출을 불러오지 못했어요.')}</div>`;return;}
  const all=r.list||[];
  if(!viewActive(seq, role, tab)) return;
  const svc=({traffic:'traffic',ems:'ems',cityhall:'cityhall'}[role]||null); const base=svc?all.filter(x=>x.service===svc):all.filter(x=>x.service===role); const reasonFilter=role==='traffic'?(state.cache.trafficFilter||'all'):'all'; const list=reasonFilter==='all'?base:base.filter(x=>x.reason===reasonFilter);
  const filterTabs=role==='traffic'?`<div class="tabs"><button data-filter="all" class="${reasonFilter==='all'?'on':''}">전체</button><button data-filter="taxi" class="${reasonFilter==='taxi'?'on':''}">택시</button><button data-filter="repair" class="${reasonFilter==='repair'?'on':''}">차량 수리</button></div>`:'';
  content.innerHTML=`<div class="hero"><div><h2>실시간 업무 호출</h2><p>전용 MDT에서만 배정과 종결을 처리해요. 시민이 보낸 위치와 사유는 서버에서 확인된 값만 표시됩니다.</p></div><div class="big">${list.filter(x=>x.status==='pending').length}</div></div>${filterTabs}<div class="section"><div class="section-head"><b>현재 들어온 호출</b><span>${list.length}건</span></div>${list.length?list.map(requestCard).join(''):'<div class="empty">지금 들어온 호출이 없어요.<br>새 호출이 오면 이 화면과 MDT 알림에 표시돼요.</div>'}</div>`;
  if(!viewActive(seq, role, tab)) return;
  await handleCallButtons();
  if(!viewActive(seq, role, tab)) return;
  $$('[data-filter]',content).forEach(b=>b.onclick=()=>{state.cache.trafficFilter=b.dataset.filter;render();});
  rail.innerHTML=`<div class="rail-title">호출 현황</div><div class="rail-sub">${esc(app.label)}</div><div class="section"><div class="card"><div class="stat">${list.filter(x=>x.status==='pending').length}</div><div class="muted">대기 중</div></div><div class="card" style="margin-top:8px"><div class="stat">${list.filter(x=>x.mine).length}</div><div class="muted">내 담당</div></div></div>`;
}
async function jobTasks(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!viewActive(seq, role, tab)) return;
  const app=roleConfig[role]; header(`${app.label} · 내 담당`,`현재 내가 맡은 호출만 모아봅니다.`);
  const r=state.cache.serviceManage||await getServiceManage(seq, role); if(!viewActive(seq, role, tab) || !r) return; const list=(r.list||[]).filter(e=>e.mine===true);
  content.innerHTML=list.length?list.map(requestCard).join(''):'<div class="empty">현재 맡은 호출이 없어요.</div>'; if(!viewActive(seq, role, tab)) return; await handleCallButtons();
  if(!viewActive(seq, role, tab)) return;
  rail.innerHTML=`<div class="rail-title">업무 상태</div><div class="rail-sub">${esc(app.label)}</div><div class="card" style="margin-top:10px"><div class="stat">${list.length}</div><div class="muted">진행 중</div></div>`;
}
function jobHistory(){
  const app=roleConfig[state.role]; header(`${app.label} · 업무 기록`,`서버 재시작 전까지 현재 세션에서 처리한 호출을 빠르게 확인해요.`);
  const done=state.cache.history||[];
  content.innerHTML='<div class="empty">호출 완료 기록은 현재 bnd_phone 백엔드에서 메모리로만 관리되고 있어요.<br>DB 기록이 필요한 단계에서 별도 업무 기록 테이블을 붙일 수 있어요.</div>';
  rail.innerHTML=`<div class="rail-title">기록 저장</div><div class="rail-sub">공동개발 노트 기준</div><div class="notice" style="margin-top:10px">수배와 출동 기록도 현재 서버 재시작 시 초기화되는 구조예요. 업무 이력 DB화가 필요하면 같은 정책으로 붙일 수 있어요.</div>`;
}
function jobHome(){
  const app=roleConfig[state.role]; header(`${app.label} 업무 대시보드`,app.sub);
  const r=state.cache.serviceManage;
  content.innerHTML=`<div class="hero"><div><h2>${esc(app.label)} MDT</h2><p>이 화면에서 호출 수신 → 담당 배정 → 현장 이동 → 완료까지 한 번에 처리해요.<br>기존 bnd_phone 호출 서버의 직업·근무 상태 검증을 그대로 사용합니다.</p></div><div class="big">${app.icon}</div></div>
  <div class="grid" style="margin-top:12px"><div class="card"><div class="muted">현재 직급</div><div style="font-size:15px;font-weight:800;margin-top:5px">${esc(state.ctx.grade||'')}</div></div><div class="card"><div class="muted">근무 상태</div><div style="font-size:15px;font-weight:800;margin-top:5px">${state.ctx.onduty?'근무 중':'퇴근 상태'}</div></div></div>
  <div class="section"><div class="section-head"><b>빠른 메뉴</b><span>전용 업무 화면</span></div><div class="grid">${['calls','tasks'].map(t=>`<button class="card" style="text-align:left;cursor:pointer;color:inherit" data-go="${t}"><h3>${t==='calls'?'호출 관리':'내 담당'}</h3><p>${t==='calls'?'들어온 모든 호출을 확인해요.':'현재 내가 수락한 호출을 모아요.'}</p></button>`).join('')}</div></div>`;
  $$('[data-go]').forEach(b=>b.onclick=()=>{state.tab=b.dataset.go;render();});
  rail.innerHTML=`<div class="rail-title">업무 안내</div><div class="rail-sub">${esc(app.label)}</div><div class="notice" style="margin-top:10px">${state.ctx.onduty?'현재 근무 상태라 호출을 받을 수 있어요.':'현재 퇴근 상태라 새 호출 배정이 되지 않아요.'}</div>`;
}

// ---------------- police ----------------
async function polHome(seq=state.renderSeq, role=state.role, tab=state.tab){if(!viewActive(seq, role, tab)) return;await loadPolice(seq, role);if(!viewActive(seq, role, tab)) return;const r=state.cache.police;if(!r)return;header('경찰청 업무 대시보드',`${r.me.grade} ${r.me.name} · ${r.me.onduty?'근무 중':'퇴근 상태'}`);const open=(r.incidents||[]).filter(x=>x.status==='open').length;content.innerHTML=`<div class="hero"><div><h2>선누도 경찰청</h2><p>시민 신고, 자동 출동, 수배, 경찰 인원 정보를 한 화면에서 확인해요.</p></div><div class="big">🚓</div></div><div class="grid three" style="margin-top:12px"><div class="card"><div class="muted">열린 출동</div><div class="stat">${open}</div></div><div class="card"><div class="muted">근무 인원</div><div class="stat">${r.onCount||0}</div></div><div class="card"><div class="muted">수배</div><div class="stat">${r.wantedCount||0}</div></div></div><div class="section"><div class="section-head"><b>최근 출동</b><span>${(r.incidents||[]).length}건</span></div>${(r.incidents||[]).slice(0,5).map(incidentCard).join('')||'<div class="empty">출동 기록이 없어요.</div>'}</div>`;railPolice();}
async function loadPolice(seq=state.renderSeq, role=state.role){if(state.cache.police)return state.cache.police;const r=await phoneRpc('police.home',{},true);if(!viewActive(seq, role)) return null;if(r.ok)state.cache.police=r;return r;}
function incidentCard(e){return `<div class="call"><div class="call-head"><div class="call-ic">${esc(e.icon||'🚨')}</div><div style="flex:1"><div class="call-title">${esc(e.title||'출동')}</div><div class="call-sub">${ago(e.at)} · ${e.status==='open'?'<span class="pill red">진행</span>':'<span class="pill">종결</span>'}</div></div></div>${e.msg?`<div class="call-body">${esc(e.msg)}</div>`:''}<div class="call-actions">${e.x!=null?'<button class="mini" data-gps="1">위치 표시</button>':''}${e.status==='open'&&!e.mine?'<button class="mini" data-respond="1">출동 수락</button>':''}${e.status==='open'?'<button class="mini" data-pclose="1">종결</button>':''}${e.status==='open'&&e.kind==='inc'&&e.tracking?'<button class="mini" data-giveup="1">추격 포기</button>':''}</div></div>`;}
async function polDispatch(seq=state.renderSeq, role=state.role, tab=state.tab){
  const r=await loadPolice(seq, role); if(!viewActive(seq, role, tab) || !r)return; header('출동 관리','자동 신고와 시민 호출을 한곳에서 확인하고 출동해요.'); const list=(r.incidents||[]);
  content.innerHTML=`<div class="hero"><div><h2>실시간 출동</h2><p>출동 수락과 종결은 기존 bnd_police 권한 검증을 그대로 사용해요.</p></div><div class="big">${list.filter(x=>x.status==='open').length}</div></div><div class="section">${list.map(incidentCard).join('')||'<div class="empty">출동 기록이 없어요.</div>'}</div>`;
  $$('.call',content).forEach((c,i)=>{const e=list[i];const g=$('[data-gps]',c);if(g)g.onclick=()=>post('waypoint',{x:e.x,y:e.y});const a=$('[data-respond]',c);if(a)a.onclick=async()=>{const x=await phoneRpc('police.respond',{kind:e.kind,id:e.id});if(x.ok){post('waypoint',{x:e.x,y:e.y});state.cache.police=null;render();}};const cl=$('[data-pclose]',c);if(cl)cl.onclick=async()=>{if(!await ask('이 출동을 종결할까요?'))return;const x=await phoneRpc('police.close',{kind:e.kind,id:e.id});if(x.ok){state.cache.police=null;render();}};const gu=$('[data-giveup]',c);if(gu)gu.onclick=async()=>{if(!await ask(`"${e.title}" 추격을 포기할까요?\n같은 사건 용의자 모두 추적이 끝나고, 작전 중인 범인들은 도주에 성공해요.`))return;const x=await phoneRpc('police.giveup',{id:e.id});if(x.ok){toast(x.message||'추격을 포기했어요.');state.cache.police=null;render();}};});
  railPolice();
} 
async function polCrew(seq=state.renderSeq, role=state.role, tab=state.tab){const r=await loadPolice(seq, role);if(!viewActive(seq, role, tab) || !r)return;header('경찰 인원','근무 중 경찰의 현재 위치와 상태를 확인해요.');content.innerHTML=`<table class="table"><thead><tr><th>경찰</th><th>상태</th><th>업무</th><th>위치</th></tr></thead><tbody>${(r.roster||[]).map(o=>`<tr><td><b>${esc(o.grade)} ${esc(o.name)}</b><br><span class="muted">${o.callsign?'#'+esc(o.callsign):'호출부호 없음'}</span></td><td>${o.onduty?'<span class="pill good">근무</span>':'<span class="pill">퇴근</span>'}</td><td>${esc(o.task||'대기')}</td><td>${o.x!=null?`<button class="mini" data-x="${o.x}" data-y="${o.y}">지도</button>`:'-'}</td></tr>`).join('')}</tbody></table>`;$$('button[data-x]').forEach(b=>b.onclick=()=>post('waypoint',{x:b.dataset.x,y:b.dataset.y}));rail.innerHTML=`<div class="rail-title">인원 현황</div><div class="rail-sub">근무자 ${r.onCount||0}명</div><div class="card" style="margin-top:10px"><div class="stat">${r.onCount||0}</div><div class="muted">현재 근무</div></div>`;}
async function polWanted(seq=state.renderSeq, role=state.role, tab=state.tab){
  const r=await loadPolice(seq, role); if(!viewActive(seq, role, tab) || !r)return; const w=await phoneRpc('police.wanted',{},true); if(!viewActive(seq, role, tab))return; header('수배 관리','수배 목록, 승인 요청, 신규 수배를 처리해요.');
  const players=state.cache.polPlayers||(await phoneRpc('police.players',{},true)); if(!viewActive(seq, role, tab))return; state.cache.polPlayers=players;
  content.innerHTML=`<div class="hero"><div><h2>수배 관리</h2><p>${w.chief?'청장 권한으로 승인·해제가 가능해요.':'일반 경찰은 자신이 올린 요청을 확인하고 승인 결과를 볼 수 있어요.'}</p></div><button class="btn danger" id="newWanted">수배 등록</button></div>
  <div class="section"><div class="section-head"><b>현재 수배</b><span>${w.wanted?.length||0}명</span></div>${(w.wanted||[]).map(x=>`<div class="call"><div class="call-title">${esc(x.name||'수배 대상')}</div><div class="call-sub">${esc(x.reason||'')} · ${esc(String(x.minutes||''))}분</div><div class="call-actions">${x.x!=null?`<button class="mini" data-x="${x.x}" data-y="${x.y}">지도</button>`:''}${x.canClear?`<button class="mini" data-clear="${x.cid}">수배 해제</button>`:''}</div></div>`).join('')||'<div class="empty">등록된 수배가 없어요.</div>'}</div>
  <div class="section"><div class="section-head"><b>승인 요청</b><span>${w.requests?.length||0}건</span></div>${(w.requests||[]).map(q=>`<div class="card" style="margin-bottom:8px"><b>${esc(q.name||'대상')}</b><p>${esc(q.reason||'')} · ${q.minutes}분 · ${q.mine?'내 요청':'대기'}</p>${w.chief&&!q.mine?`<div class="call-actions"><button class="mini" data-yes="${q.id}">승인</button><button class="mini" data-no="${q.id}">거절</button></div>`:''}</div>`).join('')||'<div class="empty">대기 중인 요청이 없어요.</div>'}</div>`;
  $('#newWanted').onclick=()=>openWantedForm(players?.list||[],w.minutes||[10,30,60,120]);
  $$('[data-x]',content).forEach(b=>b.onclick=()=>post('waypoint',{x:b.dataset.x,y:b.dataset.y}));
  $$('[data-clear]',content).forEach(b=>b.onclick=async()=>{if(!await ask('수배를 해제할까요?'))return;const x=await phoneRpc('police.wantedClear',{cid:b.dataset.clear});if(x.ok){state.cache.police=null;render();}});
  $$('[data-yes]',content).forEach(b=>b.onclick=async()=>{const x=await phoneRpc('police.wantedDecide',{id:Number(b.dataset.yes),approve:true});if(x.ok){state.cache.police=null;render();}});
  $$('[data-no]',content).forEach(b=>b.onclick=async()=>{const x=await phoneRpc('police.wantedDecide',{id:Number(b.dataset.no),approve:false});if(x.ok){state.cache.police=null;render();}});
  rail.innerHTML=`<div class="rail-title">수배 현황</div><div class="rail-sub">경찰청 승인 자료</div><div class="grid" style="margin-top:10px;grid-template-columns:1fr"><div class="card"><div class="stat">${w.wanted?.length||0}</div><div class="muted">추적 중</div></div><div class="card"><div class="stat">${w.requests?.length||0}</div><div class="muted">승인 대기</div></div></div>`;
}
async function polFine(seq=state.renderSeq, role=state.role, tab=state.tab){
  const r=await loadPolice(seq, role); if(!viewActive(seq, role, tab) || !r)return;
  const f=await phoneRpc('police.fines',{},true); if(!viewActive(seq, role, tab))return;
  header('벌금 · 면허','가까이 있는 사람에게 벌금을 물리거나 운전면허를 취소 · 되돌려요.','<button class="btn" id="fineRefresh">주변 새로 찾기</button>');
  if(!f.ok){content.innerHTML=`<div class="empty">${esc(f.error||'벌금 정보를 불러오지 못했어요.')}</div>`;return;}
  const near=f.near||[];
  content.innerHTML=`<div class="grid"><div class="card">
    <div class="label">대상 (${f.range||15}m 안)</div>
    ${near.length?`<select id="fTarget" class="select">${near.map(p=>`<option value="${p.id}">${esc(p.name)} · ${p.dist}m · PID ${p.id}</option>`).join('')}</select>`:'<div class="notice">가까이 있는 사람이 없어요. 대상 가까이 가서 [주변 새로 찾기]를 눌러 주세요.</div>'}
    <div class="label">빠른 선택</div>
    <div class="tabs" id="fPresets" style="flex-wrap:wrap">${(f.presets||[]).map((p,i)=>`<button data-i="${i}">${esc(p.reason)} · ${money(p.amount)}</button>`).join('')}</div>
    <div class="label">사유</div><input id="fReason" class="input" maxlength="60" placeholder="예: 신호 위반">
    <div class="label">금액 (최대 ${money(f.max)})</div><input id="fAmount" class="input" type="number" min="1000" max="${f.max}" step="1000" placeholder="예: 100000">
    <div class="call-actions" style="margin-top:12px"><button class="btn danger" id="fIssue" ${near.length?'':'disabled'}>벌금 물리기</button></div>
    <div class="muted" style="margin-top:8px">대상 계좌에서 바로 빠지고, 문자로 고지돼요.${f.cut>=100?' 벌금은 전부 징수한 경찰(나)의 계좌로 들어와요.':f.cut?` 물린 경찰에게 ${f.cut}% 수당이 들어가요.`:''}</div>
  </div>
  <div class="card"><div class="label">운전면허 (${f.range||15}m 안)</div>
    ${near.length?near.map(p=>`<div class="call" style="display:flex;align-items:center;gap:10px"><div style="flex:1"><div class="call-title">${esc(p.name)} · PID ${p.id}</div><div class="call-sub">${p.lic==='has'?'면허 있음':p.lic==='revoked'?'경찰이 취소함':'면허 없음'}</div></div>${p.lic==='has'?`<button class="btn danger" data-lic="${p.id}" data-on="0">면허 취소</button>`:p.lic==='revoked'?`<button class="btn" data-lic="${p.id}" data-on="1">되돌리기</button>`:''}</div>`).join(''):'<div class="notice">가까이 있는 사람이 없어요.</div>'}
  </div>
  <div class="card"><div class="label">운전면허 조회 · 취소 (이름으로 · 거리 상관없음 · 접속 안 한 사람도)</div>
    <div style="display:flex;gap:8px"><input id="licQ" class="input" maxlength="20" placeholder="이름 (예: 김철수)" value="${esc(state.cache.licQ||'')}"><button class="btn" id="licFind">조회</button></div>
    <div id="licRes" style="margin-top:8px">${(state.cache.licRes||[]).map((p,i)=>`<div class="call" style="display:flex;align-items:center;gap:10px"><div style="flex:1"><div class="call-title">${esc(p.name)}</div><div class="call-sub">${p.online?'접속 중':'미접속'} · ${p.lic==='has'?'면허 있음':p.lic==='revoked'?'경찰이 취소함':'면허 없음'}</div></div>${p.lic==='has'?`<button class="btn danger" data-licr="${i}" data-on="0">면허 취소</button>`:p.lic==='revoked'?`<button class="btn" data-licr="${i}" data-on="1">되돌리기</button>`:''}</div>`).join('')}</div>
  </div>
  <div class="section"><div class="section-head"><b>최근 벌금</b><span>${(f.recent||[]).length}건</span></div>${(f.recent||[]).map(x=>`<div class="call"><div class="call-title">${esc(x.name)} · ${money(x.amount)}</div><div class="call-sub">${esc(x.reason)} · 담당 ${esc(x.officer)} · ${fmtDate(x.created)}</div></div>`).join('')||'<div class="empty">아직 기록이 없어요.</div>'}</div></div>`;
  $('#fineRefresh').onclick=()=>render();
  const licFind=async()=>{const q=$('#licQ').value.trim();state.cache.licQ=q;const x=await phoneRpc('police.licSearch',{q});if(x.ok){state.cache.licRes=x.list||[];if(!x.list.length)toast('찾는 사람이 없어요.',true);render();}};
  $('#licFind').onclick=licFind; $('#licQ').onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();licFind();}};
  $$('[data-licr]',content).forEach(b=>b.onclick=async()=>{const on=b.dataset.on==='1',p=(state.cache.licRes||[])[Number(b.dataset.licr)];if(!p)return;
    if(!await ask(on?`${p.name} 님의 운전면허를 되돌릴까요?`:`${p.name} 님의 운전면허를 취소할까요?\n다시 따려면 시험을 봐야 해요.`))return;
    const x=await phoneRpc('police.license',{cid:p.cid,on});if(x.ok){toast(x.message);p.lic=on?'has':'revoked';render();}});
  $$('[data-lic]',content).forEach(b=>b.onclick=async()=>{const on=b.dataset.on==='1',p=near.find(x=>x.id===Number(b.dataset.lic));if(!p)return;
    if(!await ask(on?`${p.name} 님의 운전면허를 되돌릴까요?`:`${p.name} 님의 운전면허를 취소할까요?\n다시 따려면 시험을 봐야 해요.`))return;
    const x=await phoneRpc('police.license',{target:p.id,on});if(x.ok){toast(x.message);render();}});
  $$('#fPresets button').forEach(b=>b.onclick=()=>{const p=f.presets[+b.dataset.i];$('#fReason').value=p.reason;$('#fAmount').value=p.amount;$$('#fPresets button').forEach(x=>x.classList.remove('on'));b.classList.add('on');});
  const go=$('#fIssue'); if(go)go.onclick=async()=>{const target=Number(($('#fTarget')||{}).value),reason=$('#fReason').value.trim(),amount=Number($('#fAmount').value);
    if(!target||!reason||!amount)return toast('대상, 사유, 금액을 모두 정해 주세요.',true);
    const name=($('#fTarget').selectedOptions[0]||{}).textContent||'';
    if(!await ask(`${name.split(' · ')[0]} 님에게 벌금 ${money(amount)}을 물릴까요?\n사유: ${reason}`))return;
    const x=await phoneRpc('police.fine',{target,amount,reason}); if(x.ok){toast(x.message||'벌금을 물렸어요.');render();}};
  railPolice();
}
function openWantedForm(players,minutes){
  header('수배 등록','대상과 시간을 선택하고 사유를 입력해요.');
  content.innerHTML=`<div class="card"><div class="label">대상</div><select id="wp" class="select">${players.map(p=>`<option value="${p.id}">${esc(p.name)} · PID ${p.id}</option>`).join('')}</select><div class="label">수배 시간</div><div class="tabs" id="wmins">${minutes.map(m=>`<button data-m="${m}" class="${m===minutes[0]?'on':''}">${m}분</button>`).join('')}</div><div class="label">사유</div><textarea id="wreason" class="textarea" style="min-height:100px" maxlength="100" placeholder="예: 경찰관 폭행 후 도주"></textarea><div class="call-actions"><button class="btn" id="wback">취소</button><button class="btn danger" id="wsubmit">수배 요청</button></div></div>`;
  let min=minutes[0]; $$('#wmins button').forEach(b=>b.onclick=()=>{$$('#wmins button').forEach(x=>x.classList.remove('on'));b.classList.add('on');min=Number(b.dataset.m);});
  $('#wback').onclick=()=>{state.tab='wanted';render();}; $('#wsubmit').onclick=async()=>{const target=Number($('#wp').value),reason=$('#wreason').value.trim();if(!target||reason.length<2)return toast('대상과 사유를 입력해 주세요.',true);const x=await phoneRpc('police.wantedRequest',{target,minutes:min,reason});if(x.ok){toast(x.issued?'수배령을 내렸어요.':'청장에게 승인 요청을 보냈어요.');state.cache.police=null;state.tab='wanted';render();}};
}
async function polChief(seq=state.renderSeq, role=state.role, tab=state.tab){const r=await loadPolice(seq, role);if(!viewActive(seq, role, tab) || !r)return;if(!r.chief){state.tab='crew';return render();}header('청장 전용','경찰 인원 상세, 미접속 명단, 수배 승인까지 확인해요.');content.innerHTML=`<div class="hero"><div><h2>지휘 화면</h2><p>청장 권한은 서버에서 다시 확인됩니다.</p></div><div class="big">▣</div></div><div class="section"><div class="section-head"><b>상세 인원</b><span>${r.roster?.length||0}명</span></div>${(r.roster||[]).map(o=>`<div class="card" style="margin-bottom:8px"><div style="display:flex;justify-content:space-between;gap:10px"><div><b>${esc(o.grade)} ${esc(o.name)}</b><div class="muted">${o.onduty?'근무':'퇴근'} · ${esc(o.task||'대기')}</div></div><span class="pill ${o.down?'red':o.onduty?'good':''}">${o.down?'부상':o.onduty?'정상':'퇴근'}</span></div>${o.health!=null?`<div class="section"><div class="muted">체력 ${o.health} · 방탄 ${o.armor}</div><div style="height:5px;background:#252a2e;border-radius:9px;margin-top:5px"><i style="display:block;height:100%;width:${pct(o.health)};background:#34c759;border-radius:9px"></i></div></div>`:''}</div>`).join('')}</div><div class="section"><div class="section-head"><b>미접속 경찰</b><span>${r.offline?.length||0}명</span></div>${(r.offline||[]).map(o=>`<div class="card" style="margin-bottom:7px"><b>${esc(o.name||'-')}</b><div class="muted">${esc(o.grade||'')} · ${fmtPhone(o.number||'')} · ${esc(o.last||'')}</div></div>`).join('')||'<div class="empty">없어요.</div>'}</div>`;rail.innerHTML='<div class="rail-title">청장 권한</div><div class="notice blue" style="margin-top:10px">출동 종결과 수배 승인 같은 권한은 화면이 아니라 서버에서 최종 확인합니다.</div>';}
function railPolice(){const r=state.cache.police||{};rail.innerHTML=`<div class="rail-title">경찰청 요약</div><div class="rail-sub">${esc(r.me?.grade||'')}</div><div class="grid" style="margin-top:10px;grid-template-columns:1fr"><div class="card"><div class="stat">${(r.incidents||[]).filter(x=>x.status==='open').length}</div><div class="muted">열린 출동</div></div><div class="card"><div class="stat">${r.onCount||0}</div><div class="muted">근무 인원</div></div><div class="card"><div class="stat">${r.wantedCount||0}</div><div class="muted">수배</div></div></div>`;}

// ---------------- press ----------------
async function pressInit(seq=state.renderSeq, role='press'){if(role!=='press'||!viewActive(seq, role))return null;if(!state.cache.press){const r=await pressRpc('open',{},true);if(!viewActive(seq, role))return null;if(!r.ok)return r;state.cache.press=r;state.cache.pressArticles=r.articles||[];}return state.cache.press;}
async function pressHome(seq=state.renderSeq, role=state.role, tab=state.tab){if(!viewActive(seq, role, tab))return;const r=await pressInit(seq, role);if(!viewActive(seq, role, tab))return;if(!r||r.error){header('방송국', '방송국 자료를 불러오지 못했어요.');content.innerHTML='<div class="empty">방송국 모드를 확인해 주세요.</div>';return;}const pg=await pressRpc('gallery',{},true);if(!viewActive(seq, role, tab))return;state.gallery=pg.list||[];header('방송국 대시보드',`${r.paper||'선누도 일보'} · ${r.role?.editor?'편집국장 권한':'기자 권한'}`);const list=r.articles||[];content.innerHTML=`<div class="hero"><div><h2>${esc(r.paper||'선누도 일보')}</h2><p>기사 작성부터 편집국 검토, 발행까지 하나의 업무 단말에서 처리해요.</p></div><div class="big">📺</div></div><div class="section"><div class="section-head"><b>최근 발행</b><span>${list.length}건</span></div>${list.slice(0,6).map(a=>articleCard(a)).join('')||'<div class="empty">아직 실린 기사가 없어요.</div>'}</div>`;railGallery();}
function articleCard(a){return `<div class="article" data-article="${a.id}"><div class="title">${esc(a.title)}</div><div class="meta">${esc(a.author||'')} 기자 · ${fmtDate(a.publishedAt||a.createdAt)}</div>${a.excerpt?`<div class="excerpt">${esc(a.excerpt)}</div>`:''}</div>`;}
async function pressLive(seq=state.renderSeq, role=state.role, tab=state.tab){if(!viewActive(seq, role, tab))return;const r=await phoneRpc('live.state',{},true);if(!viewActive(seq, role, tab))return;
  if(!r.ok||r.enabled===false){header('라이브','방송국 라이브');content.innerHTML=`<div class="empty">${esc(r.error||'라이브를 쓸 수 없어요. 휴대폰 모드(bnd_phone)를 확인해 주세요.')}</div>`;return;}
  const L=r.live;header('라이브',L?'지금 방송 중이에요':'방송국 라이브는 한 번에 하나만 할 수 있어요.');
  if(L){const mins=Math.floor((L.elapsed||0)/60);content.innerHTML=`<div class="hero" style="border-left:4px solid #e53935"><div><div class="eyebrow" style="color:#ff6b6b">● LIVE · ${mins}분째 · 시청 ${L.viewers||0}명</div><h2>${esc(L.title)}</h2><p>${esc(L.name)} 기자${r.mine?' (나)':''}</p></div><div class="big">🎥</div></div>${r.mine?'<div class="call-actions" style="margin-top:12px"><button class="btn danger" id="liveStop">라이브 끝내기</button></div>':'<div class="notice" style="margin-top:12px">다른 기자가 라이브 중이라 새 라이브를 켤 수 없어요. 끝나면 다시 시작할 수 있어요.</div>'}`;
    const b=$('#liveStop');if(b)b.onclick=async()=>{if(!await ask('라이브를 끝낼까요?'))return;const x=await phoneRpc('live.stop');if(x.ok){toast('라이브를 끝냈어요.');render();}};return;}
  if(!r.canHost){content.innerHTML='<div class="empty">지금 진행 중인 라이브가 없어요.</div>';return;}
  content.innerHTML=`<div class="grid"><div><div class="label">라이브 제목</div><input id="liveTitle" class="input" maxlength="40" placeholder="예: 도심 추격전 현장 생중계"><div class="call-actions" style="margin-top:12px"><button class="btn primary" id="liveStart">● 라이브 시작</button></div></div><div><div class="card"><h3>라이브 안내</h3><p>시작하면 MDT가 닫히고 어깨에 방송 카메라를 메요. 내가 바라보는 화면과 내 목소리가 시청자에게 실시간으로 나가요.</p><p style="margin-top:6px">마우스 휠로 줌 · <b>/liveend</b> 또는 이 화면에서 끝내기</p><p style="margin-top:6px">시민은 휴대폰 뉴스 앱에서 시청해요.</p></div></div></div>`;
  $('#liveStart').onclick=async()=>{const title=$('#liveTitle').value.trim();if(!title)return toast('라이브 제목을 적어 주세요.',true);const x=await phoneRpc('live.start',{title});if(x.ok){toast('라이브를 시작했어요.');close();}};}
async function pressWrite(seq=state.renderSeq, role=state.role, tab=state.tab){if(!viewActive(seq, role, tab))return;const r=await pressInit(seq, role);if(!viewActive(seq, role, tab))return;if(!r.role?.reporter){content.innerHTML='<div class="empty">기자만 기사를 작성할 수 있어요.</div>';header('기사 작성','방송국 기자 전용');return;}header('기사 작성','원고를 작성하고 편집국 검토를 요청해요.', '<button class="btn primary" id="submitArticle">검토 요청</button>');content.innerHTML=`<div class="grid"><div><div class="label">기사 제목</div><input id="aTitle" class="input" maxlength="60" placeholder="기사 제목을 입력해 주세요."><div class="label">기사 속 인물 (선택)</div><input id="aSubject" class="input" maxlength="40" placeholder="이름을 입력하면 서버에서 시민을 확인해요."><div class="label">사진 주소</div><input id="aImage" class="input" maxlength="1000" placeholder="https://..."><div class="label">본문</div>${rtToolbar()}<div id="aContent" class="textarea rt-box" contenteditable="true" data-ph="기사 내용을 입력해 주세요. 글자를 고른 뒤 위 버튼으로 꾸밀 수 있어요."></div><div class="counter" id="aCount">0 / 3000</div></div><div><div class="card"><h3>기사 자료실</h3><p>휴대폰 갤러리의 사진을 바로 선택할 수 있어요.</p><div id="pressPhotos" class="photo-select" style="margin-top:10px"></div></div><div class="card" style="margin-top:10px"><h3>기사 종류</h3><div class="tabs"><button data-kind="normal" class="on">일반 기사</button><button data-kind="gang">갱단 창설</button></div><div id="gangBox" class="hidden"></div></div></div></div>`;
  {const box=$('#aContent');const cnt=()=>{const n=rtLength(box);$('#aCount').textContent=`${n} / 3000`;$('#aCount').style.color=n>3000?'#ff5c5c':'';box.classList.toggle('empty',!box.textContent.trim());};box.oninput=cnt;rtBind(box,cnt);cnt();}
  $$('.tabs button',content).forEach(b=>b.onclick=()=>{$$('.tabs button',content).forEach(x=>x.classList.remove('on'));b.classList.add('on');state.cache.pressKind=b.dataset.kind;if(b.dataset.kind==='gang')loadGangBox();else $('#gangBox').classList.add('hidden');});
  const g=await pressRpc('gallery',{},true);if(!viewActive(seq, role, tab))return;const photos=g.list||[];state.gallery=photos;$('#pressPhotos').innerHTML=photos.slice(0,12).map((u,i)=>`<div class="photo" data-photo="${i}" style="background-image:url('${String(u).replace(/'/g,'%27')}')"><span class="tag">자료 ${i+1}</span></div>`).join('')||'<div class="muted">저장된 사진이 없어요.</div>';$$('[data-photo]',content).forEach(x=>x.onclick=()=>{const u=photos[+x.dataset.photo];$('#aImage').value=u;$$('[data-photo]',content).forEach(y=>y.classList.remove('on'));x.classList.add('on');});
  $('#submitArticle').onclick=async()=>{const title=$('#aTitle').value.trim(),body=rtSerialize($('#aContent')).trim(),image=$('#aImage').value.trim(),subject=$('#aSubject').value.trim(),kind=state.cache.pressKind||'normal';const data={title,content:body,image,subject,kind};if(kind==='gang'&&state.cache.gangApp)data.gangApp=state.cache.gangApp;const x=await pressRpc('submit',data);if(x.ok){toast(x.message||'검토 요청을 보냈어요.');state.cache.press=null;state.tab='mine';render();}};
}
async function loadGangBox(){const seq=state.renderSeq, role=state.role, tab=state.tab;const g=await pressRpc('gangApps',{},true);if(!viewActive(seq, role, tab))return;const box=$('#gangBox');box.classList.remove('hidden');box.innerHTML=g.available&&g.apps?.length?`<div class="label">창설 신청</div><select class="select" id="gangSelect">${g.apps.map(a=>`<option value="${a.id}">${esc(a.label)} · ${esc(a.applicant)}</option>`).join('')}</select>`:'<div class="notice">현재 창설 신청이 없어요.</div>';const s=$('#gangSelect');if(s){state.cache.gangApp=Number(s.value);s.onchange=()=>state.cache.gangApp=Number(s.value);}}
async function pressMine(seq=state.renderSeq, role=state.role, tab=state.tab){if(!viewActive(seq, role, tab))return;const r=await pressRpc('mine');if(!viewActive(seq, role, tab))return;const pg=await pressRpc('gallery',{},true);if(!viewActive(seq, role, tab))return;state.gallery=pg.list||[];header('작성한 기사','내 원고의 검토 상태를 확인해요.');const list=r.articles||[];content.innerHTML=list.map(a=>`<div class="article" style="margin-bottom:8px"><div class="title">${esc(a.title)}</div><div class="meta">${esc(a.status||'')} · ${fmtDate(a.createdAt)}</div><div class="section"><span class="pill ${a.status==='published'?'good':a.status==='rejected'?'red':''}">${a.status==='published'?'발행':a.status==='rejected'?'반려':'검토 중'}</span></div>${a.status==='pending'?`<div class="call-actions"><button class="mini" data-withdraw="${a.id}">검토 취소</button></div>`:''}${a.rejectReason?`<div class="notice red" style="margin-top:8px">반려 이유: ${esc(a.rejectReason)}</div>`:''}</div>`).join('')||'<div class="empty">작성한 기사가 없어요.</div>';$$('[data-withdraw]').forEach(b=>b.onclick=async()=>{if(!await ask('검토 요청을 취소할까요?'))return;const x=await pressRpc('withdraw',{id:Number(b.dataset.withdraw)});if(x.ok){state.cache.press=null;render();}});railGallery();}
async function pressDesk(seq=state.renderSeq, role=state.role, tab=state.tab){if(!viewActive(seq, role, tab))return;const r=await pressRpc('pending',{},true);if(!viewActive(seq, role, tab))return;if(!r.ok){content.innerHTML=`<div class="empty">${esc(r.error||'편집국장만 사용할 수 있어요.')}</div>`;header('편집국 데스크','편집국장 전용');return;}header('편집국 데스크','검토 대기 기사를 확인하고 발행/반려해요.');const list=r.articles||[];content.innerHTML=list.map((a,i)=>`<div class="card" style="margin-bottom:10px"><div style="display:flex;justify-content:space-between"><div><b>${esc(a.title)}</b><div class="muted">${esc(a.author||'')} 기자 · ${fmtDate(a.createdAt)}</div></div><span class="pill yellow">검토</span></div><div class="notice" style="margin-top:8px">${esc(rtPlain(a.content||'').slice(0,420))}${rtPlain(a.content||'').length>420?'…':''}</div><div class="call-actions"><button class="mini" data-publish="${a.id}">발행</button><button class="mini" data-reject="${a.id}">반려</button></div></div>`).join('')||'<div class="empty">검토 대기 기사가 없어요.</div>';
  $$('[data-publish]').forEach(b=>b.onclick=async()=>{const x=await pressRpc('decide',{id:Number(b.dataset.publish),action:'publish',scale:'normal',tone:'neutral'});if(x.ok){toast(x.message||'발행했어요.');state.cache.press=null;render();}});
  $$('[data-reject]').forEach(b=>b.onclick=async()=>{const reason=await askText('반려 이유를 입력해 주세요.');if(!reason)return;const x=await pressRpc('decide',{id:Number(b.dataset.reject),action:'reject',reason});if(x.ok){toast(x.message||'반려했어요.');render();}});
  rail.innerHTML=`<div class="rail-title">검토 대기</div><div class="rail-sub">편집국장</div><div class="card" style="margin-top:10px"><div class="stat">${list.length}</div><div class="muted">대기 기사</div></div>`;
}
async function showArticle(id){const seq=state.renderSeq, role=state.role, tab=state.tab;const r=await pressRpc('article',{id});if(!viewActive(seq, role, tab) || !r.ok)return;const a=r.article;header('기사 보기',`${a.author||''} 기자 · ${fmtDate(a.publishedAt||a.createdAt)}`);content.innerHTML=`<div class="card"><div class="eyebrow">${a.kind==='gang'?'갱단 창설':''}</div><h2 style="font-size:20px;margin:8px 0">${esc(a.title)}</h2><div class="muted">${esc(a.author||'')} 기자 · ${fmtDate(a.publishedAt||a.createdAt)}</div>${a.image?`<img src="${esc(a.image)}" style="width:100%;max-height:340px;object-fit:cover;border-radius:6px;margin-top:12px">`:''}<div class="rt-view" style="font-size:12px;line-height:1.7;color:#cfd4d8;margin-top:14px">${rtRender(a.content||'')}</div></div>`;if(a.canTakedown){const b=document.createElement('button');b.className='btn danger';b.textContent='기사 내리기';b.onclick=async()=>{if(!await ask('기사를 내릴까요?'))return;const x=await pressRpc('takedown',{id});if(x.ok){toast(x.message);state.cache.press=null;state.tab='home';render();}};$('.head-actions').appendChild(b);}railGallery();}
function railGallery(){const photos=state.gallery||[];rail.innerHTML=`<div class="rail-title">갤러리</div><div class="rail-sub">휴대폰에 저장된 최근 자료</div><div class="rail-grid">${photos.slice(0,8).map((u,i)=>`<div class="rail-card"><div class="thumb" style="background-image:url('${String(u).replace(/'/g,'%27')}')"></div><div class="cap">사진 ${i+1}</div></div>`).join('')||'<div class="empty" style="grid-column:1/-1;padding:20px">저장된 사진이 없어요.</div>'}</div>`;}


// ---------------- property ----------------
function safeImg(url){return String(url||'').replace(/["'\\\n\r]/g,'');}
function propertyPhotoGrid(photos, large=false){
  const list=(photos||[]).filter(Boolean).slice(0,3);
  if(!list.length) return `<div class="prop-photo-empty"><div class="prop-photo-icon">🏠</div><b>미리보기 사진이 없어요.</b><span>관리자가 휴대폰 갤러리 사진을 등록하면 여기에 보여요.</span></div>`;
  return `<div class="prop-photo-grid${large?' large':''}">${list.map((u,i)=>`<div class="prop-photo" style="background-image:url('${safeImg(u)}')"><span>사진 ${i+1}</span></div>`).join('')}</div>`;
}
function propertyTier(t){return ({low:'소형',mid:'중형',high:'고급',luxury:'럭셔리',executive:'펜트하우스'}[t]||t||'주택');}
function propertyMoney(m){const x=m||{};return `<div class="card" style="margin-bottom:12px"><div class="section-head"><b>내 자산</b><span>구매 결제: ${x.paymentType==='cash'?'현금':'은행'}</span></div><div class="grid three"><div><div class="muted">현금</div><div class="stat">${money(x.cash)}</div></div><div><div class="muted">은행</div><div class="stat">${money(x.bank)}</div></div><div><div class="muted">사용 가능</div><div class="stat">${money(x.payment)}</div></div></div></div>`;}
function propertyWaypoint(x){if(!x||!x.entrance)return false;post('waypoint',{x:x.entrance.x,y:x.entrance.y});toast('지도에 매물 위치를 표시했어요.');return true;}
async function propertyHome(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!viewActive(seq,role,tab))return;
  const r=await propertyRpc('list',{},true); if(!viewActive(seq,role,tab))return;
  if(!r.ok){header('부동산','매물 정보를 불러오지 못했어요.');content.innerHTML=`<div class="empty">${esc(r.error||'오류가 났어요.')}</div>`;return;}
  header('선누도 부동산','실제 GTA 맵 외관 · 개인 인테리어 · 1인 1채');
  const list=Object.values(r.list||{});
  content.innerHTML=propertyMoney(r.money)+`<div class="hero"><div><h2>오늘의 매물</h2><p>매물 사진과 주택 정보를 확인하고 구매할 수 있어요.</p></div><div class="big">🏠</div></div><div class="prop-grid-cards">${list.map(x=>`<div class="prop-card"><div class="prop-card-photo">${x.photos?.[0]?`<img src="${esc(x.photos[0])}" alt="">`:'<span>사진 없음</span>'}</div><div class="prop-card-body"><div class="prop-card-top"><b>${esc(x.label)}</b><span class="pill ${x.ownedByMe?'good':x.owned?'red':'yellow'}">${x.ownedByMe?'내 집':x.owned?'판매 완료':'매물'}</span></div><div class="muted">${esc(x.district)} · ${esc(propertyTier(x.tier))}</div><div class="prop-price">${money(x.price)}</div><div class="call-actions"><button class="mini" data-pdetail="${esc(x.id)}">상세 보기</button><button class="mini" data-pmap="${esc(x.id)}">지도</button></div></div></div>`).join('')||'<div class="empty">등록된 매물이 없어요.</div>'}</div>`;
  $$('[data-pdetail]',content).forEach(b=>b.onclick=()=>{state.cache.propertySelected=b.dataset.pdetail;state.tab='detail';render();});
  $$('[data-pmap]',content).forEach(b=>b.onclick=()=>{const x=list.find(v=>v.id===b.dataset.pmap);propertyWaypoint(x);});
  rail.innerHTML=`<div class="rail-title">부동산 안내</div><div class="rail-sub">문 잠금 · 1인 1채</div><div class="notice" style="margin-top:10px">문이 잠겨 있으면 집주인만 잠금을 해제할 수 있어요. 문이 열려 있으면 입장할 수 있어요.</div>`;
}
async function propertyDetail(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!viewActive(seq,role,tab))return;
  const id=state.cache.propertySelected; if(!id){state.tab='home';return render();}
  const r=await propertyRpc('detail',{id},true); if(!viewActive(seq,role,tab))return;
  if(!r.ok){header('매물','매물 정보를 불러오지 못했어요.');content.innerHTML=`<div class="empty">${esc(r.error||'오류가 났어요.')}</div>`;return;}
  const x=r.property; const actions=[];
  actions.push(`<button class="btn" id="pMap">지도에서 위치</button>`);
  if(x.ownedByMe){actions.push(`<button class="btn primary" id="pEnter">집 들어가기</button>`);} else if(!x.owned){actions.push(`<button class="btn primary" id="pBuy">구매하기</button>`);} else {actions.push(`<span class="pill red">이미 판매된 집이에요.</span>`);}
  header(x.label,`${esc(x.district)} · ${esc(propertyTier(x.tier))}`,actions.join(''));
  content.innerHTML=propertyMoney(r.money)+`<div class="prop-detail-hero">${propertyPhotoGrid(x.photos,true)}</div><div class="split" style="margin-top:12px"><div><div class="card"><h3>주택 정보</h3><div class="kv"><span>가격</span><b>${money(x.price)}</b></div><div class="kv"><span>지역</span><b>${esc(x.district)}</b></div><div class="kv"><span>등급</span><b>${esc(propertyTier(x.tier))}</b></div><div class="kv"><span>출입</span><b>문 잠금으로 관리</b></div></div><div class="notice" style="margin-top:10px">사진으로 매물 외관과 정보를 확인할 수 있어요. 내부 미리보기는 제공하지 않아요.</div></div><div class="detail"><div class="card"><h3>현재 상태</h3><div class="kv"><span>소유</span><b>${x.ownedByMe?'나':x.owned?'다른 시민':'미판매'}</b></div><div class="kv"><span>문</span><b>${x.ownedByMe?(x.locked?'잠김':'열림'):'집주인 설정'}</b></div><div class="kv"><span>문 상태</span><b>${x.ownedByMe?(x.locked?'잠김':'열림'):'집주인 설정'}</b></div></div></div></div>`;
  const buy=$('#pBuy'); if(buy) buy.onclick=async()=>{if(!await ask(`${x.label}을 ${money(x.price)}에 구매할까요?\n1인 1채만 소유할 수 있어요.`))return;const z=await propertyRpc('buy',{id:x.id});if(z.ok){toast(z.message||'구매했어요.');state.cache.propertySelected=x.id;state.tab='my';render();}else{toast(z.error||'구매에 실패했어요.',true);}};
  const map=$('#pMap'); if(map) map.onclick=()=>propertyWaypoint(x);
  const enter=$('#pEnter'); if(enter) enter.onclick=async()=>{const z=await propertyRpc('enter',{id:x.id});if(!z.ok)toast(z.error||'집에 들어갈 수 없어요.',true);};
  rail.innerHTML=`<div class="rail-title">매물 사진</div><div class="rail-sub">최대 ${3}장</div>${propertyPhotoGrid(x.photos)}`;
}
async function propertyMy(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!viewActive(seq,role,tab))return;
  const r=await propertyRpc('my',{},true); if(!viewActive(seq,role,tab))return;
  header('내 집','문 잠금 · 내 집 관리');
  if(!r.property){content.innerHTML='<div class="empty">아직 소유한 집이 없어요. 매물에서 집을 구매해 보세요.</div>';rail.innerHTML='<div class="rail-title">내 집</div><div class="notice" style="margin-top:10px">1인 1채만 소유할 수 있어요.</div>';return;}
  const x=r.property; state.cache.propertySelected=x.id;
  content.innerHTML=propertyMoney(r.money)+`<div class="card"><div style="display:flex;justify-content:space-between;gap:10px;align-items:flex-start"><div><h3 style="font-size:16px">${esc(x.label)}</h3><div class="muted">${esc(x.district)} · ${esc(propertyTier(x.tier))}</div></div><span class="pill ${x.locked?'red':'good'}">${x.locked?'문 잠김':'문 열림'}</span></div>${propertyPhotoGrid(x.photos,true)}<div class="call-actions" style="margin-top:10px"><button class="mini" id="pMap">지도에서 위치</button><button class="mini" id="pLock">${x.locked?'문 열기':'문 잠그기'}</button><button class="mini" id="pEnter">집 들어가기</button><button class="mini" id="pCar">차 꺼내기</button><button class="mini" id="pPark">차 넣기</button><button class="mini" id="pSell">집 판매</button></div></div><div id="pCars"></div><div class="card" style="margin-top:10px"><h3>문 잠금 안내</h3><p>문이 잠겨 있으면 집주인만 잠금을 해제할 수 있어요. 문이 열려 있으면 누구나 집에 들어갈 수 있어요.</p></div>`;
  const map=$('#pMap'); if(map) map.onclick=()=>propertyWaypoint(x);
  const lock=$('#pLock'); if(lock) lock.onclick=async()=>{const z=await propertyRpc('lock',{id:x.id});if(z.ok){toast(z.message||'문 상태를 바꿨어요.');render();}};
  const enter=$('#pEnter'); if(enter) enter.onclick=async()=>{const z=await propertyRpc('enter',{id:x.id});if(!z.ok)toast(z.error||'집에 들어갈 수 없어요.',true);};
  // 차 꺼내기: 차고에 있는 내 차 → 집 앞 도로 (집 근처 · 집 밖에서)
  const car=$('#pCar'); if(car) car.onclick=async()=>{
    const box=$('#pCars'); const z=await propertyRpc('cars'); if(!z.ok||!viewActive(seq,role,tab))return;
    const cars=z.cars||[];
    box.innerHTML=`<div class="card" style="margin-top:10px"><h3>차 꺼내기</h3><p class="muted">차고에 있는 내 차를 집 앞 가장 가까운 도로에 꺼내요. 집 근처 · 집 밖에서 쓸 수 있어요.</p>${cars.map(c=>`<div class="kv"><span>${esc(c.name)} <span class="muted">${esc(c.plate)}</span></span>${c.ok?`<button class="mini" data-take="${esc(c.plate)}">꺼내기</button>`:`<b class="muted">${esc(c.why||'')}</b>`}</div>`).join('')||'<div class="empty">내 차가 없어요.</div>'}</div>`;
    $$('[data-take]',box).forEach(b=>b.onclick=async()=>{b.disabled=true;const t=await propertyRpc('takeCar',{plate:b.dataset.take});if(t.ok){toast(t.message||'차를 꺼내는 중이에요.');box.innerHTML='';}else b.disabled=false;});
  };
  // 차 넣기: 집 앞(40m)에 세운 내 빈 차 → 차고
  const park=$('#pPark'); if(park) park.onclick=async()=>{park.disabled=true;const t=await propertyRpc('parkCar');park.disabled=false;if(t.ok)toast(t.message||'차를 넣는 중이에요.');};
  const sell=$('#pSell'); if(sell) sell.onclick=async()=>{if(!await ask(`정말 ${x.label}을 판매할까요?`))return;const z=await propertyRpc('sell',{id:x.id});if(z.ok){toast(z.message||'판매했어요.');state.tab='home';render();}};
  rail.innerHTML=`<div class="rail-title">문 상태</div><div class="notice blue" style="margin-top:10px">문: ${x.locked?'잠김':'열림'}</div><div class="notice" style="margin-top:10px">집주인만 현관에서 문을 잠그거나 열 수 있어요.</div>`;
}
// ---------------- common ----------------
document.addEventListener('click',async e=>{const card=e.target.closest('[data-article]');if(card){await showArticle(Number(card.dataset.article));}});
window.addEventListener('message',e=>{});

// state refresh after job calls / incoming
setInterval(()=>{if(root.classList.contains('hidden'))return;if(state.tab==='calls'||state.tab==='dispatch'||state.tab==='crew'||state.tab==='home'){state.cache.serviceManage=null;if(state.role==='police')state.cache.police=null;render();}},15000);
