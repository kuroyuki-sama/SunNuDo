'use strict';
// 직업 대표 → 직원 보너스 (경찰 · EMS · 교통정비공사 · 방송국)
// 서버: bnd_mdt server/bonus.lua (대표인지 · 최대 금액 · 같은 직원 대기시간을 서버에서 다시 확인해요)

function bonusRpc(data={}){return post('bonusRpc',data).then(r=>r||{ok:false,error:'서버 응답이 없어요.'});}
function bonusWait(sec){sec=Number(sec)||0;const h=Math.floor(sec/3600),m=Math.floor(sec%3600/60);return h?`${h}시간 ${m}분 뒤 가능`:`${Math.max(1,m)}분 뒤 가능`;}

async function bonusTab(seq=state.renderSeq, role=state.role, tab=state.tab){
  header('보너스');
  const r=await bonusRpc({action:'list'}); if(!viewActive(seq,role,tab))return;
  if(!r.ok){content.innerHTML=`<div class="empty">${esc(r.error||'불러오지 못했어요.')}</div>`;return;}
  const staff=r.staff||[], hist=r.history||[];
  const row=(s,i)=>`<div class="tbl"><div><b>${esc(s.name||'-')}</b><span>${esc(s.grade||'')} · ${s.online?'접속 중':'미접속 (접속하면 받아요)'}</span></div>${
    s.cid===r.me?'<span class="ttag">본인</span>':s.wait>0?`<span class="ttag repair">${bonusWait(s.wait)}</span>`:`<button class="mini" data-give="${i}">보너스 주기</button>`}</div>`;
  const left=trafCard('🎁',`직원 보너스 · 최대 ${money(r.max)}`,
    `<div class="muted" style="margin-bottom:8px">보너스는 시에서 지급해요 (대표 돈은 빠지지 않아요). 받는 사람 은행으로 들어가요.${r.cooldown>0?` 같은 직원에게는 ${r.cooldown}시간에 한 번만 줄 수 있어요.`:''}</div>
     <div class="tlist">${staff.map(row).join('')||'<div class="tempty">직원이 없어요</div>'}</div>`);
  const right=trafCard('◷','최근 지급 내역',hist.map(h=>`<div class="tbl"><div><b>${esc(h.to)} · ${money(h.amount)}</b><span>${esc(h.by)}${h.reason?' · '+esc(h.reason):''} · ${fmtDate(h.at)}</span></div></div>`).join('')||'<div class="tempty">아직 지급한 보너스가 없어요</div>');
  content.innerHTML=`<div class="tgrid two"><div class="tcol">${left}</div><div class="tcol">${right}</div></div>`;
  $$('[data-give]').forEach(b=>b.onclick=async()=>{
    const s=staff[Number(b.dataset.give)]; if(!s)return;
    const v=await askText(`${s.name}님에게 줄 보너스 금액 (최대 ${money(r.max)})`); if(!v)return;
    const amount=Math.floor(Number(String(v).replace(/[^\d]/g,''))||0);
    if(amount<1){toast('금액을 숫자로 입력해 주세요.',true);return;}
    if(amount>r.max){toast(`최대 ${money(r.max)}까지 줄 수 있어요.`,true);return;}
    const reason=await askText('사유 (비워 두려면 그냥 확인)')||'';
    if(!await ask(`${s.name}님에게 ${money(amount)} 보너스를 줄까요?`))return;
    const x=await bonusRpc({action:'give',cid:s.cid,amount,reason});
    if(!x.ok){toast(x.error||'지급하지 못했어요.',true);return;}
    toast(x.online?`${s.name}님에게 ${money(amount)}을 보냈어요.`:`${s.name}님이 다음에 접속하면 ${money(amount)}이 들어가요.`);
    bonusTab();
  });
}
