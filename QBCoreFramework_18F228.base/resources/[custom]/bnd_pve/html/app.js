const CODES = [
  'A1', 'B4', 'C7', 'D2',
  'E9', 'F3', 'G6', 'H8',
  'K5', 'M2', 'N7', 'X0'
];

let active = false;
let targetSeq = [];
let step = 0;
let endTime = 0;
let timerId = null;
let resultTimer = null;

const overlay = document.getElementById('hack-overlay');
const titleEl = document.getElementById('hack-title');
const timerEl = document.getElementById('hack-timer');
const stripEl = document.getElementById('target-strip');
const gridEl = document.getElementById('node-grid');
const statusEl = document.getElementById('hack-status');
const cancelBtn = document.getElementById('btn-cancel');

const objectiveHud = document.getElementById('objective-hud');
const objPhase = document.getElementById('obj-phase');
const objTitle = document.getElementById('obj-title');
const objDetail = document.getElementById('obj-detail');

const pursuitHud = document.getElementById('pursuit-hud');
const pursuitSite = document.getElementById('pursuit-site');
const pursuitTime = document.getElementById('pursuit-time');

const heistResult = document.getElementById('heist-result');
const resultPanel = document.getElementById('result-panel');
const resultKicker = document.getElementById('result-kicker');
const resultHeading = document.getElementById('result-heading');
const resultSite = document.getElementById('result-site');
const resultRows = document.getElementById('result-rows');

function post(name, payload = {}) {
  fetch(`https://${GetParentResourceName()}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  }).catch(() => {});
}

function commas(n) {
  return Math.floor(Number(n) || 0).toLocaleString('ko-KR');
}

function esc(s) {
  return String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function shuffle(arr) {
  const copy = [...arr];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

function finishHack(success) {
  if (!active) return;
  active = false;
  if (timerId) {
    clearInterval(timerId);
    timerId = null;
  }
  overlay.classList.add('hidden');
  post('hackComplete', { success });
}

function renderStrip() {
  stripEl.innerHTML = '';
  targetSeq.forEach((code, idx) => {
    const chip = document.createElement('div');
    chip.className = 'code-chip';
    if (idx < step) chip.classList.add('done');
    else if (idx === step) chip.classList.add('current');
    chip.textContent = code;
    stripEl.appendChild(chip);
  });
}

function startHack(siteName, nodeCount, durationSec) {
  active = true;
  step = 0;
  const pool = shuffle(CODES);
  const count = Math.max(3, Math.min(8, Number(nodeCount) || 5));
  targetSeq = pool.slice(0, count);

  titleEl.textContent = `${siteName || '보안 단말기'} 해킹`;
  statusEl.textContent = `1 / ${count} 단계 코드를 눌러 주세요.`;
  timerEl.classList.remove('urgent');

  renderStrip();

  gridEl.innerHTML = '';
  shuffle(pool).forEach((code) => {
    const btn = document.createElement('button');
    btn.className = 'node-btn';
    btn.textContent = code;
    btn.addEventListener('click', () => {
      if (!active) return;
      if (code === targetSeq[step]) {
        btn.classList.add('solved');
        step += 1;
        renderStrip();
        if (step >= targetSeq.length) {
          statusEl.textContent = '보안 해제 완료!';
          setTimeout(() => finishHack(true), 220);
        } else {
          statusEl.textContent = `${step + 1} / ${targetSeq.length} 단계 코드를 눌러 주세요.`;
        }
      } else {
        btn.classList.add('wrong');
        statusEl.textContent = '코드가 일치하지 않아요! 보안 시간이 줄어들어요.';
        endTime -= 2500;
        setTimeout(() => btn.classList.remove('wrong'), 350);
      }
    });
    gridEl.appendChild(btn);
  });

  endTime = Date.now() + (Number(durationSec) || 25) * 1000;
  overlay.classList.remove('hidden');

  if (timerId) clearInterval(timerId);
  timerId = setInterval(() => {
    const leftMs = endTime - Date.now();
    if (leftMs <= 0) {
      timerEl.textContent = '0.0s';
      finishHack(false);
      return;
    }
    const sec = leftMs / 1000;
    timerEl.textContent = `${sec.toFixed(1)}s`;
    if (sec <= 6) timerEl.classList.add('urgent');
  }, 100);
}

function showHeistResult(data) {
  if (!data) return;
  const passed = data.passed === true;
  resultPanel.classList.toggle('failed', !passed);
  resultKicker.textContent = passed ? 'HEIST PASSED' : 'HEIST FAILED';
  resultHeading.textContent = passed ? '습격 작전 성공' : '습격 작전 실패';
  resultSite.textContent = data.siteName || 'PVE 습격 거점';

  let rowsHtml = '';
  if (passed) {
    const label = data.paidAsDirty ? '탈취 검은돈' : '탈취 현금';
    rowsHtml += `<div class="result-row"><span>${label}</span><strong>+${commas(data.dirtyCash)}원</strong></div>`;
    if (Array.isArray(data.items) && data.items.length > 0) {
      rowsHtml += `<div class="result-row"><span>확보 전리품</span><strong>${esc(data.items.join(', '))}</strong></div>`;
    }
    if ((Number(data.escapeBonus) || 0) > 0) {
      rowsHtml += `<div class="result-row"><span>경찰 추적 돌파 보너스</span><strong>+${commas(data.escapeBonus)}원</strong></div>`;
    }
    if ((Number(data.repDelta) || 0) !== 0) {
      const sign = data.repDelta > 0 ? '+' : '';
      rowsHtml += `<div class="result-row"><span>지하 평판 변화</span><strong>${sign}${data.repDelta}</strong></div>`;
    }
  } else {
    rowsHtml += `<div class="result-row"><span>실패 사유</span><strong>${esc(data.reason || '작전 실패')}</strong></div>`;
    if ((Number(data.repDelta) || 0) !== 0) {
      rowsHtml += `<div class="result-row"><span>지하 평판 변화</span><strong>${data.repDelta}</strong></div>`;
    }
  }
  resultRows.innerHTML = rowsHtml;

  heistResult.classList.remove('hidden');
  if (resultTimer) clearTimeout(resultTimer);
  resultTimer = setTimeout(() => {
    heistResult.classList.add('hidden');
  }, 6500);
}

cancelBtn.addEventListener('click', () => finishHack(false));

window.addEventListener('keydown', (e) => {
  if (active && (e.key === 'Escape' || e.key === 'x' || e.key === 'X')) {
    finishHack(false);
  }
});

window.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.action === 'openHack') {
    startHack(d.siteName, d.nodes, d.duration);
  } else if (d.action === 'objectiveHud') {
    if (!d.show) {
      objectiveHud.classList.add('hidden');
      return;
    }
    objectiveHud.classList.remove('hidden');
    objPhase.textContent = d.phase || 'HEIST OBJECTIVE';
    objTitle.textContent = d.title || '작전 목표';
    objDetail.textContent = d.detail || '';
  } else if (d.action === 'pursuitHud') {
    if (!d.show) {
      pursuitHud.classList.add('hidden');
      return;
    }
    pursuitHud.classList.remove('hidden');
    pursuitSite.textContent = d.siteName || 'PVE 거점';
    const s = Math.max(0, Number(d.secondsLeft) || 0);
    const mm = String(Math.floor(s / 60)).padStart(2, '0');
    const ss = String(s % 60).padStart(2, '0');
    pursuitTime.textContent = `${mm}:${ss}`;
  } else if (d.action === 'heistResult') {
    showHeistResult(d.data);
  }
});
