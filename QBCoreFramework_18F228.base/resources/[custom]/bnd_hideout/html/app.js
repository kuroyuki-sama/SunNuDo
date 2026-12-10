const resourceName = GetParentResourceName ? GetParentResourceName() : 'bnd_hideout';

let currentState = {
    cash: 0,
    dirtyMoney: 0,
    gang: { name: 'none', label: '무소속', rank: '없음', isBoss: false },
    gangRules: null,
    launderConfig: { FeePercent: 15, MinAmount: 10000, MaxAmount: 5000000 },
    sites: [],
    marketItems: []
};

function formatDollar(num) {
    return Number(num || 0).toLocaleString('ko-KR') + '원';
}

function esc(t) {
    return String(t == null ? '' : t).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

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

const STATUS = { idle: '작전 가능', cooldown: '보안 복구 중', hacking: '다른 팀 작전 중', fighting: '다른 팀 작전 중', looting: '다른 팀 작전 중', pursuit: '다른 팀 작전 중' };

function renderOperations() {
    const container = document.getElementById('operations-list');
    container.innerHTML = '';
    const sites = currentState.sites || [];
    if (sites.length === 0) {
        container.innerHTML = '<div class="glass-card"><p class="desc">지금 받을 수 있는 작전이 없어요.</p></div>';
        return;
    }
    sites.forEach(site => {
        const free = site.status === 'idle' || (site.status === 'cooldown' && !(site.cooldownLeft > 0));
        let state = STATUS[site.status] || site.status;
        if (site.status === 'cooldown' && site.cooldownLeft > 0) state += ` (약 ${Math.ceil(site.cooldownLeft / 60)}분)`;
        const card = document.createElement('div');
        card.className = 'glass-card';
        card.innerHTML = `
            <div>
                <h2>${esc(site.name)}</h2>
                <p class="desc">${esc(site.briefing)}</p>
                <div class="op-meta">
                    <span>난이도: <strong>${esc(site.difficulty)}</strong></span>
                    <span>무장 경비: <strong>${site.totalGuards || 0}명</strong></span>
                    <span>상태: <strong>${esc(state)}</strong></span>
                </div>
                <div class="price-tag text-red">예상 검은돈: ${formatDollar(site.cashMin)} ~ ${formatDollar(site.cashMax)}</div>
            </div>
            <button class="primary-btn" ${free ? '' : 'disabled'}>작전 받기</button>
        `;
        card.querySelector('button').addEventListener('click', () => {
            postNUI('startPveBriefing', { siteId: site.id });
        });
        container.appendChild(card);
    });
}

function renderMarket() {
    const container = document.getElementById('market-list');
    container.innerHTML = '';

    (currentState.marketItems || []).forEach(item => {
        const isDirty = item.currency === 'dirty';
        const currencyLabel = isDirty ? '검은돈' : '현금';
        const priceClass = isDirty ? 'text-red' : 'text-green';

        const card = document.createElement('div');
        card.className = 'glass-card';
        card.innerHTML = `
            <div>
                <h2>${esc(item.name)}</h2>
                <p class="desc">${esc(item.description)}</p>
                <div class="price-tag ${priceClass}">${currencyLabel} ${formatDollar(item.price)}</div>
            </div>
            <button class="secondary-btn">물품 구매</button>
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

    const r = currentState.gangRules;
    let rules = '지금은 갱단을 만들 수 없어요.';
    if (r) {
        rules = `평판 ${r.maxRep} 이하만 신청할 수 있어요 · 최대 ${r.maxMembers}명`;
        if (r.cost > 0) rules += ` · 창설 비용 ${formatDollar(r.cost)}`;
        if (r.requireArticle) rules += ' · 방송국 기자가 창설 기사를 내면 만들어져요';
    }
    document.getElementById('gang-create-cost').textContent = rules;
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
