const RESOURCE = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'bnd_press';
const $ = (id) => document.getElementById(id);
const asArray = (x) => (Array.isArray(x) ? x : []);
const ulen = (s) => Array.from(s || '').length;
const pad = (n) => String(n).padStart(2, '0');

// 게임(Lua)에 요청하고 답을 받아요. 10초 안에 답이 없으면 오류로 처리
function nui(name, data = {}) {
    const request = fetch(`https://${RESOURCE}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data),
    }).then((r) => r.json());
    const timeout = new Promise((resolve) => {
        setTimeout(() => resolve({ ok: false, error: '서버 응답이 없어요. 잠시 뒤에 다시 해 주세요.' }), 10000);
    });
    return Promise.race([request, timeout])
        .then((res) => res || { ok: false, error: '서버 응답이 비어 있어요.' })
        .catch(() => ({ ok: false, error: '서버와 연결하지 못했어요.' }));
}

const state = {
    role: { reporter: false, editor: false },
    paper: '선누도 일보',
    command: 'news',
    limits: { title: 60, contentMin: 10, content: 3000 },
    articles: [],
    tab: 'news',
    kind: 'normal',
    desk: {
        list: [],
        rep: null,
        amounts: null,
        pay: null,
        cooldownHours: 0,
        selectedId: null,
        scale: 'normal',
        tone: 'neutral',
        rejecting: false,
        resetScroll: true,
    },
};

//------------------------------------------------------------------------------
// 도우미
//------------------------------------------------------------------------------
function el(tag, cls, text) {
    const node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text !== undefined && text !== null) node.textContent = text;
    return node;
}

function fmtDate(ts) {
    if (!ts) return '';
    const d = new Date(ts * 1000);
    return `${d.getFullYear()}.${pad(d.getMonth() + 1)}.${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function todayLine() {
    try {
        return new Date().toLocaleDateString('ko-KR', { year: 'numeric', month: 'long', day: 'numeric', weekday: 'long' });
    } catch (e) {
        return fmtDate(Date.now() / 1000).slice(0, 10);
    }
}

function paragraphs(text) {
    return String(text || '').split(/\n+/).map((s) => s.trim()).filter(Boolean);
}

const isVid = (u) => /\.(webm|mp4|mov)(\?|#|$)/i.test(String(u || '')) || String(u || '').includes('#bndvideo');

function picture(src, cls) {
    if (isVid(src)) {
        const v = document.createElement('video');
        v.className = cls;
        v.src = src;
        v.controls = true;
        v.playsInline = true;
        v.preload = 'metadata';
        v.style.background = '#000';
        return v;
    }
    const img = document.createElement('img');
    img.className = cls;
    img.alt = '';
    img.onerror = () => img.remove();
    img.src = src;
    return img;
}

function kicker(a) {
    if (a.kind === 'gang') return el('span', 'kicker kicker-gang', '갱단 창설');
    if (a.scale === 'scoop') return el('span', 'kicker kicker-scoop', '특종');
    return null;
}

// 한 번 누르면 확인 문구로 바뀌고, 3초 안에 한 번 더 누르면 실행
function confirmButton(label, confirmLabel, cls, onConfirm) {
    const b = el('button', cls, label);
    let armed = false;
    let timer = null;
    b.addEventListener('click', () => {
        if (!armed) {
            armed = true;
            b.textContent = confirmLabel;
            timer = setTimeout(() => {
                armed = false;
                b.textContent = label;
            }, 3000);
            return;
        }
        clearTimeout(timer);
        armed = false;
        b.textContent = label;
        onConfirm();
    });
    return b;
}

let toastTimer = null;
function toast(msg, isError = false) {
    const t = $('toast');
    t.textContent = msg || '';
    t.className = isError ? 'toast error' : 'toast';
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => t.classList.add('hidden'), isError ? 6500 : 5000);
}

function setDeskCount(n) {
    $('deskCount').textContent = n > 0 ? String(n) : '';
}

//------------------------------------------------------------------------------
// 탭
//------------------------------------------------------------------------------
function showTab(tab, load = true) {
    state.tab = tab;
    document.querySelectorAll('.tab').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
    ['news', 'write', 'mine', 'desk'].forEach((t) => $(`tab-${t}`).classList.toggle('hidden', t !== tab));
    if (!load) return;
    if (tab === 'news') refreshNews();
    if (tab === 'write') {
        updateCounters();
        if (state.kind === 'gang') loadGangApps();
    }
    if (tab === 'mine') loadMine();
    if (tab === 'desk') loadDesk();
}

document.querySelectorAll('.tab').forEach((b) => b.addEventListener('click', () => showTab(b.dataset.tab)));

//------------------------------------------------------------------------------
// 신문 (목록 / 기사 보기)
//------------------------------------------------------------------------------
function newsCard(a, lead) {
    const card = el('div', lead ? 'card lead' : 'card');
    const text = el('div', 'card-text');
    const k = kicker(a);
    if (k) text.appendChild(k);
    text.appendChild(el('h3', 'headline', a.title));
    if (a.excerpt) {
        const ex = String(a.excerpt).replace(/\s+/g, ' ');
        text.appendChild(el('p', 'excerpt', ulen(ex) >= 138 ? `${ex}…` : ex));
    }
    text.appendChild(el('div', 'meta', `${a.author} 기자 · ${fmtDate(a.publishedAt)}`));
    card.appendChild(text);
    if (a.image) card.appendChild(picture(a.image, 'card-img'));
    card.addEventListener('click', () => openArticle(a.id));
    return card;
}

function renderNews() {
    const list = $('newsList');
    $('newsView').classList.add('hidden');
    list.classList.remove('hidden');
    list.replaceChildren();
    if (!state.articles.length) {
        const msg = state.role.reporter
            ? '아직 실린 기사가 없어요.\n[기사 쓰기]에서 첫 기사를 써 보세요.'
            : '아직 실린 기사가 없어요.';
        list.appendChild(el('div', 'empty', msg));
        return;
    }
    state.articles.forEach((a, i) => list.appendChild(newsCard(a, i === 0)));
}

async function refreshNews() {
    const res = await nui('list');
    if (res.ok) {
        state.articles = asArray(res.articles);
        if (state.role.editor && typeof res.pendingCount === 'number') setDeskCount(res.pendingCount);
    }
    if (state.tab === 'news') renderNews();
}

function articleBody(a, box) {
    const k = kicker(a);
    if (k) box.appendChild(k);
    box.appendChild(el('h2', 'view-title', a.title));
    const meta = [`글 · ${a.author} 기자`, fmtDate(a.publishedAt || a.createdAt)];
    if (a.reviewer && a.status === 'published') meta.push(`승인 · ${a.reviewer}`);
    box.appendChild(el('div', 'view-meta', meta.join('   |   ')));
    if (a.kind === 'gang' && a.gangLabel) {
        box.appendChild(el('div', 'view-subject', `창설 조직 · ${a.gangLabel}   |   신청자 · ${a.subject || '-'}`));
    } else if (a.subject) {
        box.appendChild(el('div', 'view-subject', `기사 속 인물 · ${a.subject}`));
    }
    if (a.image) box.appendChild(picture(a.image, 'view-img'));
    const body = el('div', 'view-body rich-body');
    body.innerHTML = richArticleHtml(a.content || '');
    box.appendChild(body);
}

function renderArticle(a) {
    const view = $('newsView');
    $('newsList').classList.add('hidden');
    view.classList.remove('hidden');
    view.replaceChildren();

    const back = el('button', 'back', '← 신문으로');
    back.addEventListener('click', renderNews);
    view.appendChild(back);

    const statusText = {
        pending: '아직 검토 중인 기사예요. (쓴 기자와 편집국장만 볼 수 있어요)',
        rejected: `반려된 기사예요. 이유: ${a.rejectReason || '-'}`,
        removed: '내려진 기사예요.',
    }[a.status];
    if (statusText) view.appendChild(el('div', a.status === 'rejected' ? 'view-status rejected' : 'view-status', statusText));

    articleBody(a, view);

    if (a.canTakedown) {
        const actions = el('div', 'view-actions');
        actions.appendChild(confirmButton('기사 내리기', '정말 내릴까요? 한 번 더 누르세요', 'btn btn-red btn-small', async () => {
            const res = await nui('takedown', { id: a.id });
            if (!res.ok) {
                toast(res.error, true);
                return;
            }
            toast(res.message);
            refreshNews();
        }));
        view.appendChild(actions);
    }
    $('tab-news').scrollTop = 0;
}

async function openArticle(id) {
    const res = await nui('article', { id });
    if (!res.ok) {
        toast(res.error, true);
        return;
    }
    showTab('news', false);
    renderArticle(res.article || {});
}

//------------------------------------------------------------------------------
// 기사 쓰기 (기자)
//------------------------------------------------------------------------------

function richArticleHtml(html) { return String(html || "").replace(/<script[\s\S]*?<\/script>/gi, ""); }

function updateCounters() {
    $('titleCount').textContent = `${ulen($('titleInput').value)} / ${state.limits.title}`;
    $('contentCount').textContent = `${ulen($('contentInput').value)} / ${state.limits.content}`;
}

$('titleInput').addEventListener('input', updateCounters);
$('contentInput').addEventListener('input', updateCounters);

async function loadGangApps() {
    const sel = $('gangSelect');
    sel.disabled = true;
    sel.replaceChildren(el('option', null, '불러오는 중…'));
    const res = await nui('gangApps');
    sel.replaceChildren();
    const apps = asArray(res.apps);
    if (!res.available) {
        sel.appendChild(el('option', null, '언더그라운드 모드가 꺼져 있어요'));
        return;
    }
    if (!apps.length) {
        sel.appendChild(el('option', null, '기다리는 갱단 창설 신청이 없어요'));
        return;
    }
    apps.forEach((a) => {
        const o = el('option', null, `#${a.id} "${a.label}" · 신청자 ${a.applicant} · ${a.minutesLeft}분 남음`);
        o.value = String(a.id);
        sel.appendChild(o);
    });
    sel.disabled = false;
}

function setKind(kind) {
    state.kind = kind;
    document.querySelectorAll('#kindSeg button').forEach((b) => b.classList.toggle('on', b.dataset.kind === kind));
    document.querySelectorAll('.gang-only').forEach((x) => x.classList.toggle('hidden', kind !== 'gang'));
    document.querySelectorAll('.normal-only').forEach((x) => x.classList.toggle('hidden', kind === 'gang'));
    if (kind === 'gang') loadGangApps();
}

document.querySelectorAll('#kindSeg button').forEach((b) => b.addEventListener('click', () => setKind(b.dataset.kind)));

async function submitArticle() {
    const title = $('titleInput').value.trim();
    const content = $('contentInput').value.trim();
    if (ulen(title) < 2) return toast('제목을 2글자 이상 써 주세요.', true);
    if (ulen(title) > state.limits.title) return toast(`제목은 ${state.limits.title}글자까지예요.`, true);
    if (ulen(content) < state.limits.contentMin) return toast(`본문을 ${state.limits.contentMin}글자 이상 써 주세요.`, true);
    if (ulen(content) > state.limits.content) return toast(`본문은 ${state.limits.content}글자까지예요.`, true);

    const data = {
        kind: state.kind,
        title,
        content,
        image: $('imageInput').value.trim(),
        subject: $('subjectInput').value.trim(),
        gangApp: 0,
    };
    if (state.kind === 'gang') {
        const v = Number($('gangSelect').value);
        if (!v) return toast('갱단 창설 신청을 골라 주세요.', true);
        data.gangApp = v;
        data.subject = '';
    }

    const btn = $('submitBtn');
    btn.disabled = true;
    const res = await nui('submit', data);
    btn.disabled = false;
    if (!res.ok) {
        toast(res.error, true);
        return;
    }
    ['titleInput', 'contentInput', 'imageInput', 'subjectInput'].forEach((id) => { $(id).value = ''; });
    updateCounters();
    toast(res.message);
    showTab('mine');
}

$('submitBtn').addEventListener('click', submitArticle);

//------------------------------------------------------------------------------
// 내 기사 (기자)
//------------------------------------------------------------------------------
const STATUS = {
    pending: ['검토 중', 'st-pending'],
    published: ['발행', 'st-published'],
    rejected: ['반려', 'st-rejected'],
    removed: ['내려짐', 'st-removed'],
};

async function loadMine() {
    const box = $('mineList');
    box.replaceChildren(el('div', 'empty', '불러오는 중…'));
    const res = await nui('mine');
    box.replaceChildren();
    if (!res.ok) {
        box.appendChild(el('div', 'empty', res.error || '불러오지 못했어요.'));
        return;
    }
    const list = asArray(res.articles);
    if (!list.length) {
        box.appendChild(el('div', 'empty', '아직 쓴 기사가 없어요.'));
        return;
    }
    list.forEach((a) => {
        const row = el('div', 'mine-row');
        const st = STATUS[a.status] || [a.status, 'st-removed'];
        row.appendChild(el('span', `chip ${st[1]}`, st[0]));

        const main = el('div', 'mine-main');
        const title = el('div', 'mine-title', a.title);
        title.addEventListener('click', () => openArticle(a.id));
        main.appendChild(title);

        const sub = [`쓴 날 ${fmtDate(a.createdAt)}`];
        if (a.publishedAt) sub.push(`발행 ${fmtDate(a.publishedAt)}`);
        if (a.scale === 'scoop' && a.status !== 'pending') sub.push('특종');
        if (a.kind === 'gang') sub.push(`갱단 창설 · ${a.gangLabel}`);
        else if (a.subject) sub.push(`인물 · ${a.subject}`);
        main.appendChild(el('div', 'mine-sub', sub.join('  ·  ')));
        if (a.status === 'rejected' && a.rejectReason) main.appendChild(el('div', 'mine-reason', `반려 이유: ${a.rejectReason}`));
        row.appendChild(main);

        if (a.status === 'pending') {
            row.appendChild(confirmButton('취소', '정말 취소?', 'btn btn-ghost btn-small', async () => {
                const r = await nui('withdraw', { id: a.id });
                if (!r.ok) {
                    toast(r.error, true);
                    return;
                }
                toast(r.message);
                loadMine();
            }));
        }
        box.appendChild(row);
    });
}

//------------------------------------------------------------------------------
// 데스크 (편집국장)
//------------------------------------------------------------------------------
function currentDesk() {
    return state.desk.list.find((a) => a.id === state.desk.selectedId);
}

function rankOf(v) {
    const rep = state.desk.rep;
    if (!rep) return '';
    const r = asArray(rep.ranks).find((x) => v >= x.min && v <= x.max);
    return r ? r.name : '';
}

function repDelta() {
    const d = state.desk;
    if (d.tone === 'neutral' || !d.amounts || !d.amounts[d.scale]) return 0;
    return Number(d.amounts[d.scale][d.tone]) || 0;
}

function previewInfo(a) {
    const d = state.desk;
    const lines = [];
    let mood = '';
    if (a.kind === 'gang') {
        lines.push(`발행하면 갱단 "${a.gangLabel}"이(가) 바로 창설돼요. (신청자 ${a.subject}님이 접속해 있어야 해요)`);
    }
    if (!a.hasSubject) {
        lines.push('기사 속 인물이 없어서 평판 변화가 없어요.');
    } else if (d.tone === 'neutral') {
        lines.push(`${a.subject}님의 평판은 바뀌지 않아요. (영향 없음)`);
    } else if (a.selfSubject) {
        lines.push('쓴 기자나 승인하는 사람 자신에 대한 기사라 평판이 안 바뀌어요.');
    } else if (a.cooldown) {
        lines.push(`최근 ${d.cooldownHours}시간 안에 기사로 평판이 바뀐 사람이라 이번엔 평판이 안 바뀌어요.`);
    } else if (!d.rep || typeof a.subjectRep !== 'number') {
        lines.push('언더그라운드 모드(평판)가 꺼져 있거나 인물을 못 찾아서 평판이 안 바뀌어요.');
    } else {
        const delta = repDelta();
        const next = Math.max(d.rep.min, Math.min(d.rep.max, a.subjectRep + delta));
        lines.push(`발행하면 ${a.subject} 평판 ${a.subjectRep} (${rankOf(a.subjectRep)}) → ${next} (${rankOf(next)})   ${delta > 0 ? '+' : ''}${delta}`);
        mood = delta > 0 ? 'up' : 'down';
    }
    const pay = d.pay ? Number(d.pay[d.scale]) || 0 : 0;
    if (pay > 0) lines.push(`원고료 ${Number(pay).toLocaleString('ko-KR')}원 → ${a.author} 기자`);
    return { text: lines.join('\n'), mood };
}

function segButtons(options, current, onPick) {
    const seg = el('div', 'seg');
    options.forEach(([value, label]) => {
        const b = el('button', value === current ? 'on' : '', label);
        b.addEventListener('click', () => onPick(value));
        seg.appendChild(b);
    });
    return seg;
}

function renderDeskList() {
    const box = $('deskList');
    box.replaceChildren();
    state.desk.list.forEach((a) => {
        const item = el('div', a.id === state.desk.selectedId ? 'desk-item sel' : 'desk-item');
        item.appendChild(el('div', 'desk-item-title', a.title));
        let who = '인물 없음';
        if (a.kind === 'gang') who = `갱단 창설 · ${a.gangLabel}`;
        else if (a.subject) who = `인물 · ${a.subject}`;
        item.appendChild(el('div', 'desk-item-sub', `${a.author} 기자 · ${who} · ${fmtDate(a.createdAt)}`));
        item.addEventListener('click', () => selectDesk(a.id));
        box.appendChild(item);
    });
}

function renderDeskDetail() {
    const a = currentDesk();
    const d = state.desk;
    const detail = $('deskDetail');
    const old = detail.querySelector('.desk-article');
    const keepScroll = !d.resetScroll && old ? old.scrollTop : 0;
    d.resetScroll = false;
    detail.replaceChildren();
    if (!a) return;

    const art = el('div', 'desk-article');
    articleBody(a, art);
    detail.appendChild(art);

    const dec = el('div', 'decision');
    const row1 = el('div', 'decision-row');
    row1.append(el('span', 'decision-label', '규모'), segButtons([['normal', '일반'], ['scoop', '특종']], d.scale, (v) => {
        d.scale = v;
        renderDeskDetail();
    }));
    const row2 = el('div', 'decision-row');
    row2.append(el('span', 'decision-label', '방향'), segButtons([['positive', '긍정'], ['negative', '부정'], ['neutral', '영향 없음']], d.tone, (v) => {
        d.tone = v;
        renderDeskDetail();
    }));
    dec.append(row1, row2);

    const info = previewInfo(a);
    dec.appendChild(el('div', info.mood ? `preview ${info.mood}` : 'preview', info.text));

    if (!d.rejecting) {
        const buttons = el('div', 'decision-buttons');
        const publish = el('button', 'btn', '발행하기');
        publish.addEventListener('click', () => decide('publish', publish));
        const reject = el('button', 'btn btn-red', '반려하기');
        reject.addEventListener('click', () => {
            d.rejecting = true;
            renderDeskDetail();
        });
        buttons.append(publish, reject);
        dec.appendChild(buttons);
    } else {
        const box = el('div', 'reject-box');
        const input = el('input', 'input');
        input.id = 'rejectReason';
        input.type = 'text';
        input.maxLength = 200;
        input.placeholder = '반려 이유 (쓴 기자에게 보여요)';
        const ok = el('button', 'btn btn-red', '반려 확정');
        ok.addEventListener('click', () => decide('reject', ok));
        const cancel = el('button', 'btn btn-ghost', '취소');
        cancel.addEventListener('click', () => {
            d.rejecting = false;
            renderDeskDetail();
        });
        box.append(input, ok, cancel);
        dec.appendChild(box);
        setTimeout(() => input.focus(), 0);
    }
    detail.appendChild(dec);
    art.scrollTop = keepScroll;
}

function selectDesk(id) {
    const d = state.desk;
    d.selectedId = id;
    d.scale = 'normal';
    d.tone = 'neutral';
    d.rejecting = false;
    d.resetScroll = true;
    renderDeskList();
    renderDeskDetail();
}

async function loadDesk() {
    const listBox = $('deskList');
    const detail = $('deskDetail');
    listBox.replaceChildren(el('div', 'empty', '불러오는 중…'));
    detail.replaceChildren();
    const res = await nui('pending');
    listBox.replaceChildren();
    if (!res.ok) {
        listBox.appendChild(el('div', 'empty', res.error || '불러오지 못했어요.'));
        return;
    }
    const d = state.desk;
    d.list = asArray(res.articles);
    d.rep = res.rep && typeof res.rep === 'object' && !Array.isArray(res.rep) ? res.rep : null;
    d.amounts = res.amounts || null;
    d.pay = res.pay || null;
    d.cooldownHours = res.cooldownHours || 0;
    setDeskCount(d.list.length);
    if (!d.list.length) {
        listBox.appendChild(el('div', 'empty', '검토를 기다리는 기사가 없어요.'));
        detail.appendChild(el('div', 'empty', '기자가 기사를 보내면 여기에 떠요.'));
        return;
    }
    const keep = d.list.some((a) => a.id === d.selectedId);
    selectDesk(keep ? d.selectedId : d.list[0].id);
}

async function decide(action, button) {
    const a = currentDesk();
    if (!a) return;
    const d = state.desk;
    const payload = { id: a.id, action, scale: d.scale, tone: d.tone, reason: '' };
    if (action === 'reject') {
        const input = $('rejectReason');
        payload.reason = input ? input.value.trim() : '';
        if (ulen(payload.reason) < 2) {
            toast('반려 이유를 2글자 이상 적어 주세요.', true);
            return;
        }
    }
    if (button) button.disabled = true;
    const res = await nui('decide', payload);
    if (button) button.disabled = false;
    if (!res.ok) {
        toast(res.error, true);
        return;
    }
    toast(res.message);
    d.rejecting = false;
    loadDesk();
}

//------------------------------------------------------------------------------
// 발행 속보 배너
//------------------------------------------------------------------------------
let breakingTimer = null;
function showBreaking(info, seconds, command) {
    let badge = '새 기사';
    let plain = true;
    if (info.kind === 'gang') {
        badge = '속보';
        plain = false;
    } else if (info.scale === 'scoop') {
        badge = '특종';
        plain = false;
    }
    const b = $('breakingBadge');
    b.textContent = badge;
    b.className = plain ? 'breaking-badge plain' : 'breaking-badge';
    $('breakingPaper').textContent = info.paper || state.paper;
    $('breakingTitle').textContent = info.title || '';
    $('breakingHint').textContent = `/${command || state.command} 로 읽기`;

    const bar = $('breaking');
    bar.classList.remove('hidden', 'show');
    void bar.offsetWidth; // 애니메이션 다시 시작
    bar.classList.add('show');
    clearTimeout(breakingTimer);
    breakingTimer = setTimeout(() => bar.classList.add('hidden'), (seconds || 12) * 1000);
}

//------------------------------------------------------------------------------
// 게임에서 오는 메시지
//------------------------------------------------------------------------------
function applyRole() {
    document.querySelectorAll('.reporter-only').forEach((x) => x.classList.toggle('hidden', !state.role.reporter));
    document.querySelectorAll('.editor-only').forEach((x) => x.classList.toggle('hidden', !state.role.editor));
}

window.addEventListener('message', (event) => {
    const msg = event.data || {};
    if (msg.action === 'open') {
        const d = msg.data || {};
        state.role = d.role || { reporter: false, editor: false };
        state.paper = d.paper || state.paper;
        state.command = d.command || state.command;
        state.limits = Object.assign({}, state.limits, d.limits || {});
        state.articles = asArray(d.articles);
        $('paperName').textContent = state.paper;
        $('dateLine').textContent = todayLine();
        $('titleInput').maxLength = state.limits.title;
        $('contentInput').maxLength = state.limits.content;
        applyRole();
        setDeskCount(state.role.editor ? d.pendingCount || 0 : 0);
        $('paper').classList.remove('hidden');
        showTab('news', false);
        renderNews();
    } else if (msg.action === 'close') {
        $('paper').classList.add('hidden');
    } else if (msg.action === 'breaking') {
        showBreaking(msg.info || {}, msg.seconds, msg.command);
    }
});

$('closeBtn').addEventListener('click', () => nui('close'));

document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !$('paper').classList.contains('hidden')) {
        e.preventDefault();
        nui('close');
    }
});


// 휴대폰 갤러리에서 사진 · 동영상 고르기
(function () {
    const btn = $('galleryBtn'), box = $('galleryBox');
    if (!btn || !box) return;
    btn.addEventListener('click', async () => {
        if (!box.classList.contains('hidden')) { box.classList.add('hidden'); return; }
        box.classList.remove('hidden');
        box.textContent = '불러오는 중…';
        const res = await nui('gallery');
        box.textContent = '';
        const list = res && res.ok ? asArray(res.list) : [];
        if (!list.length) { box.textContent = (res && res.error) || '휴대폰 갤러리가 비어 있어요. 휴대폰 카메라로 먼저 찍어 주세요.'; return; }
        list.forEach((u) => {
            const cell = document.createElement('div');
            cell.className = 'gal-cell';
            const m = picture(u, 'gal-media');
            if (m.tagName === 'VIDEO') { m.controls = false; m.muted = true; const b = document.createElement('i'); b.textContent = '▶'; cell.appendChild(b); }
            cell.prepend(m);
            cell.addEventListener('click', () => { $('imageInput').value = u; box.classList.add('hidden'); });
            box.appendChild(cell);
        });
    });
})();
