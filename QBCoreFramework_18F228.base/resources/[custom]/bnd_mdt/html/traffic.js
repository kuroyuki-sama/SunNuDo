'use strict';
// 직업 MDT 새 화면 (교통정비공사 · 경찰청 · EMS · 방송국)
//   대시보드 3칸 · 위쪽 내 정보 줄 · 통신(조직 단체 대화) · (교통) 블랙리스트 조회
// 서버: bnd_phone H['org.*'] · H['traffic.*']

const THEMED = { traffic:1, police:1, ems:1, press:1 };
const ORG_BRAND = {
  traffic:['🛠️','교통정비공사','모바일 데이터 터미널'],
  police:['🚓','선누도 경찰청','경찰 업무 단말'],
  ems:['🚑','선누도 EMS','응급 의료 단말'],
  press:['📺','선누도 방송국','보도 업무 단말'],
};
function orgThemed(role){return !!THEMED[role||state.role];}

function trafDate(ts){if(!ts)return '-';const d=new Date(Number(ts)*1000);return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`;}
function trafTime(ts){if(!ts)return '';const d=new Date(Number(ts)*1000);return `${String(d.getMonth()+1).padStart(2,'0')}.${String(d.getDate()).padStart(2,'0')} ${String(d.getHours()).padStart(2,'0')}:${String(d.getMinutes()).padStart(2,'0')}`;}
function trafNum(n){return Math.floor(Number(n)||0).toLocaleString('ko-KR');}
const TRAF_REASON={taxi:['택시','taxi'],repair:['수리','repair']};

async function orgLoad(force){
  const role=state.role, key='orgDash_'+role;
  if(!force&&state.cache[key])return state.cache[key];
  const r=await phoneRpc('org.dash',{org:role},true);
  if(r&&r.ok)state.cache[key]=r;
  return r;
}

// 위쪽 내 정보 줄
function orgStats(){
  const d=state.cache['orgDash_'+state.role]||{}, me=d.me||{}, s=me.stats||{};
  const pol=state.cache.police||{};
  switch(state.role){
    case 'traffic': return [['직급',me.grade||'-'],['전문성',me.skill||'-'],['입사일',trafDate(me.joined)],['수리',trafNum(me.repair)],['운행',trafNum(me.rides)],['타이어',trafNum(me.tires)],['수익',trafNum(me.income)]];
    case 'police': return [['직급',me.grade||'-'],['콜사인',me.callsign?('#'+me.callsign):'-'],['입사일',trafDate(me.joined)],['처리 호출',trafNum(s.calls)],['진행 출동',trafNum((pol.incidents||[]).filter(x=>x.status==='open').length)],['수배',trafNum(pol.wantedCount)],['근무 인원',trafNum((d.counts||{}).on)]];
    case 'ems': return [['직급',me.grade||'-'],['전문성',me.skill||'-'],['입사일',trafDate(me.joined)],['소생',trafNum(s.revives)],['처리 호출',trafNum(s.calls)],['수익',trafNum(s.income)]];
    case 'press': return [['직급',me.grade||'-'],['입사일',trafDate(me.joined)],['제보 처리',trafNum(s.calls)],['발행 기사',trafNum((state.cache.pressArticles||[]).length)],['근무 인원',trafNum((d.counts||{}).on)]];
  }
  return [];
}
function trafHeader(title,actions=''){
  const d=state.cache['orgDash_'+state.role], me=d&&d.me||{};
  const ctx=state.ctx||{};
  const name=me.name||ctx.name||'직원';
  const duty=(me.onduty!=null?me.onduty:ctx.onduty);
  appHeader.innerHTML=`<div class="tp-bar">
    <div class="tp-me"><div class="tp-face">${esc(name.slice(0,1))}</div><div><b>${esc(name)}</b><span class="${duty?'on':''}">● ${duty?'근무중':'퇴근'}</span></div></div>
    <div class="tp-title">${esc(title||'')}</div>
    <div class="tp-stats">${orgStats().map(([k,v])=>`<div class="tp-stat"><span>${esc(k)}</span><b>${esc(v)}</b></div>`).join('')}</div>
    ${actions?`<div class="head-actions">${actions}</div>`:''}
  </div>`;
  if(!d)orgEnsure(title,actions);
}
// 다른 탭에서 처음 열었을 때도 위쪽 정보 줄을 채워요
function orgEnsure(title,actions){
  const role=state.role;
  if(state.cache['orgLoading_'+role])return;
  state.cache['orgLoading_'+role]=true;
  orgLoad().then(()=>{state.cache['orgLoading_'+role]=false;if(state.open&&state.role===role&&state.cache['orgDash_'+role])trafHeader(title,actions);});
}

function trafCard(icon,title,body,extra=''){
  return `<section class="tcard"><div class="tc-head"><span class="tc-ic">${icon}</span><b>${esc(title)}</b>${extra}</div><div class="tc-line"></div><div class="tc-body">${body}</div></section>`;
}
function orgNoticeCard(r){
  const notice=r.notice?`<div class="tnotice">${esc(r.notice)}</div><div class="tmuted" style="margin-top:8px">${trafTime(r.noticeAt)}</div>`:'<div class="tempty">공지가 없습니다</div>';
  return trafCard('⚑','공지',notice,r.boss?'<button class="tc-btn" id="tNoticeEdit" title="공지 수정">✎</button>':'');
}
function orgRosterCard(r){
  const cnt=r.counts||{};
  const roster=(r.roster||[]).map(o=>`<div class="tmem"><i class="${o.down?'down':o.onduty?'on':''}"></i><div><b>${esc(o.name)}${o.callsign?` <small>#${esc(o.callsign)}</small>`:''}</b><span>${esc(o.grade)}${o.task?` · ${esc(o.task)}`:''}</span></div><em>${esc(o.zone||(o.onduty?'':'비번'))}</em></div>`).join('')||'<div class="tempty">접속한 인원이 없습니다</div>';
  return trafCard('👥','인원',`<div class="tcounts four"><div><b>${cnt.on||0}</b><span>근무중</span></div><div><b>${cnt.off||0}</b><span>비번</span></div><div><b>${cnt.offline||0}</b><span>오프라인</span></div><div><b>${cnt.total||0}</b><span>전체</span></div></div><div class="tlist">${roster}</div>`);
}
function orgCallsCard(r,title='호출'){
  const ctab=state.cache['orgCt_'+state.role]||'active';
  const calls=ctab==='active'?(r.calls.active||[]):(r.calls.done||[]);
  const item=c=>{const t=TRAF_REASON[c.reason]||[c.reasonLabel||'호출','red'];return `<div class="tcall ${c.mine?'mine':''}"><div><b>호출 #${c.id}</b><span class="ttag ${t[1]}">${esc(t[0])}</span></div><div class="tcall-sub">배정: ${esc(c.worker||'배정 대기')}${ctab==='done'?` · ${c.status==='done'?'완료':c.status==='expired'?'만료':'취소'}`:` · ${ago(c.at)}`}</div></div>`;};
  return trafCard('☏',title,`<div class="tcounts two"><div><b>${(r.calls.active||[]).length}</b><span>진행</span></div><div><b>${(r.calls.done||[]).length}</b><span>완료</span></div></div>
    <div class="ttabs"><button data-ct="active" class="${ctab==='active'?'on':''}">진행</button><button data-ct="done" class="${ctab==='done'?'on':''}">종료</button></div>
    <div class="tlist">${calls.map(item).join('')||'<div class="tempty">호출이 없습니다</div>'}</div>`,'<span class="tc-i" title="완료는 서버 재시작 전 최근 60건">ⓘ</span>');
}
function orgBind(){
  $$('[data-ct]',content).forEach(b=>b.onclick=()=>{state.cache['orgCt_'+state.role]=b.dataset.ct;render();});
  const ed=$('#tNoticeEdit'); if(ed)ed.onclick=async()=>{const v=await ask('공지 내용을 적어 주세요. (비우고 확인하면 공지를 지워요)',true);if(v===false)return;const x=await phoneRpc('org.notice',{org:state.role,text:String(v||'').trim()});if(x.ok){toast('공지를 바꿨어요.');render();}};
}
async function orgStart(seq,role,tab,title){
  trafHeader(title);
  const r=await orgLoad(true); if(!viewActive(seq,role,tab))return null;
  if(!r||!r.ok){content.innerHTML=`<div class="empty">${esc((r&&r.error)||'정보를 불러오지 못했어요.')}</div>`;return null;}
  trafHeader(title);
  return r;
}

// ── 교통정비공사
async function trafHome(seq=state.renderSeq, role=state.role, tab=state.tab){
  const r=await orgStart(seq,role,tab,'대시보드'); if(!r)return;
  const bl=(r.blacklist||[]).length?(r.blacklist||[]).map(b=>`<div class="tbl"><b>${esc(b.name)}</b><span>${esc(b.reason)}</span></div>`).join(''):'<div class="tempty">등재된 인원이 없습니다</div>';
  content.innerHTML=`<div class="tgrid"><div class="tcol">${orgNoticeCard(r)}${trafCard('⊘','블랙리스트 현황',bl,'<span class="tc-i" title="최근 등재 20명">ⓘ</span>')}</div><div class="tcol">${orgCallsCard(r)}</div><div class="tcol">${orgRosterCard(r)}</div></div>`;
  orgBind();
}
async function trafDispatch(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!state.cache['orgDash_'+role]){await orgLoad();if(!viewActive(seq,role,tab))return;}
  return jobCalls(seq,role,tab);
}

// ── 경찰청
async function orgPolHome(seq=state.renderSeq, role=state.role, tab=state.tab){
  state.cache.police=null;
  await loadPolice(seq, role); if(!viewActive(seq,role,tab))return;
  renderNav();   // 청장 메뉴 (권한은 불러온 뒤에 알아요)
  const r=await orgStart(seq,role,tab,'대시보드'); if(!r)return;
  const w=await phoneRpc('police.wanted',{},true); if(!viewActive(seq,role,tab))return;
  trafHeader('대시보드');
  const pol=state.cache.police||{};
  const inc=pol.incidents||[];
  const ctab=state.cache.orgCt_police||'active';
  const list=inc.filter(x=>ctab==='active'?x.status==='open':x.status!=='open');
  const wanted=(w.wanted||[]).map(x=>`<div class="tbl"><div><b>${esc(x.name||'수배 대상')}</b><span>${esc(x.reason||'')} · ${esc(String(x.minutes||''))}분</span></div>${x.x!=null?`<button class="mini" data-wx="${x.x}" data-wy="${x.y}">지도</button>`:''}</div>`).join('')||'<div class="tempty">수배 중인 인원이 없습니다</div>';
  const incItem=(e,i)=>`<div class="tcall ${e.mine?'mine':''}" data-inc="${i}"><div><b>${esc(e.title||'출동')}</b><span class="ttag ${e.status==='open'?'red':''}">${e.status==='open'?(e.tracking?'추적':'진행'):'종결'}</span></div><div class="tcall-sub">${ago(e.at)}${(e.responders||[]).length?` · 출동: ${esc(e.responders.map(x=>x.name).join(', '))}`:' · 출동 대기'}</div></div>`;
  content.innerHTML=`<div class="tgrid"><div class="tcol">${orgNoticeCard(r)}${trafCard('🎯','수배 현황',wanted,`<span class="tc-i">${(w.wanted||[]).length}명</span>`)}</div>
    <div class="tcol">${trafCard('🚨','출동',`<div class="tcounts two"><div><b>${inc.filter(x=>x.status==='open').length}</b><span>진행</span></div><div><b>${inc.filter(x=>x.status!=='open').length}</b><span>종결</span></div></div>
      <div class="ttabs"><button data-ct="active" class="${ctab==='active'?'on':''}">진행</button><button data-ct="done" class="${ctab==='done'?'on':''}">종결</button></div>
      <div class="tlist">${list.map(incItem).join('')||'<div class="tempty">출동이 없습니다</div>'}</div>`,'<span class="tc-i" title="누르면 지도에 위치">ⓘ</span>')}</div>
    <div class="tcol">${orgRosterCard(r)}</div></div>`;
  orgBind();
  $$('[data-inc]',content).forEach(el=>el.onclick=()=>{const e=list[+el.dataset.inc];if(e&&e.x!=null){post('waypoint',{x:e.x,y:e.y});toast('지도에 출동 위치를 찍었어요.');}});
  $$('[data-wx]',content).forEach(b=>b.onclick=()=>post('waypoint',{x:b.dataset.wx,y:b.dataset.wy}));
}

// ── EMS
async function orgEmsHome(seq=state.renderSeq, role=state.role, tab=state.tab){
  const r=await orgStart(seq,role,tab,'대시보드'); if(!r)return;
  const mine=(r.calls.active||[]).filter(c=>c.mine);
  const mineHtml=mine.map(c=>`<div class="tcall mine"><div><b>호출 #${c.id}</b><span class="ttag red">${esc(c.reasonLabel||'')}</span></div><div class="tcall-sub">${ago(c.at)} · 디스패치에서 위치 · 완료</div></div>`).join('')||'<div class="tempty">맡은 호출이 없습니다</div>';
  content.innerHTML=`<div class="tgrid"><div class="tcol">${orgNoticeCard(r)}${trafCard('✚','내 담당',mineHtml)}</div><div class="tcol">${orgCallsCard(r,'구조 요청')}</div><div class="tcol">${orgRosterCard(r)}</div></div>`;
  orgBind();
}

// ── 방송국
async function orgPressHome(seq=state.renderSeq, role=state.role, tab=state.tab){
  const p=await pressInit(seq, role); if(!viewActive(seq,role,tab))return;
  const r=await orgStart(seq,role,tab,'대시보드'); if(!r)return;
  const arts=(p&&p.articles)||[];
  const artHtml=arts.slice(0,12).map(a=>`<div class="tbl"><div><b>${esc(a.title)}</b><span>${esc(a.author||'')} 기자 · ${fmtDate(a.publishedAt||a.createdAt)}</span></div></div>`).join('')||'<div class="tempty">실린 기사가 없습니다</div>';
  content.innerHTML=`<div class="tgrid"><div class="tcol">${orgNoticeCard(r)}${trafCard('📰','최근 발행 기사',`<div class="tlist">${artHtml}</div>`,`<span class="tc-i">${esc((p&&p.paper)||'선누도 일보')}</span>`)}</div><div class="tcol">${orgCallsCard(r,'제보 · 취재 요청')}</div><div class="tcol">${orgRosterCard(r)}</div></div>`;
  orgBind();
}

// ── 통신 (조직 단체 대화)
async function trafComms(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!state.cache['orgDash_'+role]){await orgLoad();if(!viewActive(seq,role,tab))return;}
  trafHeader('통신');
  const r=await phoneRpc('org.comms',{org:role},true); if(!viewActive(seq,role,tab))return;
  if(!r.ok){content.innerHTML=`<div class="empty">${esc(r.error||'불러오지 못했어요.')}</div>`;return;}
  const list=(r.list||[]).slice().reverse();
  const brand=(ORG_BRAND[role]||[])[1]||'조직';
  content.innerHTML=trafCard('💬',`${brand} 통신`,`<div class="tchat" id="tChat">${list.map(m=>`<div class="tmsg ${m.name===r.me?'me':''}"><div class="tm-h"><b>${esc(m.name)}</b><span>${esc(m.grade||'')} · ${trafTime(m.created)}</span></div><div class="tm-b">${esc(m.body)}</div></div>`).join('')||'<div class="tempty">아직 대화가 없습니다</div>'}</div>
    <div class="tsend"><input id="tSay" class="input" maxlength="280" placeholder="동료들에게 보낼 내용 (Enter)"><button class="btn primary" id="tSend">보내기</button></div>`);
  const box=$('#tChat'); if(box)box.scrollTop=box.scrollHeight;
  const send=async()=>{const v=$('#tSay').value.trim();if(!v)return;const x=await phoneRpc('org.say',{org:role,text:v});if(x.ok){trafComms();}};
  $('#tSend').onclick=send; $('#tSay').onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();send();}};
  setTimeout(()=>{const i=$('#tSay');if(i)i.focus();},30);
}

// ── 교통: 블랙리스트 조회
async function trafBlacklist(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!state.cache.orgDash_traffic){await orgLoad();if(!viewActive(seq,role,tab))return;}
  trafHeader('블랙리스트 조회');
  const d=state.cache.orgDash_traffic||{}; const q=state.cache.trafQ||'';
  const res=state.cache.trafRes||[];
  content.innerHTML=`<div class="tgrid two">
    <div class="tcol">${trafCard('⊕','시민 조회',`<div class="tsend"><input id="tQ" class="input" maxlength="30" placeholder="이름 또는 전화번호" value="${esc(q)}"><button class="btn primary" id="tFind">조회</button></div>
      <div class="tlist" style="margin-top:10px">${res.map((p,i)=>`<div class="tbl"><div><b>${esc(p.name)}</b><span>${esc(fmtPhone(p.phone))}</span></div>${p.black?`<span class="ttag repair">등재됨 · ${esc(p.black.reason)}</span>`:`<button class="mini" data-add="${i}">블랙리스트 등재</button>`}</div>`).join('')||'<div class="tempty">이름이나 전화번호로 찾아 보세요</div>'}</div>`)}</div>
    <div class="tcol">${trafCard('⊘','등재 목록',(d.blacklist||[]).map(b=>`<div class="tbl"><div><b>${esc(b.name)}</b><span>${esc(fmtPhone(b.phone))} · ${esc(b.reason)} · ${esc(b.by_name)} · ${trafDate(b.created)}</span></div>${d.boss?`<button class="mini" data-del="${b.id}">지우기</button>`:''}</div>`).join('')||'<div class="tempty">등재된 인원이 없습니다</div>')}</div>
  </div>`;
  const find=async()=>{const v=$('#tQ').value.trim();state.cache.trafQ=v;const x=await phoneRpc('traffic.blSearch',{q:v});if(x.ok){state.cache.trafRes=x.list||[];trafBlacklist();}};
  $('#tFind').onclick=find; $('#tQ').onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();find();}};
  $$('[data-add]',content).forEach(b=>b.onclick=async()=>{const p=res[+b.dataset.add];const why=await askText(`${p.name} 님을 블랙리스트에 올릴까요? 사유를 적어 주세요.`);if(!why)return;const x=await phoneRpc('traffic.blAdd',{cid:p.cid,reason:why});if(x.ok){toast('블랙리스트에 올렸어요.');await orgLoad(true);find();}});
  $$('[data-del]',content).forEach(b=>b.onclick=async()=>{if(!await ask('블랙리스트에서 지울까요?'))return;const x=await phoneRpc('traffic.blRemove',{id:Number(b.dataset.del)});if(x.ok){await orgLoad(true);trafBlacklist();}});
}


// ── 경찰청 + EMS 합동 채팅 (서버: bnd_phone org.comms / org.say · org = 'joint')
async function jointComms(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!state.cache['orgDash_'+role]){await orgLoad();if(!viewActive(seq,role,tab))return;}
  trafHeader('합동 채팅');
  const r=await phoneRpc('org.comms',{org:'joint'},true); if(!viewActive(seq,role,tab))return;
  if(!r.ok){content.innerHTML=`<div class="empty">${esc(r.error||'불러오지 못했어요.')}</div>`;return;}
  const list=(r.list||[]).slice().reverse();
  const tag=g=>String(g||'').startsWith('경찰')?'<span class="ttag" style="background:#2d63d8;color:#fff">경찰</span>':String(g||'').startsWith('EMS')?'<span class="ttag" style="background:#d93636;color:#fff">EMS</span>':'';
  content.innerHTML=trafCard('🤝','경찰청 · EMS 합동 채팅',`<div class="tchat" id="tChat">${list.map(m=>`<div class="tmsg ${m.name===r.me?'me':''}"><div class="tm-h">${tag(m.grade)} <b>${esc(m.name)}</b><span>${esc(String(m.grade||'').replace(/^(경찰|EMS) · /,''))} · ${trafTime(m.created)}</span></div><div class="tm-b">${esc(m.body)}</div></div>`).join('')||'<div class="tempty">아직 대화가 없습니다 · 경찰과 EMS 가 함께 보는 채팅이에요</div>'}</div>
    <div class="tsend"><input id="tSay" class="input" maxlength="280" placeholder="경찰 · EMS 모두에게 보낼 내용 (Enter)"><button class="btn primary" id="tSend">보내기</button></div>`);
  const box=$('#tChat'); if(box)box.scrollTop=box.scrollHeight;
  const send=async()=>{const v=$('#tSay').value.trim();if(!v)return;const x=await phoneRpc('org.say',{org:'joint',text:v});if(x.ok){jointComms();}};
  $('#tSend').onclick=send; $('#tSay').onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();send();}};
  setTimeout(()=>{const i=$('#tSay');if(i)i.focus();},30);
}
