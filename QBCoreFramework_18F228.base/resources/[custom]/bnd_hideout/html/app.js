const resourceName = GetParentResourceName ? GetParentResourceName() : 'bnd_hideout';

let currentState = {
    cash: 0,
    dirtyMoney: 0,
    gang: { name: 'none', label: '무소속', rank: '없음', isBoss: false },
    gangCost: 500000,
    launderConfig: { FeePercent: 15, MinAmount: 10000, MaxAmount: 5000000 },
    operations: [],
    marketItems: []
};

// 돈은 원으로 (예전 이름 그대로 써요)
function formatDollar(num) {
    return Number(num || 0).toLocaleString('ko-KR') + '원';
}
const escHtml = (t) => String(t == null ? '' : t).replace(/[&<>"]/g, (m) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[m]));

function postNUI(endpoint, data = {}) {
    fetch(`https://${resourceName}/${endpoint}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data)
    }).catch(() => {});
}

function switchTab(tabName) {
    document.querySelectorAll('.tab-btn').forEach(btn => {
        btn.classList.toggle('active', btn.dataset.tab === tabName);
    });
    document.querySelectorAll('.tab-panel').forEach(panel => {
        panel.classList.toggle('active', panel.id === `tab-${tabName}`);
    });
}

function updateLaunderCalc() {
    const input = document.getElementById('input-launder-amount');
    const amount = Math.max(0, Math.floor(Number(input.value) || 0));
    const feeRate = currentState.launderConfig.FeePercent || 15;
    const fee = Math.floor(amount * (feeRate / 100));
    const net = amount - fee;

    document.getElementById('launder-fee-rate').textContent = `${feeRate}%`;
    document.getElementById('launder-fee-amount').textContent = formatDollar(fee);
    document.getElementById('launder-net-amount').textContent = formatDollar(net);
}

function renderOperations() {
    const container = document.getElementById('operations-list');
    container.innerHTML = '';

    (currentState.operations || []).forEach(op => {
        const card = document.createElement('div');
        card.className = 'glass-card';
        card.innerHTML = `
            <div>
                <h2>${escHtml(op.title)}</h2>
                <p class="desc">${escHtml(op.description)}</p>
                <div class="op-meta">
                    <span>난이도 <strong>${escHtml(op.difficulty)}</strong></span>
                    <span>인원 <strong>${escHtml(op.minMembers)}명 이상</strong> (파티)</span>
                </div>
                <div class="price-tag text-green">보상: ${escHtml(op.rewardText)}</div>
            </div>
            <button class="primary-btn" data-op-id="${escHtml(op.id)}">이 작전 받기</button>
        `;
        card.querySelector('button').addEventListener('click', () => {
            postNUI('startPveBriefing', { opId: op.id });
        });
        container.appendChild(card);
    });
}

function renderMarket() {
    const container = document.getElementById('market-list');
    container.innerHTML = '';

    (currentState.marketItems || []).forEach(item => {
        const isDirty = item.currency === 'dirty_money';
        const currencyLabel = isDirty ? '검은돈' : '현금';
        const priceClass = isDirty ? 'text-red' : 'text-green';

        const card = document.createElement('div');
        card.className = 'glass-card';
        card.innerHTML = `
            <div>
                <h2>${escHtml(item.name)}</h2>
                <p class="desc">${escHtml(item.description)}</p>
                <div class="price-tag ${priceClass}">${currencyLabel} ${formatDollar(item.price)}</div>
            </div>
            <button class="secondary-btn">사기</button>
        `;
        card.querySelector('button').addEventListener('click', () => {
            postNUI('buyMarketItem', { itemId: item.id });
        });
        container.appendChild(card);
    });
}

function applyPayload(payload) {
    if (!payload) return;
    currentState = { ...currentState, ...payload };

    document.getElementById('stat-gang').textContent = currentState.gang.label || '무소속';
    document.getElementById('stat-cash').textContent = formatDollar(currentState.cash);
    document.getElementById('stat-dirty').textContent = formatDollar(currentState.dirtyMoney);

    document.getElementById('gang-create-cost').textContent = formatDollar(currentState.gangCost);
    document.getElementById('gang-detail-name').textContent = currentState.gang.label || '무소속';
    document.getElementById('gang-detail-rank').textContent = currentState.gang.rank || '없음';

    renderOperations();
    renderMarket();
    updateLaunderCalc();
}

window.addEventListener('message', (event) => {
    const data = event.data;
    if (!data || !data.action) return;

    if (data.action === 'open') {
        applyPayload(data.payload);
        switchTab(data.tab || 'gang');
        // NPC 마다 자기 화면만: 다른 탭 버튼은 숨겨요
        document.querySelector('.tab-nav').style.display = 'none';
        document.getElementById('app').classList.remove('hidden');
    } else if (data.action === 'sync') {
        applyPayload(data.payload);
    } else if (data.action === 'close') {
        document.getElementById('app').classList.add('hidden');
    }
});

document.addEventListener('DOMContentLoaded', () => {
    document.querySelectorAll('.tab-btn').forEach(btn => {
        btn.addEventListener('click', () => switchTab(btn.dataset.tab));
    });

    document.getElementById('btn-close').addEventListener('click', () => {
        postNUI('closeUI');
    });

    document.getElementById('btn-create-gang').addEventListener('click', () => {
        const gangLabel = document.getElementById('input-gang-label').value;
        postNUI('createGang', { gangLabel });
    });

    document.getElementById('btn-invite-member').addEventListener('click', () => {
        const targetId = document.getElementById('input-invite-id').value;
        postNUI('inviteMember', { targetId });
    });

    const launderInput = document.getElementById('input-launder-amount');
    launderInput.addEventListener('input', updateLaunderCalc);

    document.getElementById('btn-launder-max').addEventListener('click', () => {
        const maxAllowed = currentState.launderConfig.MaxAmount || 5000000;
        launderInput.value = Math.min(currentState.dirtyMoney, maxAllowed);
        updateLaunderCalc();
    });

    document.getElementById('btn-launder-submit').addEventListener('click', () => {
        postNUI('launderMoney', { amount: launderInput.value });
    });

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') {
            postNUI('closeUI');
        }
    });
});
