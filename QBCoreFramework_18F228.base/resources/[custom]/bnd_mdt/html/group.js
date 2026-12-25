'use strict';
// ───────── 그룹 MDT (봉누도2식: 갱단 · 사업체 공통) ─────────
// 서버: bnd_group (groupRpc). app.js 의 header · content · rail · toast · esc · money · ago · fmtDate 를 같이 써요.

function groupRpc(name, data = {}, quiet = false) {
  return post('groupRpc', { name, data }).then(r => { if (!r.ok && !quiet) toast(r.error || '처리하지 못했어요.', true); return r; });
}
// 사업체 MDT = 경찰 · EMS 와 같은 화면 (왼쪽 메뉴 묶음 · 위쪽 내 정보 줄 · 청록색)
function grpBiz() { return state.role === 'group' && state.ctx && state.ctx.groupKind === 'business'; }
function bizHeader(title, actions = '') {
  const g = state.cache.group, ctx = state.ctx || {};
  const name = ctx.name || '직원';
  const duty = !!(g && g.me && g.me.duty);
  const stats = g ? [['직원', `${g.count}/${g.max}`], ['근무중', String(g.members.filter(m => m.duty).length)], ['접속', String(g.members.filter(m => m.online).length)]].concat(g.account ? [['공용 계좌', money(g.balance)]] : []) : [];
  appHeader.innerHTML = `<div class="tp-bar">
    <div class="tp-me"><div class="tp-face">${esc(name.slice(0, 1))}</div><div><b>${esc(name)}</b><span class="${duty ? 'on' : ''}">● ${g ? esc(g.me.rankName || '') + ' · ' : ''}${duty ? '근무중' : '근무 아님'}</span></div></div>
    <div class="tp-title">${esc(title || '')}</div>
    <div class="tp-stats">${stats.map(([k, v]) => `<div class="tp-stat"><span>${esc(k)}</span><b>${esc(v)}</b></div>`).join('')}</div>
    ${actions ? `<div class="head-actions">${actions}</div>` : ''}
  </div>`;
  if (g && g.label) { const sb = $('#sideBrand b'); if (sb) sb.textContent = g.label; }
  if (!g && !state.cache.bizHdrLoading) {
    state.cache.bizHdrLoading = true;
    const seq = state.renderSeq, role = state.role;
    grpLoad(seq, role).then(x => { state.cache.bizHdrLoading = false; if (x && state.open && grpBiz()) { bizHeader(title, actions); renderNav(); } });
  }
}
async function grpLoad(seq, role, force) {
  if (!force && state.cache.group) return state.cache.group;
  const r = await groupRpc('overview', {}, true);
  if (!viewActive(seq, role)) return null;
  if (r.ok) {
    state.cache.group = r;
    $('#roleLabel').textContent = r.label;
    const d = grpHasDuty(r);
    $('#meGrade').textContent = d ? `${r.me.rankName} · ${r.me.duty ? '근무 중' : '근무 아님'}` : (r.me.rankName || '구성원');
    $('#dutyPill').textContent = d ? (r.me.duty ? '근무 중' : '근무 아님') : grpType(r);
    $('#dutyPill').className = 'pill ' + ((!d || r.me.duty) ? 'good' : '');
  } else {
    content.innerHTML = `<div class="empty">${esc(r.error || '그룹 정보를 불러오지 못했어요.')}</div>`;
  }
  return r.ok ? r : null;
}
function grpNavAllowed(tab) {
  const g = state.cache.group; if (!g) return tab !== 'hr' && tab !== 'admin' && tab !== 'account' && tab !== 'cook' && tab !== 'salvage';
  if (tab === 'cook' || tab === 'deliv') return g.cook === true;
  if (tab === 'salvage') return g.salvage === true;
  if (tab === 'hr') return g.perms.hire || g.perms.fire || g.perms.rank;
  if (tab === 'admin') return g.perms.admin;
  if (tab === 'account') return g.account !== false;
  return true;
}
function grpOnUpdate(kind) {
  if (kind === 'chat') { if (state.tab === 'chat') render(); return; }
  state.cache.group = null;
  if (['home', 'members', 'notice'].includes(state.tab)) render();
}
// 갱단은 근무가 없어요 (사업체만 근무 시작 · 끝)
function grpHasDuty(g) { return g && g.type !== 'gang'; }
function grpType(g) { return g.type === 'gang' ? '갱단' : g.type === 'illegal' ? '불법 사업체' : '사업체'; }
function grpRail(g) {
  const on = g.members.filter(m => m.online).length, duty = g.members.filter(m => m.duty).length;
  rail.innerHTML = `<div class="rail-title">${esc(g.emoji ? g.emoji + ' ' : '')}${esc(g.label)}</div><div class="rail-sub">${grpType(g)} · 최대 ${g.max}명</div>
    <div class="grid" style="margin-top:10px;grid-template-columns:1fr 1fr">
      <div class="card"><div class="stat">${g.count}<span class="muted">/${g.max}</span></div><div class="muted">구성원</div></div>
      <div class="card"><div class="stat">${on}</div><div class="muted">접속</div></div>
      ${grpHasDuty(g) ? `<div class="card"><div class="stat">${duty}</div><div class="muted">근무 중</div></div>` : ''}
      <div class="card"><div class="stat" style="font-size:16px">${g.rate}%</div><div class="muted">수익 입금</div></div>
    </div>
    ${g.account ? `<div class="card" style="margin-top:8px"><div class="muted">공용 계좌</div><div class="stat" style="font-size:19px">${money(g.balance)}</div></div>` : ''}
    <div class="notice" style="margin-top:10px">권한은 화면이 아니라 서버에서 다시 확인해요. 내 권한: ${Object.keys(g.perms).filter(k => g.perms[k] && g.permLabels[k]).map(k => g.permLabels[k]).join(' · ') || '일반 구성원'}</div>`;
}
const memberPill = m => (m.duty && grpHasDuty(state.cache.group)) ? '<span class="pill good">근무 중</span>' : m.online ? '<span class="pill blue">접속</span>' : '<span class="pill">미접속</span>';

// 내 정보 (대시보드)
async function grpHome(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role); if (!g || !viewActive(seq, role, tab)) return;
  renderNav();
  header(`${g.emoji ? g.emoji + ' ' : ''}${g.label}`, `${grpType(g)} MDT · ${g.me.rankName} ${g.me.name}`,
    grpHasDuty(g) ? `<button class="btn ${g.me.duty ? 'danger' : 'primary'}" id="gDuty">${g.me.duty ? '근무 끝내기' : '근무 시작'}</button>` : '');
  const n = g.notices.slice().reverse();
  content.innerHTML = `<div class="hero"><div><h2>내 정보</h2><p>${esc(g.me.rankName)} · ${esc(g.me.name)}<br>가입 ${fmtDate(g.me.joined)}${grpHasDuty(g) ? (g.me.duty ? ' · 지금 근무 중이에요.' : ' · 지금 근무 중이 아니에요.') : ''}</p></div><div class="big">${esc(g.emoji || (g.type === 'business' ? '🏪' : '👥'))}</div></div>
    <div class="grid three" style="margin-top:12px">
      <div class="card"><div class="muted">내 계급</div><div style="font-size:15px;font-weight:800;margin-top:5px">${esc(g.me.rankName)}</div></div>
      <div class="card"><div class="muted">구성원</div><div class="stat">${g.count}<span class="muted"> / ${g.max}</span></div></div>
      ${g.account ? `<div class="card"><div class="muted">공용 계좌</div><div style="font-size:16px;font-weight:800;margin-top:5px">${money(g.balance)}</div></div>` : `<div class="card"><div class="muted">접속 중</div><div class="stat">${g.members.filter(m => m.online).length}</div></div>`}
    </div>
    <div class="section"><div class="section-head"><b>최근 공지</b><span><button class="mini" data-go="notice">전체 보기</button></span></div>
      ${n.length ? n.map(x => `<div class="call"><div class="call-title">📢 ${esc(x.title)}</div><div class="call-sub">${esc(x.by)} · ${ago(x.at)}</div><div class="call-body">${esc(x.body)}</div></div>`).join('') : '<div class="empty">아직 공지가 없어요.</div>'}</div>
    <div class="section"><div class="section-head"><b>${grpHasDuty(g) ? '지금 근무 중' : '지금 접속 중'}</b><span>${grpHasDuty(g) ? g.members.filter(m => m.duty).length : g.members.filter(m => m.online).length}명</span></div>
      <div class="grid">${g.members.filter(m => m.online).map(m => `<div class="card"><b>${esc(m.name)}</b><div class="muted">${esc(m.rankName)}</div><div style="margin-top:6px">${memberPill(m)}</div></div>`).join('') || '<div class="empty" style="grid-column:1/-1">접속한 구성원이 없어요.</div>'}</div></div>
    ${g.me.rankName && !g.perms.boss ? `<div class="section"><button class="btn danger" id="gLeave">${g.type === 'business' ? '퇴사하기' : '그룹 나가기'}</button></div>` : ''}
    ${g.type === 'business' && g.perms.boss ? `<div class="section"><button class="btn danger" id="gClose">폐업하기</button><div class="muted" style="margin-top:6px">직원이 모두 빠지고 사업장이 다시 매물로 나와요.${g.balance > 0 ? ' 공용 계좌 잔액은 사장 계좌로 옮겨져요.' : ''}</div></div>` : ''}`;
  if ($('#gDuty')) $('#gDuty').onclick = async () => { const r = await groupRpc('duty'); if (r.ok) { toast(r.duty ? '근무를 시작했어요.' : '근무를 끝냈어요.'); state.cache.group = null; render(); } };
  $$('[data-go]', content).forEach(b => b.onclick = () => { state.tab = b.dataset.go; render(); });
  const cl = $('#gClose'); if (cl) cl.onclick = async () => { if (!await ask(`${g.label}을(를) 폐업할까요? 되돌릴 수 없어요.`)) return; const r = await groupRpc('dissolve'); if (r.ok) { toast('폐업했어요.'); close(); } };
  const lv = $('#gLeave'); if (lv) lv.onclick = async () => { if (!await ask(`${g.label}에서 나갈까요?`)) return; const r = await groupRpc('leave'); if (r.ok) { toast('그룹에서 나왔어요.'); close(); } };
  grpRail(g);
}

// 구성원
async function grpMembers(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role, true); if (!g || !viewActive(seq, role, tab)) return;
  header('그룹 구성원', grpHasDuty(g) ? '구성원의 계급 · 접속 · 근무 상태를 확인해요.' : '구성원의 계급 · 접속 상태를 확인해요.');
  content.innerHTML = `<table class="table"><thead><tr><th>이름</th><th>계급</th><th>상태</th><th>연락처</th><th>가입</th></tr></thead><tbody>${g.members.map(m => `<tr>
    <td><b>${esc(m.name)}</b>${m.me ? ' <span class="pill good">나</span>' : ''}</td><td>${m.boss ? '👑 ' : ''}${esc(m.rankName)}</td><td>${memberPill(m)}</td>
    <td>${m.phone ? esc(fmtPhone(m.phone)) : '-'}</td><td class="muted">${fmtDate(m.joined).slice(0, 10)}</td></tr>`).join('')}</tbody></table>`;
  grpRail(g);
}

// 공지 사항 (사장 · 간부만 작성)
async function grpNotice(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role); if (!g || !viewActive(seq, role, tab)) return;
  const r = await groupRpc('notices', {}, true); if (!viewActive(seq, role, tab)) return;
  header('공지 사항', '모든 구성원이 볼 수 있어요. 작성은 사장 · 간부(공지 권한)만 해요.', g.perms.notice ? '<button class="btn primary" id="gNew">공지 쓰기</button>' : '');
  const list = (r.list || []).slice().reverse();
  content.innerHTML = `<div id="gForm"></div>` + (list.length ? list.map(x => `<div class="call"><div class="call-head"><div class="call-ic">📢</div><div style="flex:1"><div class="call-title">${esc(x.title)}</div><div class="call-sub">${esc(x.by)} · ${fmtDate(x.at)}</div></div>${g.perms.notice ? `<button class="mini" data-del="${x.id}">삭제</button>` : ''}</div><div class="call-body" style="white-space:pre-wrap">${esc(x.body)}</div></div>`).join('') : '<div class="empty">아직 공지가 없어요.</div>');
  const nb = $('#gNew'); if (nb) nb.onclick = () => grpWriteForm('공지 쓰기', false, async (t, b) => { const x = await groupRpc('notice.add', { title: t, body: b }); if (x.ok) { toast('공지를 올렸어요.'); state.cache.group = null; render(); } });
  $$('[data-del]', content).forEach(b => b.onclick = async () => { if (!await ask('이 공지를 지울까요?')) return; await groupRpc('notice.del', { id: +b.dataset.del }); render(); });
  grpRail(g);
}
function grpWriteForm(title, withAnon, onSubmit) {
  const f = $('#gForm'); if (!f) return;
  f.innerHTML = `<div class="card" style="margin-bottom:12px"><h3>${esc(title)}</h3>
    <div class="label">제목</div><input class="input" id="gT" maxlength="60">
    <div class="label">내용</div><textarea class="textarea" id="gB" maxlength="1500" style="min-height:120px"></textarea>
    <div class="call-actions">${withAnon ? '<label class="muted" style="display:flex;align-items:center;gap:6px;margin-right:auto"><input type="checkbox" id="gA"> 익명으로 쓰기</label>' : ''}<button class="btn" id="gX">취소</button><button class="btn primary" id="gS">올리기</button></div></div>`;
  $('#gX').onclick = () => f.innerHTML = '';
  $('#gS').onclick = () => { const t = $('#gT').value.trim(), b = $('#gB').value.trim(); if (t.length < 2 || b.length < 2) return toast('제목과 내용을 적어 주세요.', true); onSubmit(t, b, withAnon && $('#gA').checked); };
  $('#gT').focus();
}

// 사내 게시판 (익명 가능 · 댓글)
async function grpBoard(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role); if (!g || !viewActive(seq, role, tab)) return;
  const r = await groupRpc('posts', {}, true); if (!viewActive(seq, role, tab)) return;
  header('사내 게시판', '모든 구성원이 쓸 수 있어요. 익명으로도 쓸 수 있어요.', '<button class="btn primary" id="gNew">글쓰기</button>');
  const list = r.list || [];
  const open = state.cache.grpPostOpen;
  content.innerHTML = `<div id="gForm"></div>` + (list.length ? list.map(p => `<div class="article" data-id="${p.id}" style="margin-bottom:8px">
      <div style="display:flex;justify-content:space-between;gap:8px"><div class="title">${esc(p.title)}</div>${p.canDel ? `<button class="mini" data-del="${p.id}">삭제</button>` : ''}</div>
      <div class="meta">${p.anon ? '🕶 익명' : esc(p.by)} · ${ago(p.at)} · 댓글 ${p.comments.length}</div>
      ${open === p.id ? `<div class="excerpt" style="white-space:pre-wrap;font-size:11px">${esc(p.body)}</div>
        <div style="margin-top:10px">${p.comments.map(c => `<div class="kv"><span>${esc(c.by)}</span><b style="font-weight:500">${esc(c.text)}</b></div>`).join('')}</div>
        <div class="call-actions"><input class="input" data-c="${p.id}" placeholder="댓글" maxlength="300" style="flex:1"><label class="muted" style="display:flex;align-items:center;gap:4px"><input type="checkbox" data-ca="${p.id}"> 익명</label><button class="mini" data-cs="${p.id}">등록</button></div>`
      : `<div class="excerpt">${esc(p.body.slice(0, 90))}${p.body.length > 90 ? '…' : ''}</div>`}
    </div>`).join('') : '<div class="empty">아직 글이 없어요. 첫 글을 남겨 보세요.</div>');
  $('#gNew').onclick = () => grpWriteForm('글쓰기', true, async (t, b, anon) => { const x = await groupRpc('post.add', { title: t, body: b, anon }); if (x.ok) { toast(anon ? '익명으로 올렸어요.' : '글을 올렸어요.'); render(); } });
  $$('.article', content).forEach(a => a.onclick = e => { if (e.target.closest('button,input,label')) return; const id = +a.dataset.id; state.cache.grpPostOpen = open === id ? null : id; render(); });
  $$('[data-del]', content).forEach(b => b.onclick = async () => { if (!await ask('이 글을 지울까요?')) return; await groupRpc('post.del', { id: +b.dataset.del }); render(); });
  $$('[data-cs]', content).forEach(b => b.onclick = async () => { const id = +b.dataset.cs; const t = $(`[data-c="${id}"]`, content).value.trim(); if (!t) return; const x = await groupRpc('post.comment', { id, text: t, anon: $(`[data-ca="${id}"]`, content).checked }); if (x.ok) render(); });
  grpRail(g);
}

// 전체 채팅방
async function grpChat(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role); if (!g || !viewActive(seq, role, tab)) return;
  const r = await groupRpc('chat', {}, true); if (!viewActive(seq, role, tab)) return;
  header('전체 채팅방', `${g.label} 구성원 모두가 있는 방이에요.`);
  const keep = $('#gMsg') ? $('#gMsg').value : '';
  content.innerHTML = `<div id="gChat" style="display:flex;flex-direction:column;gap:6px;min-height:calc(100% - 60px)">${(r.list || []).map(c => `<div style="align-self:${c.mine ? 'flex-end' : 'flex-start'};max-width:70%">
      ${c.mine ? '' : `<div class="muted" style="margin:0 0 2px 4px">${esc(c.name)}</div>`}
      <div style="background:${c.mine ? 'rgba(138,79,214,.28)' : '#1d2125'};border:1px solid ${c.mine ? 'rgba(138,79,214,.45)' : '#2d3338'};border-radius:10px;padding:8px 11px;font-size:12px;white-space:pre-wrap">${esc(c.text)}</div>
      <div class="muted" style="margin:2px 4px;text-align:${c.mine ? 'right' : 'left'}">${ago(c.at)}</div></div>`).join('') || '<div class="empty">첫 메시지를 남겨 보세요.</div>'}</div>
    <div style="position:sticky;bottom:-22px;background:#111417;padding:10px 0;display:flex;gap:8px;margin-top:10px"><input class="input" id="gMsg" maxlength="300" placeholder="메시지 (Enter 로 보내기)"><button class="btn primary" id="gSend" style="white-space:nowrap">보내기</button></div>`;
  const inp = $('#gMsg'); inp.value = keep; inp.focus();
  const send = async () => { const t = inp.value.trim(); if (!t) return; inp.value = ''; const x = await groupRpc('chat.send', { text: t }); if (x.ok) render(); };
  $('#gSend').onclick = send;
  inp.onkeydown = e => { if (e.key === 'Enter') { e.preventDefault(); send(); } };
  content.scrollTop = content.scrollHeight;
  grpRail(g);
}

// 공용 계좌
async function grpAccount(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role); if (!g || !viewActive(seq, role, tab)) return;
  const r = await groupRpc('account', {}, true); if (!viewActive(seq, role, tab) || !r.ok) return;
  header('공용 계좌', r.disabled ? '공용 계좌 기능은 꺼졌어요. 남은 잔액만 출금할 수 있어요.' : `구성원이 번 돈의 ${r.rate}%가 자동으로 들어와요. 현금 · 예금 모두 입금할 수 있어요.`);
  const kind = { in: ['입금', 'good'], out: ['출금', 'red'], auto: ['자동 입금', 'blue'] };
  content.innerHTML = `<div class="hero"><div><h2>잔액</h2><p>수익 자동 입금 비율 <b>${r.rate}%</b> · ${r.canManage ? '비율 변경 · 출금을 할 수 있어요.' : '비율 변경 · 출금은 사장(권한자)만 해요.'}</p></div><div class="big">${money(r.balance)}</div></div>
    <div class="grid" style="margin-top:12px">
      <div class="card"><h3>입금하기</h3><div class="call-actions"><input class="input" id="gDep" type="number" min="1" placeholder="금액"><select class="select" id="gFrom" style="width:110px"><option value="cash">현금</option><option value="bank">예금</option></select><button class="btn primary" id="gDepGo">입금</button></div></div>
      ${r.canManage ? `<div class="card"><h3>출금하기</h3><div class="call-actions"><input class="input" id="gWd" type="number" min="1" placeholder="금액"><select class="select" id="gTo" style="width:110px"><option value="cash">현금으로</option><option value="bank">예금으로</option></select><button class="btn danger" id="gWdGo">출금</button></div></div>
      <div class="card"><h3>수익 입금 비율</h3><div class="call-actions"><input type="range" id="gRate" min="0" max="${r.maxRate}" value="${r.rate}" style="flex:1"><b id="gRateV" style="min-width:44px;text-align:right">${r.rate}%</b><button class="btn" id="gRateGo">저장</button></div><div class="muted">일 · 범죄로 번 돈에서 자동으로 떼어 넣어요 (환불 · 보증금 제외).</div></div>` : ''}
    </div>
    <div class="section"><div class="section-head"><b>입출금 내역</b><span>최근 ${r.ledger.length}건</span></div>
    <table class="table"><thead><tr><th>시간</th><th>구분</th><th>금액</th><th>누가</th><th>내용</th><th>잔액</th></tr></thead><tbody>${r.ledger.map(l => `<tr><td class="muted">${fmtDate(l.at)}</td><td><span class="pill ${kind[l.kind]?.[1] || ''}">${kind[l.kind]?.[0] || l.kind}</span></td><td><b>${l.kind === 'out' ? '-' : '+'}${money(l.amount)}</b></td><td>${esc(l.by)}</td><td>${esc(l.note || '')}</td><td class="muted">${money(l.balance)}</td></tr>`).join('') || '<tr><td colspan="6" class="muted">아직 내역이 없어요.</td></tr>'}</tbody></table></div>`;
  $('#gDepGo').onclick = async () => { const a = +$('#gDep').value; if (!a) return; const x = await groupRpc('account.deposit', { amount: a, from: $('#gFrom').value }); if (x.ok) { toast(`${money(a)}을 넣었어요.`); state.cache.group = null; render(); } };
  if (r.canManage) {
    $('#gRate').oninput = e => $('#gRateV').textContent = e.target.value + '%';
    $('#gRateGo').onclick = async () => { const x = await groupRpc('account.rate', { rate: +$('#gRate').value }); if (x.ok) { toast('입금 비율을 바꿨어요.'); state.cache.group = null; render(); } };
    $('#gWdGo').onclick = async () => { const a = +$('#gWd').value; if (!a) return; if (!await ask(`${money(a)}을 출금할까요?`)) return; const x = await groupRpc('account.withdraw', { amount: a, to: $('#gTo').value }); if (x.ok) { toast('출금했어요.'); state.cache.group = null; render(); } };
  }
  grpRail(g);
}

// 인사 관리 (고용 · 직급 변경 · 해고)
async function grpHr(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role, true); if (!g || !viewActive(seq, role, tab)) return;
  if (!grpNavAllowed('hr')) { state.tab = 'home'; return render(); }
  header('인사 관리', `구성원 ${g.count}/${g.max}명 · 고용은 상대가 [Y]를 눌러야 들어와요.`);
  let players = [];
  if (g.perms.hire) { const p = await groupRpc('players', {}, true); if (!viewActive(seq, role, tab)) return; players = p.list || []; }
  const rankOpts = sel => g.ranks.filter(r => !r.boss).map(r => `<option value="${r.id}" ${r.id === sel ? 'selected' : ''}>${esc(r.name)}</option>`).join('');
  content.innerHTML = (g.perms.hire ? `<div class="card"><h3>고용하기</h3><p>소속이 없는 접속 중인 사람만 보여요.${g.type === 'gang' ? ' 갱단은 평판이 악명 이하인 사람만 들어올 수 있어요.' : ''}</p>
      <div class="call-actions"><select class="select" id="gHire" style="flex:1">${players.map(p => `<option value="${p.id}">${esc(p.name)} (PID ${p.id})</option>`).join('') || '<option value="">고용할 수 있는 사람이 없어요</option>'}</select><button class="btn primary" id="gHireGo" ${players.length && g.count < g.max ? '' : 'disabled'}>고용 제안</button></div></div>` : '') +
    `<div class="section"><div class="section-head"><b>구성원 관리</b><span>${g.count}명</span></div><table class="table"><thead><tr><th>이름</th><th>계급</th><th>상태</th><th>관리</th></tr></thead><tbody>${g.members.map(m => `<tr>
      <td><b>${esc(m.name)}</b></td>
      <td>${m.boss || !g.perms.rank ? `${m.boss ? '👑 ' : ''}${esc(m.rankName)}` : `<select class="select" data-rank="${m.cid}" style="width:140px">${rankOpts(m.rank)}</select>`}</td>
      <td>${memberPill(m)}</td>
      <td>${!m.boss && !m.me && g.perms.fire ? `<button class="mini" data-fire="${m.cid}" style="color:#ffb3bc">해고</button>` : ''}</td></tr>`).join('')}</tbody></table></div>`;
  const hb = $('#gHireGo'); if (hb) hb.onclick = async () => { const t = +$('#gHire').value; if (!t) return; const x = await groupRpc('hire', { target: t }); if (x.ok) toast('고용 제안을 보냈어요. 상대가 [Y]를 누르면 들어와요.'); };
  $$('[data-rank]', content).forEach(s => s.onchange = async () => { const x = await groupRpc('member.rank', { cid: s.dataset.rank, rank: s.value }); if (x.ok) toast('계급을 바꿨어요.'); state.cache.group = null; render(); });
  $$('[data-fire]', content).forEach(b => b.onclick = async () => { const m = g.members.find(x => x.cid === b.dataset.fire); if (!await ask(`${m.name} 님을 내보낼까요?`)) return; const x = await groupRpc('member.fire', { cid: m.cid }); if (x.ok) { toast('내보냈어요.'); state.cache.group = null; render(); } });
  grpRail(g);
}

// 관리자 (계급 · 권한 · 이모지 · 기록)
async function grpAdmin(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role, true); if (!g || !viewActive(seq, role, tab)) return;
  if (!g.perms.admin) { state.tab = 'home'; return render(); }
  const lg = await groupRpc('log', {}, true); if (!viewActive(seq, role, tab)) return;
  header('관리자', '계급 이름 · 계급별 권한 · 이름표 이모지 · 변경 기록을 관리해요.', '<button class="btn primary" id="gSave">계급 저장</button>');
  const keys = Object.keys(g.permLabels);
  const ranks = state.cache.grpRanks || JSON.parse(JSON.stringify(g.ranks));
  state.cache.grpRanks = ranks;
  const draw = () => {
    content.innerHTML = `<div class="card"><h3>계급표 <span class="muted">(위가 높은 계급 · 최대 8개)</span></h3>
      <table class="table"><thead><tr><th>순서</th><th>이름</th>${keys.map(k => `<th>${esc(g.permLabels[k])}</th>`).join('')}<th></th></tr></thead><tbody>${ranks.map((r, i) => `<tr>
        <td>${r.boss ? '👑' : `<button class="mini" data-up="${i}" ${i <= 1 ? 'disabled' : ''}>▲</button><button class="mini" data-dn="${i}" ${i >= ranks.length - 1 ? 'disabled' : ''}>▼</button>`}</td>
        <td><input class="input" data-name="${i}" value="${esc(r.name)}" maxlength="16" style="width:130px"></td>
        ${keys.map(k => `<td>${r.boss ? '✔' : `<input type="checkbox" data-p="${i}" data-k="${k}" ${r.perms && r.perms[k] ? 'checked' : ''}>`}</td>`).join('')}
        <td>${r.boss ? '' : `<button class="mini" data-rm="${i}">삭제</button>`}</td></tr>`).join('')}</tbody></table>
      <div class="call-actions"><button class="btn" id="gAdd" ${ranks.length >= 8 ? 'disabled' : ''}>계급 추가</button><span class="muted" style="margin-left:auto">지운 계급에 있던 사람은 가장 낮은 계급으로 옮겨져요.</span></div></div>
      <div class="grid" style="margin-top:12px">
        <div class="card"><h3>이름표 이모지</h3><p>구성원 이름표 앞에 붙어요. (예: 🐉 🦂 💀) 비우면 없어요.</p><div class="call-actions"><input class="input" id="gEmo" value="${esc(g.emoji)}" maxlength="4" style="width:90px;font-size:18px;text-align:center"><button class="btn primary" id="gEmoGo">저장</button></div></div>
        <div class="card"><h3>그룹 정보</h3><div class="kv"><span>종류</span><b>${grpType(g)}</b></div><div class="kv"><span>구성원</span><b>${g.count} / ${g.max}</b></div>${g.account ? `<div class="kv"><span>공용 계좌</span><b>${money(g.balance)}</b></div>` : ''}</div>
      </div>
      <div class="section"><div class="section-head"><b>소속 · 계급 변경 기록</b><span>최근 ${(lg.list || []).length}건</span></div>
      ${(lg.list || []).map(l => `<div class="kv"><span>${fmtDate(l.at)}</span><b style="font-weight:500">${esc(l.text)}</b></div>`).join('') || '<div class="empty">기록이 없어요.</div>'}</div>`;
    $$('[data-name]', content).forEach(i => i.oninput = () => ranks[+i.dataset.name].name = i.value);
    $$('[data-p]', content).forEach(c => c.onchange = () => { const r = ranks[+c.dataset.p]; r.perms = r.perms || {}; r.perms[c.dataset.k] = c.checked; });
    $$('[data-up]', content).forEach(b => b.onclick = () => { const i = +b.dataset.up; [ranks[i - 1], ranks[i]] = [ranks[i], ranks[i - 1]]; draw(); });
    $$('[data-dn]', content).forEach(b => b.onclick = () => { const i = +b.dataset.dn; [ranks[i + 1], ranks[i]] = [ranks[i], ranks[i + 1]]; draw(); });
    $$('[data-rm]', content).forEach(b => b.onclick = () => { if (ranks.length <= 2) return toast('계급은 2개 이상이어야 해요.', true); ranks.splice(+b.dataset.rm, 1); draw(); });
    $('#gAdd').onclick = () => { ranks.push({ name: '새 계급', perms: {} }); draw(); };
    $('#gEmoGo').onclick = async () => { const x = await groupRpc('emoji', { emoji: $('#gEmo').value.trim() }); if (x.ok) { toast('이름표 이모지를 바꿨어요.'); state.cache.group = null; render(); } };
  };
  draw();
  $('#gSave').onclick = async () => { const x = await groupRpc('ranks.save', { ranks }); if (x.ok) { toast('계급표를 저장했어요.'); state.cache.grpRanks = null; state.cache.group = null; render(); } };
  grpRail(g);
}

// 요리 메뉴 (식당 사업체 · bnd_cook 연동): 요리 등록 · 가격 · 금고
async function grpCook(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role); if (!g || !viewActive(seq, role, tab)) return;
  const r = await groupRpc('cook.menu', {}, true); if (!viewActive(seq, role, tab)) return;
  header('요리 메뉴', '메뉴로 등록한 요리만 손님이 살 수 있어요. 재고는 냉장고에 있는 개수예요.');
  if (!r.ok) { content.innerHTML = `<div class="empty">${esc(r.error || '메뉴를 불러오지 못했어요.')}</div>`; return grpRail(g); }
  const rows = r.list.map((x, i) => `<tr>
    <td><b>${esc(x.label)}</b></td>
    <td>${x.on ? '<span class="pill good">판매 중</span>' : '<span class="pill">미등록</span>'}</td>
    <td>${x.stock}개</td>
    <td>${r.canManage ? `<input class="input" type="number" min="0" max="${r.max}" data-price="${i}" value="${x.price}" style="width:120px">` : money(x.price)}</td>
    <td>${r.canManage ? `<button class="mini" data-save="${i}">${x.on ? '가격 저장' : '등록'}</button> ${x.on ? `<button class="mini" data-off="${i}">내리기</button>` : ''}` : ''}</td>
  </tr>`).join('');
  content.innerHTML = `<div class="hero"><div><h2>가게 금고</h2><p>${r.canCollect ? '받으면 사업체 공용 계좌로 들어가요.' : '금고는 사장이나 계좌 권한 직급만 받을 수 있어요.'}</p></div><div class="big">${money(r.safe)}</div></div>
    ${r.canCollect ? '<div class="call-actions" style="margin:10px 0"><button class="btn primary" id="gCookCollect">금고 받기</button></div>' : ''}
    <div class="section"><div class="section-head"><b>요리 목록</b><span>${r.list.filter(x => x.on).length}개 판매 중</span></div>
    <table class="table"><thead><tr><th>요리</th><th>상태</th><th>냉장고 재고</th><th>가격</th><th></th></tr></thead><tbody>${rows || '<tr><td colspan="5" class="muted">등록할 수 있는 요리가 아직 없어요.</td></tr>'}</tbody></table></div>`;
  $$('[data-save]', content).forEach(b => b.onclick = async () => {
    const i = +b.dataset.save, price = +$(`[data-price="${i}"]`, content).value;
    const x = await groupRpc('cook.set', { item: r.list[i].item, on: true, price });
    if (x.ok) { toast(`${r.list[i].label}을(를) ${money(price)}에 팔아요.`); render(); }
  });
  $$('[data-off]', content).forEach(b => b.onclick = async () => {
    const x = await groupRpc('cook.set', { item: r.list[+b.dataset.off].item, on: false });
    if (x.ok) { toast('메뉴에서 내렸어요.'); render(); }
  });
  const cc = $('#gCookCollect');
  if (cc) cc.onclick = async () => {
    const x = await groupRpc('cook.collect', {});
    if (x.ok) { toast(`${money(x.amount)}을 공용 계좌로 옮겼어요.`); state.cache.group = null; render(); }
  };
  grpRail(g);
}

// 배달 관리 (식당 사업체 · bnd_cook 연동)
const DELIV_LABEL = { pending: '수락 대기', accepted: '수락됨 · 배달 대기', delivering: '배달 중', done: '완료', rejected: '거절함', expired: '시간 초과', cancelled: '손님 취소', failed: '실패' };
async function grpDeliv(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role); if (!g || !viewActive(seq, role, tab)) return;
  const r = await groupRpc('deliv.orders', {}, true); if (!viewActive(seq, role, tab)) return;
  header('배달 관리', '손님이 휴대폰 사업체 앱으로 주문하면 여기에 떠요. 수락한 뒤 직원 한 명이 배달을 시작해요.');
  if (!r.ok) { content.innerHTML = `<div class="empty">${esc(r.error || '주문을 불러오지 못했어요.')}</div>`; return grpRail(g); }
  const rows = r.list.map((o, i) => `<tr>
    <td>#${o.id}</td>
    <td>${esc(o.who)}</td>
    <td>${esc(o.items.map(x => `${x.label} x${x.n}`).join(', '))}</td>
    <td>${money(o.total)}</td>
    <td>${esc(DELIV_LABEL[o.status] || o.status)}${o.courier ? ` · ${esc(o.courier)}` : ''}</td>
    <td>${o.status === 'pending' ? `<button class="mini" data-acc="${o.id}">수락</button> <button class="mini" data-rej="${o.id}">거절</button>` : ''}
        ${o.status === 'accepted' ? `<button class="mini" data-start="${o.id}">배달 시작</button> <button class="mini" data-rej="${o.id}">거절</button>` : ''}</td>
  </tr>`).join('');
  content.innerHTML = `<div class="call-actions" style="margin:6px 0 10px"><button class="btn" id="gDelivRefresh">새로고침</button></div>
    <div class="section"><div class="section-head"><b>배달 주문</b><span>${r.list.filter(o => o.status === 'pending').length}건 대기</span></div>
    <table class="table"><thead><tr><th>번호</th><th>손님</th><th>음식</th><th>금액</th><th>상태</th><th></th></tr></thead>
    <tbody>${rows || '<tr><td colspan="6" class="muted">아직 주문이 없어요.</td></tr>'}</tbody></table></div>`;
  const act = (sel, name, msg) => $$(sel, content).forEach(b => b.onclick = async () => {
    const x = await groupRpc(name, { id: +b.dataset[Object.keys(b.dataset)[0]] });
    if (x.ok) { toast(msg); render(); }
  });
  act('[data-acc]', 'deliv.accept', '주문을 수락했어요.');
  act('[data-rej]', 'deliv.reject', '주문을 거절했어요.');
  act('[data-start]', 'deliv.start', '배달을 시작했어요. 지도에 목적지가 표시돼요.');
  $('#gDelivRefresh').onclick = () => render();
  grpRail(g);
}
// 폐차 수리 (튜닝샵 사업체 · bnd_salvage 연동): 의뢰 받기 · 진행 상황 · 그만두기
async function grpSalvage(seq = state.renderSeq, role = state.role, tab = state.tab) {
  const g = await grpLoad(seq, role); if (!g || !viewActive(seq, role, tab)) return;
  const r = await groupRpc('salvage.info', {}, true); if (!viewActive(seq, role, tab)) return;
  header('폐차 수리', '폐차 직전의 차를 정비소로 몰고 와서 고치면 개인 은행으로 보상이 들어와요.');
  if (!r.ok) { content.innerHTML = `<div class="empty">${esc(r.error || '불러오지 못했어요.')}</div>`; return grpRail(g); }
  const mmss = s => `${Math.floor(s / 60)}분 ${String(s % 60).padStart(2, '0')}초`;
  const j = r.job, best = Math.max(...r.grades.map(x => x.max));
  content.innerHTML = `<div class="hero"><div><h2>${j ? esc(`${j.name} (${j.grade})`) : '폐차 수리 의뢰'}</h2><p>${j
      ? (j.stage === 1 ? (j.place === 'paint' ? '수리가 끝났어요. 차를 도색 구역으로 몰고 가세요.' : `${esc(j.spot)}에서 차를 타고 수리 구역으로 몰고 오세요.`) : '차 옆에 표시된 곳을 하나씩 고치세요.') + ` 남은 시간 ${mmss(j.left)}`
      : r.cooldown > 0 ? `${mmss(r.cooldown)} 뒤에 다시 받을 수 있어요.` : '랜덤한 주차장에 폐차 직전의 차가 나와요. 조심해서 몰고 오세요.'}</p></div><div class="big">최대 ${money(best)}</div></div>
    <div class="call-actions" style="margin:10px 0">${j ? '<button class="btn" id="gSalvQuit">그만두기</button>' : `<button class="btn primary" id="gSalvGo" ${r.cooldown > 0 ? 'disabled' : ''}>의뢰 받기</button>`}</div>
    ${j ? `<div class="section"><div class="section-head"><b>고칠 곳</b><span>${j.tasks.filter(t => t.done).length}/${j.tasks.length}</span></div>
      <table class="table"><tbody>${j.tasks.map(t => `<tr><td><b>${esc(t.label)}</b></td><td>${t.done ? `<span class="pill good">${t.score}점</span>` : '<span class="pill">고장</span>'}</td></tr>`).join('')}</tbody></table></div>` : ''}
    <div class="section"><div class="section-head"><b>차 등급별 보상</b><span>미니게임 평균 점수로 정해져요</span></div>
    <table class="table"><thead><tr><th>등급</th><th>나올 확률</th><th>고칠 곳</th><th>보상</th></tr></thead><tbody>${r.grades.map(x =>
      `<tr><td><b>${esc(x.label)}</b></td><td>${x.chance}%</td><td>${x.parts}곳</td><td>${money(x.min)} ~ ${money(x.max)}</td></tr>`).join('')}</tbody></table></div>
    <div class="notice" style="margin-top:10px">의뢰가 끝나면 (실패 · 포기 포함) ${r.cooldownMin}분 뒤에 다시 받을 수 있어요. 다른 사람은 이 차를 몰 수 없어요.</div>`;
  const go = $('#gSalvGo'), quit = $('#gSalvQuit');
  if (go) go.onclick = async () => { go.disabled = true; const x = await groupRpc('salvage.start'); if (x.ok) toast('의뢰를 받았어요. 지도에 위치를 표시했어요.'); if (viewActive(seq, role, tab)) render(); };
  if (quit) quit.onclick = async () => { if (!await ask('폐차 수리를 그만둘까요? 차는 사라져요.')) return; const x = await groupRpc('salvage.quit'); if (x.ok) toast('의뢰를 그만뒀어요.'); if (viewActive(seq, role, tab)) render(); };
  grpRail(g);
}
