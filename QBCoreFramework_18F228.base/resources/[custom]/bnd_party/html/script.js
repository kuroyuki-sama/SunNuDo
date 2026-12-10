const RESOURCE = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'bnd_party';

function post(name, data = {}) {
    return fetch(`https://${RESOURCE}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data),
    }).catch(() => {});
}

const el = {
    panel: document.getElementById('panel'),
    panelTab: document.getElementById('panelTab'),
    count: document.getElementById('partyCount'),
    leaderList: document.getElementById('leaderList'),
    memberList: document.getElementById('memberList'),
    divider: document.getElementById('memberDivider'),
    empty: document.getElementById('emptyBox'),
    inviteArea: document.getElementById('inviteArea'),
    nearbyList: document.getElementById('nearbyList'),
    nearbyRange: document.getElementById('nearbyRange'),
    inviteInput: document.getElementById('inviteInput'),
    inviteBtn: document.getElementById('inviteBtn'),
    leaveBtn: document.getElementById('leaveBtn'),
    invite: document.getElementById('invite'),
    invitePortrait: document.getElementById('invitePortrait'),
    inviteInitial: document.getElementById('inviteInitial'),
    inviteName: document.getElementById('inviteName'),
    inviteBar: document.getElementById('inviteBarFill'),
};

const state = { party: null, self: 0, maxSize: 4, nearby: [], range: 10 };

function firstChar(name) {
    return name ? Array.from(name)[0] : '?';
}

function makePortrait(member) {
    const box = document.createElement('div');
    box.className = 'portrait';
    if (member.portrait) {
        const img = document.createElement('img');
        img.src = member.portrait;
        img.onerror = () => {
            img.remove();
            const span = document.createElement('span');
            span.className = 'initial';
            span.textContent = firstChar(member.name);
            box.prepend(span);
        };
        box.appendChild(img);
    } else {
        const span = document.createElement('span');
        span.className = 'initial';
        span.textContent = firstChar(member.name);
        box.appendChild(span);
    }
    const dot = document.createElement('span');
    dot.className = 'online';
    box.appendChild(dot);
    return box;
}

function makeMember(member, iAmLeader) {
    const row = document.createElement('div');
    row.className = 'member';
    row.appendChild(makePortrait(member));

    const info = document.createElement('div');
    info.className = 'member-info';

    const name = document.createElement('div');
    name.className = 'member-name';
    name.textContent = member.name;
    if (member.id === state.self) {
        const me = document.createElement('span');
        me.className = 'me';
        me.textContent = '나';
        name.appendChild(me);
    }
    info.appendChild(name);

    const badge = document.createElement('div');
    badge.className = 'badge';
    badge.textContent = member.leader ? '파티장' : '파티원';
    info.appendChild(badge);
    row.appendChild(info);

    if (iAmLeader && member.id !== state.self) {
        const actions = document.createElement('div');
        actions.className = 'member-actions';

        const promote = document.createElement('button');
        promote.className = 'act';
        promote.textContent = '위임';
        promote.title = '파티장 넘기기';
        promote.onclick = () => post('promote', { id: member.id });

        const kick = document.createElement('button');
        kick.className = 'act act-kick';
        kick.textContent = '추방';
        kick.onclick = () => post('kick', { id: member.id });

        actions.append(promote, kick);
        row.appendChild(actions);
    }
    return row;
}

function renderNearby() {
    el.nearbyRange.textContent = `(${state.range}m)`;
    el.nearbyList.replaceChildren();

    const inParty = new Set((state.party && state.party.members ? state.party.members : []).map((m) => m.id));
    const list = state.nearby.filter((n) => !inParty.has(n.id));

    if (list.length === 0) {
        const empty = document.createElement('div');
        empty.className = 'nearby-empty';
        empty.textContent = '근처에 아무도 없어요';
        el.nearbyList.appendChild(empty);
        return;
    }

    list.forEach((n) => {
        const row = document.createElement('div');
        row.className = 'nearby-item';

        const label = document.createElement('span');
        label.textContent = `${n.id}번`;
        const dist = document.createElement('span');
        dist.className = 'dist';
        dist.textContent = `${n.dist}m`;
        label.appendChild(dist);

        const btn = document.createElement('button');
        btn.textContent = '초대';
        btn.onclick = () => post('invite', { id: n.id });

        row.append(label, btn);
        el.nearbyList.appendChild(row);
    });
}

function render() {
    const party = state.party;
    el.leaderList.replaceChildren();
    el.memberList.replaceChildren();
    renderNearby();

    if (!party || !party.members || party.members.length === 0) {
        el.empty.classList.remove('hidden');
        el.divider.classList.add('hidden');
        el.leaveBtn.classList.add('hidden');
        el.inviteArea.classList.remove('hidden');
        el.count.textContent = '';
        return;
    }

    const iAmLeader = party.leader === state.self;
    el.empty.classList.add('hidden');
    el.leaveBtn.classList.remove('hidden');
    el.count.textContent = `${party.members.length} / ${party.max || state.maxSize}`;

    const leader = party.members.find((m) => m.leader);
    const others = party.members.filter((m) => !m.leader);
    if (leader) el.leaderList.appendChild(makeMember(leader, iAmLeader));
    others.forEach((m) => el.memberList.appendChild(makeMember(m, iAmLeader)));
    el.divider.classList.toggle('hidden', others.length === 0);

    const canInvite = iAmLeader && party.members.length < (party.max || state.maxSize);
    el.inviteArea.classList.toggle('hidden', !canInvite);
}

function sendInvite() {
    const id = parseInt(el.inviteInput.value, 10);
    if (!id || id < 1) return;
    post('invite', { id });
    el.inviteInput.value = '';
}

let inviteTimer = null;

function showInvite(data) {
    el.inviteName.textContent = data.name || '';
    el.invitePortrait.removeAttribute('src');
    el.invitePortrait.classList.add('hidden');
    el.inviteInitial.textContent = firstChar(data.name);
    el.inviteInitial.classList.remove('hidden');
    el.invite.classList.remove('hidden');

    const seconds = data.timeout || 30;
    el.inviteBar.style.transition = 'none';
    el.inviteBar.style.width = '100%';
    void el.inviteBar.offsetWidth;
    el.inviteBar.style.transition = `width ${seconds}s linear`;
    el.inviteBar.style.width = '0%';

    clearTimeout(inviteTimer);
    inviteTimer = setTimeout(hideInvite, seconds * 1000 + 300);
}

function setInvitePortrait(url) {
    if (!url) return;
    el.invitePortrait.onload = () => {
        el.invitePortrait.classList.remove('hidden');
        el.inviteInitial.classList.add('hidden');
    };
    el.invitePortrait.src = url;
}

function hideInvite() {
    clearTimeout(inviteTimer);
    el.invite.classList.add('hidden');
}

window.addEventListener('message', (event) => {
    const d = event.data || {};
    switch (d.action) {
        case 'update':
            state.party = d.party || null;
            state.self = d.self || 0;
            state.maxSize = d.maxSize || 4;
            render();
            break;
        case 'open':
            el.panel.classList.remove('hidden');
            render();
            break;
        case 'close':
            el.panel.classList.add('hidden');
            break;
        case 'nearby':
            state.nearby = Array.isArray(d.list) ? d.list : [];
            state.range = d.range || state.range;
            renderNearby();
            break;
        case 'invite':
            showInvite(d);
            break;
        case 'invitePortrait':
            setInvitePortrait(d.portrait);
            break;
        case 'inviteClear':
            hideInvite();
            break;
    }
});

el.inviteBtn.addEventListener('click', sendInvite);
el.inviteInput.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') sendInvite();
});
el.leaveBtn.addEventListener('click', () => post('leave'));
el.panelTab.addEventListener('click', () => post('close'));

document.querySelectorAll('.key[data-act]').forEach((btn) => {
    btn.addEventListener('click', () => {
        post(btn.dataset.act);
        hideInvite();
    });
});

// 여는 키(F7)를 뗄 때 창이 바로 닫히지 않게, 닫기는 '누를 때'만 받아요 (꾹 누름 반복은 무시)
document.addEventListener('keydown', (e) => {
    if (el.panel.classList.contains('hidden') || e.repeat) return;
    if (e.key === 'Escape' || e.key === 'F7') {
        e.preventDefault();
        post('close');
    }
});
