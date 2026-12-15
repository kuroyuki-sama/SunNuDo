'use strict';
// 교통정비공사 MDT: 대시보드(공지 · 블랙리스트 현황 · 호출 · 인원) · 디스패치 · 통신 · 블랙리스트 조회
// 서버: bnd_phone H['traffic.*']

function trafDate(ts){if(!ts)return '-';const d=new Date(Number(ts)*1000);return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`;}
function trafTime(ts){if(!ts)return '';const d=new Date(Number(ts)*1000);return `${String(d.getMonth()+1).padStart(2,'0')}.${String(d.getDate()).padStart(2,'0')} ${String(d.getHours()).padStart(2,'0')}:${String(d.getMinutes()).padStart(2,'0')}`;}
function trafNum(n){return Math.floor(Number(n)||0).toLocaleString('ko-KR');}
const TRAF_REASON={taxi:['택시','taxi'],repair:['수리','repair']};

async function trafLoad(force){
  if(!force&&state.cache.trafDash)return state.cache.trafDash;
  const r=await phoneRpc('traffic.dash',{},true);
  if(r&&r.ok)state.cache.trafDash=r;
  return r;
}

// 위쪽 내 정보 줄 (얼굴 · 이름 · 근무 상태 · 직급 · 전문성 · 입사일 · 수리 · 운행 · 타이어 · 수익)
function trafHeader(title,actions=''){
  const d=state.cache.trafDash, me=d&&d.me||{};
  const ctx=state.ctx||{};
  const name=me.name||ctx.name||'직원';
  const duty=(me.onduty!=null?me.onduty:ctx.onduty);
  const stat=(k,v)=>`<div class="tp-stat"><span>${k}</span><b>${v}</b></div>`;
  appHeader.innerHTML=`<div class="tp-bar">
    <div class="tp-me"><div class="tp-face">${esc(name.slice(0,1))}</div><div><b>${esc(name)}</b><span class="${duty?'on':''}">● ${duty?'근무중':'퇴근'}</span></div></div>
    <div class="tp-title">${esc(title||'')}</div>
    <div class="tp-stats">${stat('직급',esc(me.grade||ctx.grade||'-'))}${stat('전문성',esc(me.skill||'-'))}${stat('입사일',trafDate(me.joined))}${stat('수리',trafNum(me.repair))}${stat('운행',trafNum(me.rides))}${stat('타이어',trafNum(me.tires))}${stat('수익',trafNum(me.income))}</div>
    ${actions?`<div class="head-actions">${actions}</div>`:''}
  </div>`;
}

function trafCard(icon,title,body,extra=''){
  return `<section class="tcard"><div class="tc-head"><span class="tc-ic">${icon}</span><b>${esc(title)}</b>${extra}</div><div class="tc-line"></div><div class="tc-body">${body}</div></section>`;
}

async function trafHome(seq=state.renderSeq, role=state.role, tab=state.tab){
  trafHeader('대시보드');
  const r=await trafLoad(true); if(!viewActive(seq,role,tab))return;
  if(!r||!r.ok){content.innerHTML=`<div class="empty">${esc((r&&r.error)||'정보를 불러오지 못했어요.')}</div>`;return;}
  trafHeader('대시보드');
  const ctab=state.cache.trafCallTab||'active';
  const calls=ctab==='active'?(r.calls.active||[]):(r.calls.done||[]);
  const callItem=c=>{const t=TRAF_REASON[c.reason]||[c.reasonLabel||'호출',''];return `<div class="tcall ${c.mine?'mine':''}"><div><b>호출 #${c.id}</b><span class="ttag ${t[1]}">${esc(t[0])}</span></div><div class="tcall-sub">배정: ${esc(c.worker||'배정 대기')}${ctab==='done'?` · ${c.status==='done'?'완료':c.status==='expired'?'만료':'취소'}`:''}</div></div>`;};
  const notice=r.notice?`<div class="tnotice">${esc(r.notice)}</div><div class="tmuted" style="margin-top:8px">${trafTime(r.noticeAt)}</div>`:'<div class="tempty">공지가 없습니다</div>';
  const bl=(r.blacklist||[]).length?(r.blacklist||[]).map(b=>`<div class="tbl"><b>${esc(b.name)}</b><span>${esc(b.reason)}</span></div>`).join(''):'<div class="tempty">등재된 인원이 없습니다</div>';
  const roster=(r.roster||[]).map(o=>`<div class="tmem"><i class="${o.onduty?'on':''}"></i><div><b>${esc(o.name)}</b><span>${esc(o.grade)}</span></div><em>${esc(o.zone||(o.onduty?'':'비번'))}</em></div>`).join('')||'<div class="tempty">접속한 인원이 없습니다</div>';
  const cnt=r.counts||{};
  content.innerHTML=`<div class="tgrid">
    <div class="tcol">
      ${trafCard('⚑','공지',notice,r.boss?'<button class="tc-btn" id="tNoticeEdit" title="공지 수정">✎</button>':'')}
      ${trafCard('⊘','블랙리스트 현황',bl,'<span class="tc-i" title="최근 등재 20명">ⓘ</span>')}
    </div>
    <div class="tcol">
      ${trafCard('☏','호출',`<div class="tcounts two"><div><b>${(r.calls.active||[]).length}</b><span>진행</span></div><div><b>${(r.calls.done||[]).length}</b><span>완료</span></div></div>
        <div class="ttabs"><button data-ct="active" class="${ctab==='active'?'on':''}">진행</button><button data-ct="done" class="${ctab==='done'?'on':''}">종료</button></div>
        <div class="tlist">${calls.map(callItem).join('')||'<div class="tempty">호출이 없습니다</div>'}</div>`,'<span class="tc-i" title="완료는 서버 재시작 전 최근 60건">ⓘ</span>')}
    </div>
    <div class="tcol">
      ${trafCard('👥','인원',`<div class="tcounts four"><div><b>${cnt.on||0}</b><span>근무중</span></div><div><b>${cnt.off||0}</b><span>비번</span></div><div><b>${cnt.offline||0}</b><span>오프라인</span></div><div><b>${cnt.total||0}</b><span>전체</span></div></div>
        <div class="tlist">${roster}</div>`)}
    </div>
  </div>`;
  $$('[data-ct]',content).forEach(b=>b.onclick=()=>{state.cache.trafCallTab=b.dataset.ct;trafHome();});
  const ed=$('#tNoticeEdit'); if(ed)ed.onclick=async()=>{const v=await ask('공지 내용을 적어 주세요. (비우고 확인하면 공지를 지워요)',true);if(v===false)return;const x=await phoneRpc('traffic.notice',{text:String(v||'').trim()});if(x.ok){toast('공지를 바꿨어요.');trafHome();}};
}

// 디스패치: 기존 호출 관리 화면 그대로 (수락 · 위치 · 완료)
async function trafDispatch(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!state.cache.trafDash){await trafLoad();if(!viewActive(seq,role,tab))return;}
  return jobCalls(seq,role,tab);
}

// 통신: 회사 단체 대화
async function trafComms(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!state.cache.trafDash){await trafLoad();if(!viewActive(seq,role,tab))return;}
  trafHeader('통신');
  const r=await phoneRpc('traffic.comms',{},true); if(!viewActive(seq,role,tab))return;
  if(!r.ok){content.innerHTML=`<div class="empty">${esc(r.error||'불러오지 못했어요.')}</div>`;return;}
  const list=(r.list||[]).slice().reverse();
  content.innerHTML=trafCard('💬','회사 통신',`<div class="tchat" id="tChat">${list.map(m=>`<div class="tmsg ${m.name===r.me?'me':''}"><div class="tm-h"><b>${esc(m.name)}</b><span>${esc(m.grade||'')} · ${trafTime(m.created)}</span></div><div class="tm-b">${esc(m.body)}</div></div>`).join('')||'<div class="tempty">아직 대화가 없습니다</div>'}</div>
    <div class="tsend"><input id="tSay" class="input" maxlength="280" placeholder="동료들에게 보낼 내용 (Enter)"><button class="btn primary" id="tSend">보내기</button></div>`);
  const box=$('#tChat'); if(box)box.scrollTop=box.scrollHeight;
  const send=async()=>{const v=$('#tSay').value.trim();if(!v)return;const x=await phoneRpc('traffic.say',{text:v});if(x.ok){trafComms();}};
  $('#tSend').onclick=send; $('#tSay').onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();send();}};
  setTimeout(()=>{const i=$('#tSay');if(i)i.focus();},30);
}

// 블랙리스트 조회: 이름 · 전화번호로 찾기 → 등재 (사장은 지우기)
async function trafBlacklist(seq=state.renderSeq, role=state.role, tab=state.tab){
  if(!state.cache.trafDash){await trafLoad();if(!viewActive(seq,role,tab))return;}
  trafHeader('블랙리스트 조회');
  const d=state.cache.trafDash||{}; const q=state.cache.trafQ||'';
  const res=state.cache.trafRes||[];
  content.innerHTML=`<div class="tgrid two">
    <div class="tcol">${trafCard('⊕','시민 조회',`<div class="tsend"><input id="tQ" class="input" maxlength="30" placeholder="이름 또는 전화번호" value="${esc(q)}"><button class="btn primary" id="tFind">조회</button></div>
      <div class="tlist" style="margin-top:10px">${res.map((p,i)=>`<div class="tbl"><div><b>${esc(p.name)}</b><span>${esc(fmtPhone(p.phone))}</span></div>${p.black?`<span class="ttag repair">등재됨 · ${esc(p.black.reason)}</span>`:`<button class="mini" data-add="${i}">블랙리스트 등재</button>`}</div>`).join('')||'<div class="tempty">이름이나 전화번호로 찾아 보세요</div>'}</div>`)}</div>
    <div class="tcol">${trafCard('⊘','등재 목록',(d.blacklist||[]).map(b=>`<div class="tbl"><div><b>${esc(b.name)}</b><span>${esc(fmtPhone(b.phone))} · ${esc(b.reason)} · ${esc(b.by_name)} · ${trafDate(b.created)}</span></div>${d.boss?`<button class="mini" data-del="${b.id}">지우기</button>`:''}</div>`).join('')||'<div class="tempty">등재된 인원이 없습니다</div>')}</div>
  </div>`;
  const find=async()=>{const v=$('#tQ').value.trim();state.cache.trafQ=v;const x=await phoneRpc('traffic.blSearch',{q:v});if(x.ok){state.cache.trafRes=x.list||[];trafBlacklist();}};
  $('#tFind').onclick=find; $('#tQ').onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();find();}};
  $$('[data-add]',content).forEach(b=>b.onclick=async()=>{const p=res[+b.dataset.add];const why=await askText(`${p.name} 님을 블랙리스트에 올릴까요? 사유를 적어 주세요.`);if(!why)return;const x=await phoneRpc('traffic.blAdd',{cid:p.cid,reason:why});if(x.ok){toast('블랙리스트에 올렸어요.');await trafLoad(true);find();}});
  $$('[data-del]',content).forEach(b=>b.onclick=async()=>{if(!await ask('블랙리스트에서 지울까요?'))return;const x=await phoneRpc('traffic.blRemove',{id:Number(b.dataset.del)});if(x.ok){await trafLoad(true);trafBlacklist();}});
}
