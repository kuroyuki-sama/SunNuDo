const hud = document.getElementById('dirty-hud');
const hudAmount = document.getElementById('hud-amount');
const modalWrap = document.getElementById('modal-wrap');
const modalBadge = document.getElementById('modal-badge');
const modalTitle = document.getElementById('modal-title');
const modalBody = document.getElementById('modal-body');

function post(endpoint, body = {}) {
  return fetch(`https://${GetParentResourceName()}/${endpoint}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  }).then((r) => r.json()).catch(() => ({}));
}

function commas(n) {
  return Math.floor(Number(n) || 0).toLocaleString('ko-KR');
}

function esc(s) {
  return String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function renderTransfer(data) {
  const bal = Number(data.balance) || 0;
  const nearby = data.nearby || [];

  modalBadge.textContent = 'DIRTY MONEY TRANSFER · 검은돈 전달';
  modalTitle.textContent = '주변 시민에게 검은돈 건네주기';

  modalBody.innerHTML = `
    <div class="stat-box">
      <div>
        <div class="stat-label">내 소지 검은돈</div>
        <div class="stat-val">${commas(bal)}원</div>
      </div>
      <div class="stat-label">4m 이내 대상에게 직접 전달</div>
    </div>

    <div class="card">
      <div class="card-title"><span>받는 사람 선택</span></div>
      ${nearby.length > 0
        ? `<select id="transfer-target">
            ${nearby.map((p) => `<option value="${p.src}">${esc(p.name)} (#${p.src})</option>`).join('')}
           </select>`
        : `<div class="card-desc">반경 4m 이내에 검은돈을 건네줄 시민이 없어요.</div>`
      }
      <div class="card-title" style="margin-top:12px;"><span>전달할 금액 (최소 ${commas(data.minAmount)}원)</span></div>
      <div style="display:flex;gap:8px;">
        <input id="transfer-amount" type="number" min="${data.minAmount}" max="${bal}" value="${Math.min(bal, data.minAmount || 10000)}" />
        <button id="btn-transfer-all" class="btn btn-secondary" style="white-space:nowrap;">전액</button>
      </div>
      <div style="margin-top:14px;display:flex;justify-content:flex-end;">
        <button id="btn-send-dirty" class="btn btn-primary" ${nearby.length === 0 || bal < data.minAmount ? 'disabled' : ''}>
          검은돈 건네주기
        </button>
      </div>
    </div>
  `;

  const amtEl = document.getElementById('transfer-amount');
  const allBtn = document.getElementById('btn-transfer-all');
  if (allBtn) allBtn.onclick = () => { amtEl.value = bal; };

  const sendBtn = document.getElementById('btn-send-dirty');
  if (sendBtn) {
    sendBtn.onclick = () => {
      const targetEl = document.getElementById('transfer-target');
      if (!targetEl) return;
      post('transferDirty', {
        targetSrc: Number(targetEl.value),
        amount: Number(amtEl.value),
      });
    };
  }
}

function renderWasher(spotIdx, spotName, data) {
  const total = Number(data.total) || 0;
  const minAmt = Number(data.minAmount) || 10000;
  const B = Number(data.bundle) || 10000;
  const careful = data.modes?.careful || { label: '저속 정밀 세탁', feePercent: 40, durationSec: 15, alertChance: 15 };
  const fast = data.modes?.fast || { label: '고속 대량 세탁', feePercent: 45, durationSec: 7, alertChance: 45 };
  const maxAmt = total;

  modalBadge.textContent = 'MONEY LAUNDERING · 비밀 자금 세탁기';
  modalTitle.textContent = spotName;

  modalBody.innerHTML = `
    <div class="stat-box">
      <div>
        <div class="stat-label">세탁 가능한 검은돈 잔액</div>
        <div class="stat-val">${commas(total)}원</div>
      </div>
      <div style="text-align:right;font-size:12px;color:#9aa6a1;">
        ${commas(data.alertThreshold)}원 이상 세탁 시<br/>경찰 경보 센서 작동 위험
      </div>
    </div>

    <div class="card" style="padding:10px 14px;">
      <div style="font-size:13px;color:#cfd8d4;line-height:1.6;">
        내 악명: <strong style="color:#ff6b6b;">${esc(data.rank || '일반')}</strong> (평판 ${commas(data.rep || 0)}) ·
        기본 수수료 ${data.baseFee ?? 40}% → 악명이 높을수록 최저 ${data.minFee ?? 15}%까지 내려가요<br/>
        검은돈 1개 = ${commas(B)}원${data.change ? ` · 다발이 안 된 끝돈 ${commas(data.change)}원은 쌓여 있어요` : ''}
      </div>
    </div>

    <div class="card">
      <div class="card-title"><span>세탁 투입 금액 (최소 ${commas(minAmt)}원 · ${commas(B)}원 단위)</span></div>
      <div style="display:flex;gap:8px;">
        <input id="wash-amount" type="number" min="${minAmt}" max="${total}" step="${B}" value="${maxAmt}" />
        <button id="btn-wash-half" class="btn btn-secondary" style="white-space:nowrap;">절반</button>
        <button id="btn-wash-max" class="btn btn-secondary" style="white-space:nowrap;">전액</button>
      </div>
    </div>

    <div class="grid-2">
      <div class="card" style="border-color:rgba(61,220,132,0.3);">
        <div class="card-title">
          <span>${esc(careful.label)}</span>
          <span class="pill pill-green">수수료 ${careful.feePercent}%</span>
        </div>
        <p class="card-desc">
          작업 시간: ${careful.durationSec}초<br/>
          수령 비율: <strong style="color:#3ddc84;">${100 - careful.feePercent}%</strong><br/>
          경찰 신고 위험: ${careful.alertChance}%
        </p>
        <button id="btn-wash-careful" class="btn btn-primary" style="width:100%;margin-top:10px;" ${total < minAmt ? 'disabled' : ''}>
          정밀 세탁 시작
        </button>
      </div>

      <div class="card">
        <div class="card-title">
          <span>${esc(fast.label)}</span>
          <span class="pill pill-red">수수료 ${fast.feePercent}%</span>
        </div>
        <p class="card-desc">
          작업 시간: ${fast.durationSec}초<br/>
          수령 비율: <strong style="color:#fff;">${100 - fast.feePercent}%</strong><br/>
          경찰 신고 위험: ${fast.alertChance}%
        </p>
        <button id="btn-wash-fast" class="btn btn-secondary" style="width:100%;margin-top:10px;" ${total < minAmt ? 'disabled' : ''}>
          고속 세탁 시작
        </button>
      </div>
    </div>
  `;

  const amtEl = document.getElementById('wash-amount');
  document.getElementById('btn-wash-half').onclick = () => { amtEl.value = Math.max(minAmt, Math.floor(total / 2 / B) * B); };
  document.getElementById('btn-wash-max').onclick = () => { amtEl.value = total; };
  document.getElementById('btn-wash-careful').onclick = () => {
    post('startWash', { spotIdx, modeKey: 'careful', amount: Number(amtEl.value) });
  };
  document.getElementById('btn-wash-fast').onclick = () => {
    post('startWash', { spotIdx, modeKey: 'fast', amount: Number(amtEl.value) });
  };
}

window.addEventListener('message', (e) => {
  const msg = e.data || {};
  if (msg.action === 'hud') {
    hudAmount.textContent = `${commas(msg.balance)}원`;
    hud.classList.toggle('hidden', !msg.show);
  } else if (msg.action === 'openTransfer') {
    renderTransfer(msg.data || {});
    modalWrap.classList.remove('hidden');
  } else if (msg.action === 'openWasher') {
    renderWasher(msg.spotIdx, msg.spotName, msg.data || {});
    modalWrap.classList.remove('hidden');
  } else if (msg.action === 'close') {
    modalWrap.classList.add('hidden');
  }
});

document.getElementById('btn-close').onclick = () => post('close');

window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && !modalWrap.classList.contains('hidden')) {
    post('close');
  }
});
