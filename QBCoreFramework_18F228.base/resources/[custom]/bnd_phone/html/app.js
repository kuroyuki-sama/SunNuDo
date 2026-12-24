'use strict';
// ─────────────────────────────────────────────────────────────
// 선누도 휴대폰 화면
// ─────────────────────────────────────────────────────────────
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
const inGame = typeof GetParentResourceName === 'function';

function post(name, data = {}) {
    if (!inGame) return Promise.resolve(window.__mock ? window.__mock(name, data) : {});
    return fetch(`https://${GetParentResourceName()}/${name}`, {
        method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data),
    }).then(r => r.json()).catch(() => ({}));
}

function rpc(name, data = {}, quiet = false) {
    return Promise.resolve(post('rpc', { name, data })).then(r => {
        r = r || { ok: false, error: '응답이 없어요.' };
        if (r.ok === false && r.error && !quiet) showError(r.error);
        return r;
    });
}

const S = {
    open: false, phone: '', contacts: [], badges: { sms: 0, talk: 0, phone: 0, news: 0, insta: 0, service: 0, bank: 0, police: 0 },
    settings: { wallpaper: 'mint', silent: false, lastNews: 0, musicVol: 50 }, wallpapers: [], services: [], radio: [],
    call: null, // { id, number, state: 'ringing'|'calling'|'talking', started }
    camera: false, job: '',
};

// ───────── 도우미 ─────────
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const cssUrl = u => `url("${String(u).replace(/["\\\n\r]/g, '')}")`;
// 사진 · 동영상 (주소 끝이 .webm/.mp4 이거나 #bndvideo 가 붙으면 동영상)
const isVid = u => /\.(webm|mp4|mov)(\?|#|$)/i.test(String(u || '')) || String(u || '').includes('#bndvideo');
const MEDIA = '@media ';
const cell = (u, attrs = '', cls = '') => isVid(u)
    ? `<div ${attrs} class="${cls} vcell"><video src="${esc(u)}" muted preload="metadata" playsinline></video><i>▶</i></div>`
    : `<div ${attrs} class="${cls}" style='background-image:${cssUrl(u)}'></div>`;
const smsPreview = b => String(b || '').startsWith(MEDIA) ? (isVid(String(b).slice(MEDIA.length)) ? '🎬 동영상' : '📷 사진') : b;
function fmtNum(n) {
    n = String(n ?? '');
    if (/^\d{10}$/.test(n)) return `${n.slice(0, 3)}-${n.slice(3, 6)}-${n.slice(6)}`;
    if (/^\d{11}$/.test(n)) return `${n.slice(0, 3)}-${n.slice(3, 7)}-${n.slice(7)}`;
    return n;
}
function contactOf(num) { return S.contacts.find(c => c.number === String(num)); }
function nameOf(num) {
    if (num === S.phone) return '나';
    const c = contactOf(num);
    return c ? c.name : fmtNum(num);
}
function nameify(t) { return String(t ?? '').replace(/\d{7,15}/g, n => nameOf(n)); }
function initial(name) { return esc(String(name || '?').trim().charAt(0) || '?'); }
function ago(ts) {
    ts = Number(ts) || 0;
    if (!ts) return '';
    const d = Math.floor(Date.now() / 1000) - ts;
    if (d < 60) return '방금';
    if (d < 3600) return `${Math.floor(d / 60)}분 전`;
    if (d < 86400) return `${Math.floor(d / 3600)}시간 전`;
    const t = new Date(ts * 1000);
    return `${t.getMonth() + 1}월 ${t.getDate()}일`;
}
function hm(ts) {
    const t = new Date((Number(ts) || 0) * 1000);
    const h = t.getHours();
    return `${h < 12 ? '오전' : '오후'} ${h % 12 || 12}:${String(t.getMinutes()).padStart(2, '0')}`;
}
function money(n) { return Math.floor(Number(n) || 0).toLocaleString('ko-KR') + '원'; }
function mmss(s) { s = Math.max(0, Math.floor(s)); return `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`; }

// ───────── 아이콘 ─────────
const ICON = {
    speaker: '<svg viewBox="0 0 24 24"><path d="M3 9v6h4l5 5V4L7 9H3zm13.5 3A4.5 4.5 0 0 0 14 8v8a4.5 4.5 0 0 0 2.5-4zM14 3.2v2.1a7 7 0 0 1 0 13.4v2.1a9 9 0 0 0 0-17.6z"/></svg>',
    back: '<svg viewBox="0 0 24 24"><path d="M15 5l-7 7 7 7"/></svg>',
    plus: '<svg viewBox="0 0 24 24"><path d="M12 5v14M5 12h14"/></svg>',
    addPerson: '<svg viewBox="0 0 24 24"><circle cx="10" cy="8" r="4"/><path d="M3 21c1-4.5 3.8-7 7-7s6 2.5 7 7M19 8v6M16 11h6"/></svg>',
    info: '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.5"/><path d="M12 11v6M12 7.5v.5"/></svg>',
    menu: '<svg viewBox="0 0 24 24"><path d="M4 7h16M4 12h16M4 17h16"/></svg>',
    user: '<svg viewBox="0 0 24 24"><circle cx="12" cy="8" r="4"/><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6"/></svg>',
    send: '<svg viewBox="0 0 24 24"><path d="M3 20l18-8L3 4v6l12 2-12 2z"/></svg>',
    phoneFill: '<svg viewBox="0 0 24 24"><path d="M6.6 10.8a15.1 15.1 0 0 0 6.6 6.6l2.2-2.2a1 1 0 0 1 1-.25 11.4 11.4 0 0 0 3.6.57 1 1 0 0 1 1 1V20a1 1 0 0 1-1 1A17 17 0 0 1 3 4a1 1 0 0 1 1-1h3.5a1 1 0 0 1 1 1c0 1.25.2 2.46.57 3.58a1 1 0 0 1-.25 1z"/></svg>',
    heart: '<svg viewBox="0 0 24 24"><path d="M12 20.5s-8-4.9-8-11A4.5 4.5 0 0 1 12 6.6 4.5 4.5 0 0 1 20 9.5c0 6.1-8 11-8 11z"/></svg>',
    bubble: '<svg viewBox="0 0 24 24"><path d="M20.5 11.5a8.5 8.5 0 0 1-12.6 7.4L3.5 20l1.2-4.1A8.5 8.5 0 1 1 20.5 11.5z"/></svg>',
};

// 앱 아이콘 (선누도 전용으로 직접 그린 그림)
const APP_ICON = {
    business: '<svg viewBox="0 0 40 40"><path d="M6 14l3-7h22l3 7z" fill="#fff"/><path d="M6 14h28v2.5a4.6 4.6 0 0 1-9.3 0 4.6 4.6 0 0 1-9.3 0 4.6 4.6 0 0 1-9.4 0z" fill="#fff" opacity=".8"/><path d="M9 21v12h22V21" fill="none" stroke="#fff" stroke-width="2.6" stroke-linejoin="round"/><rect x="17" y="25" width="6" height="8" rx="1" fill="#fff"/></svg>',
    unstuck: '<svg viewBox="0 0 40 40"><rect x="12" y="12" width="16" height="16" rx="3" fill="none" stroke="#fff" stroke-width="2.6"/><path d="M20 4v8M20 28v8M4 20h8M28 20h8" stroke="#fff" stroke-width="2.6" stroke-linecap="round"/><path d="M17 7l3-3 3 3M17 33l3 3 3-3M7 17l-3 3 3 3M33 17l3 3-3 3" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>',
    insta: '<svg viewBox="0 0 40 40"><rect x="7" y="9" width="26" height="22" rx="7" fill="none" stroke="#fff" stroke-width="3"/><circle cx="20" cy="20" r="5.5" fill="none" stroke="#fff" stroke-width="3"/><g stroke="#fff" stroke-width="2.4" stroke-linecap="round"><path d="M20 3.5v2.5M28.5 6l-1.3 2M11.5 6l1.3 2"/></g></svg>',
    service: '<svg viewBox="0 0 40 40" fill="#fff"><path d="M20 6l14 7H6z"/><rect x="7" y="30" width="26" height="3" rx="1"/><rect x="9.5" y="15" width="3.2" height="13"/><rect x="16" y="15" width="3.2" height="13"/><rect x="21" y="15" width="3.2" height="13"/><rect x="27.3" y="15" width="3.2" height="13"/></svg>',
    press: '<svg viewBox="0 0 40 40"><rect x="6" y="8" width="28" height="24" rx="4" fill="#1c2b4a"/><rect x="10" y="13" width="12" height="8" rx="1.5" fill="#ffd166"/><rect x="24" y="13" width="6" height="2.2" rx="1" fill="#fff"/><rect x="24" y="17" width="6" height="2.2" rx="1" fill="#fff"/><rect x="10" y="24" width="20" height="2.2" rx="1" fill="#fff" opacity=".8"/><path d="M28 4l3 5" stroke="#ffd166" stroke-width="2" stroke-linecap="round"/></svg>',
    news: '<svg viewBox="0 0 40 40"><rect x="5" y="9" width="30" height="22" rx="4" fill="#e53935"/><text x="20" y="24.5" font-size="10.5" font-weight="900" fill="#fff" text-anchor="middle" font-family="Arial">NEWS</text></svg>',
    bank: '<svg viewBox="0 0 40 40"><circle cx="20" cy="20" r="13" fill="#17a673"/><text x="20" y="26" font-size="17" font-weight="900" fill="#fff" text-anchor="middle" font-family="Arial">$</text></svg>',
    talk: '<svg viewBox="0 0 40 40"><path d="M20 8c8 0 14 5 14 11s-6 11-14 11c-1.3 0-2.6-.1-3.8-.4L9 32l1.8-5.6C7.8 24.4 6 21.8 6 19 6 13 12 8 20 8z" fill="#fff"/><text x="20" y="23.5" font-size="10" font-weight="900" fill="#13a594" text-anchor="middle">톡</text></svg>',
    rec: '<svg viewBox="0 0 40 40"><rect x="15" y="6" width="10" height="18" rx="5" fill="#3a3a3c"/><path d="M10.5 19a9.5 9.5 0 0 0 19 0M20 28.5V34M15 34h10" fill="none" stroke="#3a3a3c" stroke-width="2.6" stroke-linecap="round"/></svg>',
    memo: '<svg viewBox="0 0 40 40"><rect x="8" y="7" width="22" height="26" rx="4" fill="#fff"/><path d="M12 14h12M12 19h10M12 24h7" stroke="#ff9f1a" stroke-width="2.4" stroke-linecap="round"/><path d="M33.5 15.5l-9 9-3.5 1 1-3.5 9-9z" fill="#5c3b00"/></svg>',
    settings: '<svg viewBox="0 0 40 40"><g fill="#e5e5ea"><circle cx="20" cy="20" r="10"/>' +
        Array.from({ length: 8 }, (_, i) => `<rect x="18" y="5" width="4" height="7" rx="1.5" transform="rotate(${i * 45} 20 20)"/>`).join('') +
        '</g><circle cx="20" cy="20" r="4.5" fill="#6e6e73"/></svg>',
    metro: '<svg viewBox="0 0 40 40"><rect x="10" y="6" width="20" height="23" rx="5" fill="#fff"/><rect x="13" y="10" width="14" height="7" rx="1.5" fill="#2b6cd8"/><circle cx="15" cy="23" r="2" fill="#2b6cd8"/><circle cx="25" cy="23" r="2" fill="#2b6cd8"/><path d="M13 29l-3 5M27 29l3 5" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/></svg>',
    music: '<svg viewBox="0 0 40 40"><circle cx="20" cy="27" r="10" fill="#ffd166" opacity=".95"/><rect x="4" y="26.5" width="32" height="9" fill="url(#none)" opacity="0"/><path d="M6 30h28" stroke="#fff" stroke-width="2.2" stroke-linecap="round" opacity=".8"/><path d="M17 8v13.5a3.6 3.6 0 1 1-2.4-3.4V10.5L27 8v11a3.6 3.6 0 1 1-2.4-3.4v-5.2z" fill="#fff"/></svg>',
    stats: '<svg viewBox="0 0 40 40"><circle cx="20" cy="14" r="6" fill="#fff"/><path d="M9 32c1-6.5 5.4-10 11-10s10 3.5 11 10z" fill="#fff"/><path d="M27 9h7M30.5 5.5v7" stroke="#ffd166" stroke-width="2.6" stroke-linecap="round"/></svg>',
    police: '<svg viewBox="0 0 40 40"><path d="M20 6l11 4v8c0 7.5-4.7 13.2-11 16-6.3-2.8-11-8.5-11-16v-8z" fill="#fff"/><path d="M20 12.5l2 4.1 4.5.6-3.3 3.1.8 4.5-4-2.2-4 2.2.8-4.5-3.3-3.1 4.5-.6z" fill="#1d4fb3"/></svg>',
    traffic: '<svg viewBox="0 0 40 40"><rect x="7" y="15" width="26" height="14" rx="4" fill="#3a3630"/><path d="M11 15l3-6h12l3 6M11 29v4M29 29v4" fill="none" stroke="#8f6b16" stroke-width="2.4" stroke-linecap="round"/><circle cx="13" cy="25" r="2" fill="#b43d3d"/><circle cx="27" cy="25" r="2" fill="#b43d3d"/></svg>',
    ems: '<svg viewBox="0 0 40 40"><rect x="7" y="11" width="26" height="22" rx="6" fill="#fff"/><path d="M20 15v14M13 22h14" stroke="#d93636" stroke-width="3" stroke-linecap="round"/><path d="M12 8h16" stroke="#fff" stroke-width="3" stroke-linecap="round"/></svg>',
    cityhall: '<svg viewBox="0 0 40 40" fill="#45484d"><path d="M20 5l15 8H5zM8 15h4v15H8zM18 15h4v15h-4zM28 15h4v15h-4zM5 33h30v3H5z"/><circle cx="20" cy="10" r="1.6" fill="#2e8b57"/></svg>',
    group: '<svg viewBox="0 0 40 40"><circle cx="14" cy="15" r="5" fill="#fff"/><circle cx="27" cy="15" r="5" fill="#fff" opacity=".75"/><path d="M5 32c.8-6 4.4-9 9-9s8.2 3 9 9z" fill="#fff"/><path d="M22 24.5c1.3-1 2.9-1.5 5-1.5 4.6 0 8.2 3 9 9H24c-.3-3-1-5.5-2-7.5z" fill="#fff" opacity=".75"/></svg>',
    property: '<svg viewBox="0 0 40 40"><path d="M5 19L20 7l15 12v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2z" fill="#fff"/><path d="M15 35V23h10v12" fill="#3a9d68"/><path d="M20 13l3 4h-2v3h-2v-3h-2z" fill="#3a9d68"/></svg>',
    phone: '<svg viewBox="0 0 40 40"><path transform="translate(8 8)" fill="#fff" d="M6.6 10.8a15.1 15.1 0 0 0 6.6 6.6l2.2-2.2a1 1 0 0 1 1-.25 11.4 11.4 0 0 0 3.6.57 1 1 0 0 1 1 1V20a1 1 0 0 1-1 1A17 17 0 0 1 3 4a1 1 0 0 1 1-1h3.5a1 1 0 0 1 1 1c0 1.25.2 2.46.57 3.58a1 1 0 0 1-.25 1z"/></svg>',
    sms: '<svg viewBox="0 0 40 40"><path d="M20 9c7.7 0 13 4.6 13 10.3S27.7 29.5 20 29.5c-1.6 0-3.1-.2-4.5-.6L9 31.5l2-4.8c-2.5-1.9-4-4.5-4-7.4C7 13.6 12.3 9 20 9z" fill="#fff"/></svg>',
    camera: '<svg viewBox="0 0 40 40"><path d="M8 14h5l2.5-3.5h9L27 14h5a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V16a2 2 0 0 1 2-2z" fill="#2c2c2e"/><circle cx="20" cy="22" r="5.5" fill="#d9d9de"/><circle cx="20" cy="22" r="3.4" fill="#2c2c2e"/></svg>',
    gallery: '<svg viewBox="0 0 40 40">' +
        ['#ff9500', '#ffcc00', '#34c759', '#30b0c7', '#007aff', '#af52de', '#ff2d55', '#ff3b30'].map((c, i) =>
            `<ellipse cx="20" cy="11.5" rx="4.2" ry="8" fill="${c}" opacity=".9" transform="rotate(${i * 45} 20 20)"/>`).join('') + '</svg>',
};

// iOS 18 톤 아이콘 (흰 글리프 · 64 단위) · 배경은 ios.css
Object.assign(APP_ICON, {
    phone: '<svg viewBox="0 0 64 64"><path fill="#fff" d="M23.3 14.5c-1-1.6-3.1-2-4.6-1l-3.4 2.3c-2.3 1.6-3.3 4.5-2.4 7.2 3.6 11 11.9 19.6 22.6 23.6 2.7 1 5.6.1 7.3-2.1l2.4-3.2c1.1-1.5.8-3.6-.7-4.7l-5.3-3.8c-1.4-1-3.4-.8-4.5.5l-1.9 2.2c-4.6-2.2-8.3-6-10.4-10.7l2.3-1.8c1.4-1.1 1.7-3 .8-4.5z"/></svg>',
    sms: '<svg viewBox="0 0 64 64"><path fill="#fff" d="M32 13c11.6 0 21 7.6 21 17s-9.4 17-21 17c-2.1 0-4.2-.3-6.1-.8-2.4 2.2-5.6 3.6-9.4 3.8 1.6-1.8 2.6-3.8 2.9-6C14.4 40.9 11 35.8 11 30c0-9.4 9.4-17 21-17z"/></svg>',
    camera: '<svg viewBox="0 0 64 64"><path fill="#2c2c2e" d="M14 22h7l3.5-5h15L43 22h7a3 3 0 0 1 3 3v19a3 3 0 0 1-3 3H14a3 3 0 0 1-3-3V25a3 3 0 0 1 3-3z"/><circle cx="32" cy="34" r="9" fill="#e9e9ee"/><circle cx="32" cy="34" r="6" fill="#2c2c2e"/><circle cx="46" cy="27.5" r="1.6" fill="#e9e9ee"/></svg>',
    talk: '<svg viewBox="0 0 64 64"><path fill="#3C1E1E" d="M32 14c11 0 20 7 20 15.8S43 45.5 32 45.5c-1.5 0-3-.1-4.4-.4L19 50l2.3-7.4C15.6 39.8 12 35.1 12 29.8 12 21 21 14 32 14z"/><circle cx="24" cy="30" r="2.6" fill="#FEE500"/><circle cx="32" cy="30" r="2.6" fill="#FEE500"/><circle cx="40" cy="30" r="2.6" fill="#FEE500"/></svg>',
    bank: '<svg viewBox="0 0 64 64"><rect x="12" y="16" width="40" height="27" rx="5" fill="#ffb340"/><rect x="12" y="21" width="40" height="27" rx="5" fill="#30d158"/><rect x="12" y="26" width="40" height="24" rx="5" fill="#0a84ff"/><path d="M12 36h40" stroke="#000" stroke-opacity=".18" stroke-width="2"/><path fill="#fff" d="M38 42.5h8v2h-8z"/></svg>',
    news: '<svg viewBox="0 0 64 64"><rect x="14" y="15" width="30" height="35" rx="4" fill="#fff"/><path d="M44 24h5a2 2 0 0 1 2 2v19.5a4.5 4.5 0 0 1-9 0V24z" fill="#fff" opacity=".7"/><rect x="19" y="21" width="20" height="9" rx="1.5" fill="#e2152a"/><path d="M19 35h20M19 40h20M19 45h13" stroke="#e2152a" stroke-width="2.4" stroke-linecap="round" opacity=".55"/></svg>',
    music: '<svg viewBox="0 0 64 64"><path fill="#fff" d="M26 17.5l20-4.3v25.3a5.6 5.6 0 1 1-3.4-5.2V21.4l-13.2 2.8v19.4a5.6 5.6 0 1 1-3.4-5.2z"/></svg>',
    memo: '<svg viewBox="0 0 64 64"><rect x="0" y="0" width="64" height="17" fill="#ffd23f"/><path d="M14 28h36M14 37h36M14 46h36" stroke="#c7c7cc" stroke-width="1.6"/></svg>',
    rec: '<svg viewBox="0 0 64 64"><path d="M12 32h4M19 26v12M24 20v24M29 27v10M34 15v34M39 23v18M44 28v8M49 31v2" stroke="#ff453a" stroke-width="3" stroke-linecap="round"/></svg>',
    settings: '<svg viewBox="0 0 64 64"><g fill="#fff"><circle cx="32" cy="32" r="17"/>' +
        Array.from({ length: 12 }, (_, i) => `<rect x="29.5" y="9" width="5" height="9" rx="1.5" transform="rotate(${i * 30} 32 32)"/>`).join('') +
        '</g><circle cx="32" cy="32" r="11" fill="#7d7d84"/><circle cx="32" cy="32" r="6.5" fill="#fff"/></svg>',
});

APP_ICON.bike = '<svg viewBox="0 0 64 64" fill="none" stroke="#fff" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"><circle cx="18" cy="40" r="9"/><circle cx="46" cy="40" r="9"/><path d="M18 40l9-15h14l5 15M27 25l7 15h-16M24 19h7M38 25l2-6h5"/></svg>';

const APPS = {
    insta:    { label: '선스타그램', open: () => appInsta() },
    service:  { label: '서비스', open: () => appService() },
    news:     { label: '뉴스', open: () => appNews() },
    press:    { label: '방송국', open: () => post('openMdt', { app: 'press' }) },   // 기자(reporter) 전용 MDT
    stats:    { label: '내 정보', open: () => appStats() },
    police:   { label: '경찰청', open: () => post('openMdt', { app: 'police' }) },           // 경찰(police) 전용 MDT
    traffic:  { label: '교통공사', open: () => post('openMdt', { app: 'traffic' }) },
    ems:      { label: 'EMS', open: () => post('openMdt', { app: 'ems' }) },
    cityhall: { label: '시청', open: () => post('openMdt', { app: 'cityhall' }) },
    property: { label: '부동산', open: () => post('openMdt', { app: 'property' }) },
    group:    { label: '갱단', open: () => post('openMdt', { app: 'group' }) },   // 갱단 MDT (갱단에 들어간 사람만 보여요)
    bank:     { label: '은행', open: () => appBank() },
    talk:     { label: '톡톡', open: () => appTalk() },
    rec:      { label: '녹음', open: () => appRec() },
    memo:     { label: '메모', open: () => appMemo() },
    metro:    { label: '지하철', open: () => appMetro() },
    bike:     { label: '자전거', open: () => appBike() },
    unstuck:  { label: '끼임 탈출', open: () => appUnstuck() },
    music:    { label: '선포티파이', open: () => appMusic() },
    settings: { label: '설정', open: () => appSettings() },
    phone:    { label: '전화', open: () => appPhone() },
    sms:      { label: '문자', open: () => appSms() },
    camera:   { label: '카메라', open: () => openCamera() },
    gallery:  { label: '갤러리', open: () => appGallery() },
    business: { label: '사업체', open: () => (S.business ? post('openMdt', { app: 'business' }) : appDelivery()) },   // 소속이 있으면 MDT, 없으면 배달 주문
};
const HOME_APPS = ['insta', 'property', 'service', 'news', 'bank', 'talk', 'rec', 'memo', 'music', 'metro', 'bike', 'stats', 'unstuck', 'settings'];
const DOCK_APPS = ['phone', 'sms', 'camera', 'gallery'];
const BADGE_OF = { phone: 'phone', sms: 'sms', talk: 'talk', news: 'news', insta: 'insta', service: 'service', bank: 'bank', police: 'police' };
const CLEAR_ON_OPEN = ['insta', 'service', 'bank', 'police'];   // 앱을 열면 빨간 숫자를 지워요

// ───────── 홈 화면 ─────────
function appHtml(id) {
    const a = APPS[id];
    const key = BADGE_OF[id];
    const n = key ? S.badges[key] : 0;
    return `<button class="app" data-app="${id}"><div class="ic i-${id}">${APP_ICON[id]}</div><span class="lb">${a.label}</span>${n > 0 ? `<span class="badge">${n > 99 ? '99+' : n}</span>` : ''}</button>`;
}
// ───────── 홈 화면 쪽 넘기기 (마우스로 끌기 · 휠) ─────────
function homePage(n, anim = true) {
    S.page = Math.max(0, Math.min((S.pageCount || 1) - 1, n));
    const t = $('#grid');
    t.style.transition = anim ? 'transform .32s cubic-bezier(.2,.8,.2,1)' : 'none';
    t.style.transform = `translateX(${-S.page * 100}%)`;
    $('#pdots').innerHTML = (S.pageCount || 1) > 1 ? Array.from({ length: S.pageCount }, (_, i) => `<i class="${i === S.page ? 'on' : ''}"></i>`).join('') : '';
}
(() => {
    const box = $('#pages');
    let sx = null, dx = 0, wheelAt = 0;
    box.addEventListener('pointerdown', e => { sx = e.clientX; dx = 0; S.swiped = false; });
    window.addEventListener('pointermove', e => {
        if (sx === null) return;
        dx = e.clientX - sx;
        if (Math.abs(dx) > 8) { S.swiped = true; const t = $('#grid'); t.style.transition = 'none'; t.style.transform = `translateX(calc(${-S.page * 100}% + ${dx}px))`; }
    });
    window.addEventListener('pointerup', () => {
        if (sx === null) return;
        sx = null;
        homePage(S.page + (dx < -50 ? 1 : dx > 50 ? -1 : 0));
    });
    box.addEventListener('click', e => { if (S.swiped) { e.stopPropagation(); e.preventDefault(); S.swiped = false; } }, true);   // 끌었으면 앱이 안 열려요
    box.addEventListener('wheel', e => {
        const d = Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY;
        if (Math.abs(d) < 20 || Date.now() - wheelAt < 400) return;
        wheelAt = Date.now();
        homePage(S.page + (d > 0 ? 1 : -1));
    }, { passive: true });
})();

// ───────── 홈 위젯: 선포티파이 (지금 재생) · 지하철 (가까운 역 다음 열차) ─────────
const MW = { at: 0, data: null, busy: false };
function widgetsHtml() {
    let k = '재생 중인 음악 없음', t = '선포티파이', sub = '눌러서 열기', on = false;
    if (M.radio) {
        const st = (S.radio || []).find(x => x.id === M.radio) || { label: M.radio };
        k = '지금 재생 중'; t = M.now && M.now.song ? M.now.song : st.label; sub = M.now && M.now.artist ? M.now.artist : 'GTA 라디오'; on = true;
    } else if (M.index >= 0 && M.q[M.index]) {
        k = M.audio.paused ? '일시 정지' : '지금 재생 중'; t = M.q[M.index].title; sub = M.src === 'lib' ? '선누도 음악' : '내 음악'; on = !M.audio.paused;
    }
    const d = MW.data;
    let metro = '<div class="w-k" style="opacity:1"><span class="w-dim">지하철 정보 없음</span></div>';
    if (d && d.ok) {
        const best = [[d.upLabel, d.up], [d.downLabel, d.down]].filter(x => x[1] && x[1][0]).sort((a, b) => a[1][0].sec - b[1][0].sec)[0];
        const big = best ? (best[1][0].sec <= 15 ? '<div class="w-big now">곧 도착</div>' : `<div class="w-big">${Math.ceil(best[1][0].sec / 60)}<small>분</small></div>`) : '<div class="w-big now" style="color:inherit;font-size:17px">운행 정보 없음</div>';
        metro = `<div class="w-st"><i></i>${esc(d.name)}역</div><div class="w-k" style="opacity:1"><span class="w-dim">${best ? esc(best[0]) + ' 방면' : ''}</span></div>${big}` +
            `<div class="w-dim" style="margin-top:2px">${best && best[1][1] ? '다음 ' + esc(etaText(best[1][1])) : ''}</div>`;
    }
    return `<div class="wcell" data-w="music"><div class="widget glass"><div class="w-top"><div class="w-art ${on ? 'on' : ''}">♪</div><div class="w-ic i-music">${APP_ICON.music}</div></div>` +
        `<div class="w-k">${esc(k)}</div><div class="w-t">${esc(t)}</div><div class="w-s">${esc(sub)}</div></div><span class="lb">선포티파이</span></div>` +
        `<div class="wcell" data-w="metro"><div class="widget light">${metro}</div><span class="lb">지하철</span></div>`;
}
async function metroWidgetLoad() {
    if (MW.busy || Date.now() - MW.at < 15000) return;
    MW.busy = true;
    const r = await rpc('metro.near', {}, true);
    MW.busy = false; MW.at = Date.now(); MW.data = r;
    if (S.open && !topView()) renderHome();
}

function renderHome() {
    const jobApp = ({ reporter: 'press', police: 'police', traffic: 'traffic', ambulance: 'ems', cityhall: 'cityhall' })[S.job];
    const apps = HOME_APPS.concat(jobApp ? [jobApp] : []).concat(S.gang && S.gang !== 'none' ? ['group'] : []).concat(['business']);
    // 첫 쪽은 위젯 아래 4줄 (16개), 다음 쪽부터 6줄 (24개)
    const pages = [apps.slice(0, 16)];
    for (let i = 16; i < apps.length; i += 24) pages.push(apps.slice(i, i + 24));
    $('#grid').innerHTML = pages.map((p, i) => `<div class="page grid">${i === 0 ? widgetsHtml() : ''}${p.map(appHtml).join('')}</div>`).join('');
    S.pageCount = pages.length;
    homePage(S.page || 0, false);
    $('#dock').innerHTML = DOCK_APPS.map(appHtml).join('');
    $$('#home .app').forEach(b => b.onclick = () => { const id = b.dataset.app; if (CLEAR_ON_OPEN.includes(id)) S.badges[id] = 0; APPS[id].open(); });
    $$('#home .wcell').forEach(w => w.onclick = () => w.dataset.w === 'music' ? appMusic(M.radio ? 'radio' : (M.src === 'lib' ? 'lib' : 'mine')) : appMetro());
    if (S.open) metroWidgetLoad();
}
function applyWallpaper() {
    document.body.classList.toggle('dark-ui', !!S.settings.dark);
    const w = S.wallpapers.find(x => x.id === S.settings.wallpaper) || S.wallpapers[0];
    const css = w ? w.css : '#3fa86b';
    $('#screen').style.background = S.settings.dark ? `linear-gradient(rgba(0,0,0,.3), rgba(0,0,0,.3)), ${css}` : css;   // 다크 모드: 배경화면을 살짝 어둡게
}

// ───────── 화면 쌓기 ─────────
const stack = [];
function view({ title = '', titleHtml = '', dark = false, cls = '', actions = [], noBody = false, flush = false }) {
    const v = document.createElement('div');
    v.className = `view${dark ? ' dark' : ''}${cls ? ' ' + cls : ''}`;
    v.innerHTML = `<div class="head"><button class="btn back">${ICON.back}</button><h1>${titleHtml || esc(title)}</h1>` +
        (actions.length ? actions.map((a, i) => `<button class="btn act" data-i="${i}">${a.html}</button>`).join('') : '<span class="btn"></span>') +
        `</div>${noBody ? '' : `<div class="body${flush ? ' flush' : ''}"></div>`}`;
    $('.back', v).onclick = back;
    $$('.act', v).forEach(b => b.onclick = () => actions[+b.dataset.i].fn());
    $('#apps').appendChild(v);
    stack.push(v);
    syncBars();
    return v;
}
function topView() { return stack[stack.length - 1]; }
function back() {
    const v = stack.pop();
    if (v) { if (v.onLeave) v.onLeave(); v.remove(); }
    syncBars();
    const t = topView();
    if (t && t.refresh) t.refresh();
    if (!t) renderHome();
}
function goHome() {
    while (stack.length) { const v = stack.pop(); if (v.onLeave) v.onLeave(); v.remove(); }
    closeOverlays();
    syncBars();
    renderHome();
}
function syncBars() {
    const t = topView();
    const darkText = (t && !t.classList.contains('dark')) && $('#call').classList.contains('hidden') && !document.body.classList.contains('dark-ui');
    $('.statusbar').classList.toggle('dark', !!darkText);
    $('#homebar').classList.toggle('dark', !!darkText);
}
function closeOverlays() { $$('.sheet-wrap, .viewer').forEach(e => e.remove()); }

// ───────── 확인 창 · 입력 창 ─────────
function sheet({ title, sub = '', ok = '확인', cancel = '취소', red = false, input = null }) {
    return new Promise(resolve => {
        const w = document.createElement('div');
        w.className = 'sheet-wrap';
        w.innerHTML = `<div class="sheet"><div class="st">${esc(title)}</div>${sub ? `<div class="ss">${esc(sub)}</div>` : ''}` +
            (input ? `<div style="padding:0 14px 12px"><input class="field" maxlength="${input.max || 400}" placeholder="${esc(input.placeholder || '')}" value="${esc(input.value || '')}"></div>` : '') +
            `<div class="sb">${cancel ? `<button data-r="0">${esc(cancel)}</button>` : ''}<button data-r="1" class="${red ? 'red' : ''}">${esc(ok)}</button></div></div>`;
        $('#screen').appendChild(w);
        const inp = $('input', w);
        if (inp) setTimeout(() => inp.focus(), 50);
        const done = r => { w.remove(); resolve(input ? (r ? inp.value.trim() : null) : r); };
        $$('button', w).forEach(b => b.onclick = () => done(b.dataset.r === '1'));
        if (inp) inp.onkeydown = e => { if (e.key === 'Enter') done(true); };
    });
}

// 여러 개 중 하나 고르기 (취소하면 null)
function choose(title, items) {
    return new Promise(resolve => {
        const w = document.createElement('div');
        w.className = 'sheet-wrap';
        w.innerHTML = `<div class="sheet"><div class="st">${esc(title)}</div><div class="sb" style="flex-direction:column">` +
            items.map(it => `<button data-k="${esc(it.k)}" class="${it.red ? 'red' : ''}">${esc(it.label)}</button>`).join('') + '<button data-k="">취소</button></div></div>';
        $('#screen').appendChild(w);
        $$('button', w).forEach(b => b.onclick = () => { w.remove(); resolve(b.dataset.k || null); });
    });
}

// ───────── 알림 ─────────
let bannerTimer = null;
function banner(app, title, body, onClick, isError = false) {
    if (!S.open) return toast(app, title, body);
    const b = $('#banner');
    b.className = 'banner' + (isError ? ' error-banner' : '');
    b.innerHTML = `${app ? `<div class="mini i-${app}">${APP_ICON[app]}</div>` : ''}<div><div class="bt">${esc(title)}</div><div class="bs">${esc(body)}</div></div>`;
    b.onclick = () => { b.classList.add('hidden'); if (onClick) onClick(); };
    clearTimeout(bannerTimer);
    bannerTimer = setTimeout(() => b.classList.add('hidden'), isError ? 3200 : 4500);
}
function showError(msg) { banner(null, '알림', msg, null, true); }
// 휴대폰이 닫혀 있을 때 앱 알림: 오른쪽 아래에 휴대폰 윗부분만 쏙 올라와서 알려 줘요 (다이내믹 아일랜드 모양)
const PEEK = { cur: null, ring: null, timer: null };
function peekShow(item) {
    const el = $('#peek');
    const a = APPS[item.app];
    const person = item.app === 'phone' || item.app === 'sms';
    const av = person ? `<div class="pk-av">${initial(item.title)}</div>` : `<div class="pk-av ic i-${item.app}">${APP_ICON[item.app] || ''}</div>`;
    const w = S.wallpapers.find(x => x.id === S.settings.wallpaper) || S.wallpapers[0];
    $('.pk-screen', el).style.background = w ? w.css : '#3fa86b';
    const oncall = item.ring === 'call';   // 통화 중에 휴대폰을 내리면: 작은 통화 카드
    $('.pk-pill', el).innerHTML = av +
        `<div class="pk-txt"><div class="pk-app">${oncall ? '통화 중' : esc(a ? a.label : '알림')}</div><div class="pk-t">${esc(item.title)}</div>${oncall ? `<div class="pk-b pk-timer">${callClock()}</div>` : (item.body && !item.ring ? `<div class="pk-b">${esc(item.body)}</div>` : '')}</div>` +
        (oncall ? `<div class="pk-btn no">${ICON.phoneFill}</div>` : item.ring ? `<div class="pk-btn no">${ICON.phoneFill}</div><div class="pk-btn yes">${ICON.phoneFill}</div>` : '');
    $('.pk-hint', el).textContent = oncall ? 'X 끊기 · M 휴대폰 열기' : item.ring ? 'M 휴대폰 열어 받기 · X 거절' : '';
    $('.pk-pill', el).classList.toggle('ring', item.ring === true);
    clearInterval(PEEK.tick);
    if (oncall) PEEK.tick = setInterval(() => { const t = $('#peek .pk-timer'); if (t) t.textContent = callClock(); }, 1000);
    const d = new Date();
    $('.pk-clock', el).textContent = `${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}`;
    el.classList.remove('hidden');
    el.classList.remove('up'); void el.offsetWidth; el.classList.add('up');
    PEEK.cur = item;
}
function callClock() { return S.call && S.call.state === 'talking' ? mmss((Date.now() - S.call.started) / 1000) : '연결 중…'; }
function callPeek() { if (!S.open && S.call && S.call.state !== 'ringing') S.ringToast = toast('phone', S.call.agency || nameOf(S.call.number), '', 'call'); }
function peekHide() {
    clearInterval(PEEK.tick);
    const el = $('#peek');
    el.classList.remove('up');
    PEEK.cur = null;
}
function toast(app, title, body, ring = false) {
    if (S.open) return { remove() {} };
    const item = { app, title, body, ring };
    clearTimeout(PEEK.timer);
    if (ring) PEEK.ring = item;
    peekShow(item);
    if (!ring) {
        // 몇 초 뒤 내려가요. 전화가 오는 중이었으면 다시 전화 알림으로
        PEEK.timer = setTimeout(() => { if (PEEK.ring) peekShow(PEEK.ring); else peekHide(); }, 4800);
    }
    return { remove() { if (PEEK.ring === item) PEEK.ring = null; if (PEEK.cur === item) peekHide(); } };
}

// 게임 알림 (돈 들어옴 · 오류 · 안내 등) → 휴대폰 알림
const SYS = {
    success: { t: '완료', c: '#34c759', i: '✓' }, error: { t: '알림', c: '#ff3b30', i: '!' },
    police: { t: '경찰', c: '#0a84ff', i: '🚓' }, ambulance: { t: 'EMS', c: '#ff453a', i: '🚑' },
    warning: { t: '주의', c: '#ff9f0a', i: '!' }, primary: { t: '알림', c: '#5e5ce6', i: 'i' },
};
function sysNotify(m) {
    const k = SYS[m.type] || SYS.primary;
    const title = m.title || k.t;
    if (S.open && !S.camera) {
        const b = $('#banner');
        b.className = 'banner' + (m.type === 'error' ? ' error-banner' : '');
        b.innerHTML = `<div class="mini sysic" style="background:${k.c}">${k.i}</div><div><div class="bt">${esc(title)}</div><div class="bs" style="white-space:normal">${esc(m.text)}</div></div>`;
        b.onclick = () => b.classList.add('hidden');
        clearTimeout(bannerTimer);
        bannerTimer = setTimeout(() => b.classList.add('hidden'), Math.max(2500, Math.min(10000, m.length || 4500)));
        return;
    }
    const t = document.createElement('div');
    t.className = 'toast sys';
    t.innerHTML = `<div class="sysic" style="background:${k.c}">${k.i}</div><div style="min-width:0;flex:1"><div class="bt">${esc(title)}<span class="sysnow">지금</span></div><div class="bs">${esc(m.text)}</div></div>`;
    const box = $('#systoasts');
    box.prepend(t);
    while (box.children.length > 4) box.lastElementChild.remove();
    setTimeout(() => { t.classList.add('out'); setTimeout(() => t.remove(), 300); }, Math.max(2500, Math.min(10000, m.length || 5000)));
}

// ───────── 연락처 고르기 ─────────
function pickContacts({ title = '사람 고르기', multi = true, okLabel = '완료', exclude = [] }) {
    return new Promise(resolve => {
        const chosen = new Set();
        const v = view({ title, actions: [{ html: okLabel, fn: () => { const r = [...chosen]; back(); resolve(r); } }] });
        v.onLeave = () => resolve(null);
        const body = $('.body', v);
        const draw = () => {
            const list = S.contacts.filter(c => !exclude.includes(c.number));
            body.innerHTML = `<div class="label">번호로 추가</div><div style="display:flex;gap:6px"><input class="field" id="pk-num" placeholder="전화번호 숫자" inputmode="numeric"><button class="big" style="width:70px;margin:0 0 9px" id="pk-add">추가</button></div>` +
                `<div class="label">연락처</div><div class="card">` +
                (list.length ? list.map(c => `<div class="pick${chosen.has(c.number) ? ' on' : ''}" data-n="${esc(c.number)}">${multi ? '<span class="box"></span>' : ''}<div class="avatar" style="width:34px;height:34px;font-size:14px">${initial(c.name)}</div><div class="main"><div class="t">${esc(c.name)}</div><div class="s">${fmtNum(c.number)}</div></div></div>`).join('') : '<div class="empty">저장된 연락처가 없어요.<br>위에서 번호로 추가할 수 있어요.</div>') +
                `</div>` + ([...chosen].filter(n => !contactOf(n)).length ? `<div class="label">번호로 추가한 사람</div><div class="card">${[...chosen].filter(n => !contactOf(n)).map(n => `<div class="pick on" data-n="${esc(n)}"><span class="box"></span><div class="main"><div class="t">${fmtNum(n)}</div></div></div>`).join('')}</div>` : '');
            $$('.pick', body).forEach(p => p.onclick = () => {
                const n = p.dataset.n;
                if (!multi) { v.onLeave = null; back(); resolve([n]); return; }
                chosen.has(n) ? chosen.delete(n) : chosen.add(n);
                draw();
            });
            $('#pk-add', body).onclick = () => {
                const n = $('#pk-num', body).value.replace(/\D/g, '');
                if (n.length < 3) return showError('번호를 확인해 주세요.');
                if (!multi) { v.onLeave = null; back(); resolve([n]); return; }
                chosen.add(n); draw();
            };
        };
        v.querySelector('.act').onclick = () => { v.onLeave = null; const r = [...chosen]; back(); resolve(r); };
        draw();
    });
}

async function reloadContacts() {
    const r = await rpc('contacts.list', {}, true);
    if (r.ok) S.contacts = r.list || [];
}

// ═════════════════════════════ 전화 ═════════════════════════════
function appPhone(startTab = 'keypad') {
    S.badges.phone = 0;
    const v = view({ title: '전화', noBody: true });
    const body = document.createElement('div');
    body.className = 'body';
    const tabs = document.createElement('div');
    tabs.className = 'tabs';
    tabs.innerHTML = [['recent', '최근 기록', '<path d="M12 3a9 9 0 1 0 9 9h-2a7 7 0 1 1-7-7zm-1 4v6l5 3 .8-1.3-4.3-2.6V7z"/>'],
        ['contacts', '연락처', '<circle cx="12" cy="8" r="4"/><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6z"/>'],
        ['keypad', '키패드', [0, 1, 2].map(r => [0, 1, 2].map(c => `<circle cx="${6 + c * 6}" cy="${5 + r * 6}" r="2.2"/>`).join('')).join('')]]
        .map(([id, lb, p]) => `<button data-t="${id}"><svg viewBox="0 0 24 24">${p}</svg>${lb}</button>`).join('');
    v.appendChild(body);
    v.appendChild(tabs);
    let tab = startTab, dial = '';
    const act = $('.head span.btn, .head .act', v);

    const draw = async () => {
        $$('button', tabs).forEach(b => b.classList.toggle('on', b.dataset.t === tab));
        $('h1', v).textContent = { recent: '최근 기록', contacts: '연락처', keypad: '키패드' }[tab];
        act.innerHTML = tab === 'contacts' ? ICON.plus : '';
        act.onclick = tab === 'contacts' ? () => contactEdit() : null;
        if (tab === 'keypad') {
            const keys = [['1', ''], ['2', 'ABC'], ['3', 'DEF'], ['4', 'GHI'], ['5', 'JKL'], ['6', 'MNO'], ['7', 'PQRS'], ['8', 'TUV'], ['9', 'WXYZ'], ['*', ''], ['0', '+'], ['#', '']];
            body.innerHTML = `<div class="dial-num" id="dn">${fmtNum(dial)}</div><div style="text-align:center;font-size:13px;color:#0a84ff;height:18px">${dial && contactOf(dial) ? esc(contactOf(dial).name) : ''}</div>` +
                `<div class="keypad">${keys.map(([k, s]) => `<button class="key" data-k="${k}">${k}<small>${s}</small></button>`).join('')}</div>` +
                `<div class="dial-actions"><span></span><button class="callbtn" id="dial-call">${ICON.phoneFill}</button><button class="key" id="dial-del" style="background:none;font-size:22px">${dial ? '⌫' : ''}</button></div>`;
            $$('.key[data-k]', body).forEach(k => k.onclick = () => { if (dial.length < 15) { dial += k.dataset.k.replace(/\D/g, ''); draw(); } });
            $('#dial-del', body).onclick = () => { dial = dial.slice(0, -1); draw(); };
            $('#dial-call', body).onclick = () => dial && startCall(dial);
        } else if (tab === 'recent') {
            body.innerHTML = '<div class="empty">불러오는 중…</div>';
            const r = await rpc('call.history');
            if (tab !== 'recent') return;
            const list = r.list || [];
            body.innerHTML = list.length ? `<div class="card" style="margin-top:6px">${list.map((c, i) => `<div class="row" data-i="${i}"><div class="main"><div class="t" style="${c.status === 'missed' && !c.out ? 'color:#ff3b30' : ''}">${esc(nameOf(c.number))}</div><div class="s">${c.out ? '발신' : (c.status === 'missed' ? '부재중' : '수신')}</div></div><div class="r">${ago(c.at)}</div><button class="info-btn" data-n="${esc(c.number)}" title="정보 · 연락처 추가">${ICON.info}</button></div>`).join('')}</div>` : '<div class="empty">통화 기록이 없어요.</div>';
            $$('.row', body).forEach(rw => rw.onclick = e => { if (e.target.closest('.info-btn')) return; startCall(list[+rw.dataset.i].number); });
            $$('.info-btn', body).forEach(b => b.onclick = () => numberInfo(b.dataset.n));
        } else {
            await reloadContacts();
            if (tab !== 'contacts') return;
            body.innerHTML = `<div class="card" style="margin-top:6px"><div class="row" style="cursor:default"><div class="avatar">${initial('나')}</div><div class="main"><div class="t">내 번호</div><div class="s">${fmtNum(S.phone)}</div></div></div></div>` +
                (S.contacts.length ? `<div class="section-title">연락처 ${S.contacts.length}개</div><div class="card">${S.contacts.map((c, i) => `<div class="row" data-i="${i}"><div class="avatar">${initial(c.name)}</div><div class="main"><div class="t">${esc(c.name)}</div><div class="s">${fmtNum(c.number)}</div></div></div>`).join('')}</div>` : '<div class="empty">오른쪽 위 + 를 눌러 연락처를 추가해 보세요.</div>');
            $$('.row[data-i]', body).forEach(rw => rw.onclick = () => contactDetail(S.contacts[+rw.dataset.i]));
        }
    };
    $$('button', tabs).forEach(b => b.onclick = () => { tab = b.dataset.t; draw(); });
    v.refresh = draw;
    draw();
}

function contactDetail(c) {
    const v = view({ title: '', actions: [{ html: '편집', fn: () => contactEdit(c) }] });
    const body = $('.body', v);
    body.innerHTML = `<div style="text-align:center;padding:10px 0 18px"><div class="avatar" style="width:90px;height:90px;font-size:36px;margin:0 auto 12px">${initial(c.name)}</div><div style="font-size:24px;font-weight:700">${esc(c.name)}</div><div style="color:#8a8a8e;margin-top:4px">${fmtNum(c.number)}</div></div>` +
        `<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px">` +
        [['call', '전화'], ['sms', '문자'], ['pay', '송금']].map(([k, l]) => `<button class="big gray" data-k="${k}" style="margin:0">${l}</button>`).join('') + `</div>` +
        `<button class="big gray" id="cd-del" style="margin-top:22px;color:#ff3b30">연락처 삭제</button>`;
    $('[data-k=call]', body).onclick = () => startCall(c.number);
    $('[data-k=sms]', body).onclick = () => smsThread(c.number);
    $('[data-k=pay]', body).onclick = () => bankTransfer(c.number);
    $('#cd-del', body).onclick = async () => {
        if (!await sheet({ title: '연락처를 지울까요?', sub: c.name, ok: '삭제', red: true })) return;
        const r = await rpc('contacts.delete', { id: c.id });
        if (r.ok) { S.contacts = r.list || []; back(); }
    };
}

// 연락처에 없는 번호 (최근 기록 · 문자 · 은행 내역에서): 전화 · 문자 · 송금 · 연락처에 추가
function numberInfo(number) {
    if (contactOf(number)) return contactDetail(contactOf(number));
    const v = view({ title: '' });
    const body = $('.body', v);
    body.innerHTML = `<div style="text-align:center;padding:10px 0 18px"><div class="avatar" style="width:90px;height:90px;font-size:36px;margin:0 auto 12px">#</div><div style="font-size:24px;font-weight:700">${fmtNum(number)}</div><div style="color:#8a8a8e;margin-top:4px">연락처에 없는 번호</div></div>` +
        `<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px">` +
        [['call', '전화'], ['sms', '문자'], ['pay', '송금']].map(([k, l]) => `<button class="big gray" data-k="${k}" style="margin:0">${l}</button>`).join('') + `</div>` +
        `<button class="big" id="ni-add" style="margin-top:22px">새 연락처에 추가</button>`;
    $('[data-k=call]', body).onclick = () => startCall(number);
    $('[data-k=sms]', body).onclick = () => smsThread(number);
    $('[data-k=pay]', body).onclick = () => bankTransfer(number);
    $('#ni-add', body).onclick = () => contactEdit(null, number);
    // 저장하고 돌아오면 연락처 화면으로 바꿔요
    v.refresh = () => { const c = contactOf(number); if (c) { back(); contactDetail(c); } };
}

function contactEdit(c = null, presetNumber = '') {
    const v = view({ title: c ? '연락처 편집' : '새 연락처' });
    const body = $('.body', v);
    body.innerHTML = `<div class="label">이름</div><input class="field" id="ce-name" maxlength="20" value="${esc(c ? c.name : '')}" placeholder="예) 김철수">` +
        `<div class="label">전화번호</div><input class="field" id="ce-num" maxlength="15" value="${esc(c ? c.number : presetNumber)}" placeholder="숫자만">` +
        `<button class="big" id="ce-save">저장</button>`;
    $('#ce-save', body).onclick = async () => {
        const r = await rpc('contacts.save', { id: c ? c.id : 0, name: $('#ce-name', body).value, number: $('#ce-num', body).value });
        if (r.ok) { S.contacts = r.list || []; back(); if (c) back(); }
    };
}

// ───────── 통화 화면 ─────────
let callTimer = null;
const ENDED = new Set();   // 이미 끝난 통화 번호 (늦게 온 응답 때문에 화면이 다시 뜨지 않게)
async function startCall(number) {
    if (S.call) return showError('이미 통화 중이에요.');
    S.call = { id: 0, number, state: 'calling' };
    renderCall();
    const r = await rpc('call.start', { number }, true);
    if (!r.ok) {
        S.call = null;
        renderCall();
        return showError(r.error || '전화를 걸 수 없어요.');
    }
    if (ENDED.has(r.id)) { if (S.call && S.call.state === 'calling') { S.call = null; renderCall(); } return; }
    if (S.call) S.call.id = r.id;
}
function renderCall() {
    const el = $('#call');
    clearInterval(callTimer);
    const pill = $('#callpill');
    if (!S.call) { S.callMin = false; el.classList.add('hidden'); pill.classList.add('hidden'); syncBars(); return; }
    const c = S.call;
    // 홈 바로 내리면 통화 화면 대신 다이내믹 아일랜드 (누르면 다시 통화 화면)
    const min = S.callMin && c.state !== 'ringing';
    el.classList.toggle('hidden', min);
    pill.classList.toggle('hidden', !min);
    pill.innerHTML = `<span class="cp-ic">${ICON.phoneFill}</span><span class="cp-t" id="cp-t">${c.state === 'talking' ? mmss((Date.now() - c.started) / 1000) : '연결 중'}</span>`;
    pill.onclick = () => { S.callMin = false; renderCall(); };
    if (min) {
        if (c.state === 'talking') callTimer = setInterval(() => { const t = $('#cp-t'); if (t && S.call) t.textContent = mmss((Date.now() - S.call.started) / 1000); }, 1000);
        syncBars();
        return;
    }
    const name = c.agency || nameOf(c.number);
    const stateText = c.state === 'ringing' ? '전화가 왔어요' : c.state === 'calling' ? '연결 중…' : mmss((Date.now() - c.started) / 1000);
    const hang = `<div><button class="callbtn red" id="cl-end">${ICON.phoneFill}</button>${c.state === 'ringing' ? '거절' : '종료'}</div>`;
    const accept = c.state === 'ringing' ? `<div><button class="callbtn" id="cl-ok">${ICON.phoneFill}</button>받기</div>` : '';
    const spk = c.state === 'talking' ? `<div><button class="callbtn gray${c.speaker ? ' on' : ''}" id="cl-spk">${ICON.speaker}</button>스피커</div>` : '';
    const note = c.state === 'talking' && c.otherSpeaker ? `<div class="state" style="font-size:13px">🔊 상대가 스피커폰으로 통화 중 · 옆 사람도 들어요</div>` : '';
    el.innerHTML = `<div class="avatar">${initial(name)}</div><div class="who">${esc(name)}</div><div class="state" id="cl-state">${stateText}</div>` +
        `${contactOf(c.number) ? `<div class="state" style="font-size:13px">${fmtNum(c.number)}</div>` : ''}${note}<div class="acts">${spk}${hang}${accept}</div>`;
    $('#cl-end', el).onclick = () => { const id = c.id; ringStop(); S.call = null; renderCall(); rpc('call.end', { id }, true); };
    if (spk) $('#cl-spk', el).onclick = async () => {
        const r = await rpc('call.speaker', { on: !c.speaker });
        if (r.ok && S.call) { S.call.speaker = r.on; renderCall(); banner('phone', '스피커폰', r.on ? `켰어요 · 주변 사람도 듣고 말할 수 있어요` : '껐어요'); }
    };
    if (accept) $('#cl-ok', el).onclick = async () => { const r = await rpc('call.accept', { id: c.id }); if (!r.ok) { S.call = null; renderCall(); } };
    if (c.state === 'talking') callTimer = setInterval(() => { const s = $('#cl-state'); if (s && S.call) s.textContent = mmss((Date.now() - S.call.started) / 1000); }, 1000);
    syncBars();
}

// ═════════════════════════════ 문자 ═════════════════════════════
function appSms() {
    const v = view({ title: '메시지', actions: [{ html: ICON.plus, fn: async () => { const r = await pickContacts({ title: '받는 사람', multi: false }); if (r && r[0]) smsThread(r[0]); } }] });
    const body = $('.body', v);
    const draw = async () => {
        const r = await rpc('sms.threads');
        const list = r.list || [];
        S.badges.sms = list.reduce((a, t) => a + (t.unread || 0), 0);
        body.innerHTML = list.length ? `<div class="card">${list.map((t, i) => `<div class="row" data-i="${i}"><div class="avatar">${initial(nameOf(t.number))}</div><div class="main"><div class="t">${esc(nameOf(t.number))}</div><div class="s">${esc(smsPreview(t.last))}</div></div><div class="r">${ago(t.at)}${t.unread ? `<br><span class="dot">${t.unread}</span>` : ''}</div></div>`).join('')}</div>` : '<div class="empty">주고받은 문자가 없어요.<br>오른쪽 위 + 로 새 문자를 보내 보세요.</div>';
        $$('.row', body).forEach(rw => rw.onclick = () => smsThread(list[+rw.dataset.i].number));
    };
    v.refresh = draw;
    draw();
}

function chatComposer(v, onSend, onAttach) {
    const box = document.createElement('div');
    box.className = 'composer';
    box.innerHTML = (onAttach ? `<button class="attach" title="사진 · 동영상">＋</button>` : '') + `<textarea maxlength="300" placeholder="메시지 입력"></textarea><button class="send">${ICON.send}</button>`;
    if (onAttach) setTimeout(() => { $('.attach', box).onclick = onAttach; });
    v.appendChild(box);
    const ta = $('textarea', box);
    const send = async () => {
        const t = ta.value.trim();
        if (!t) return;
        ta.value = '';
        const ok = await onSend(t);
        if (!ok) ta.value = t;
        ta.focus();
    };
    $('button.send', box).onclick = send;
    ta.onkeydown = e => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); send(); } };
    setTimeout(() => ta.focus(), 60);
    return box;
}

function smsThread(number) {
    const acts = /^\d+$/.test(number) ? [{ html: ICON.phoneFill.replace('<svg', '<svg style="fill:#0a84ff;stroke:none"'), fn: () => startCall(number) }] : [];
    if (acts.length && !contactOf(number)) acts.unshift({ html: ICON.addPerson, fn: () => contactOf(number) ? contactDetail(contactOf(number)) : contactEdit(null, number) });
    const v = view({ title: nameOf(number), noBody: true, actions: acts });
    v.dataset.thread = number;
    const chat = document.createElement('div');
    chat.className = 'chat';
    v.appendChild(chat);
    let composer = null;
    const draw = async () => {
        $('h1', v).textContent = nameOf(number);
        const r = await rpc('sms.thread', { number });
        const list = r.list || [];
        chat.innerHTML = list.length ? list.map(m => {
            const b = String(m.body || '');
            let inner;
            if (b.startsWith(MEDIA)) {
                const u = b.slice(MEDIA.length);
                inner = `<div class="msg ${m.mine ? 'me' : 'them'} media">${isVid(u) ? `<video src="${esc(u)}" controls playsinline preload="metadata"></video>` : `<img src="${esc(u)}" data-full="${esc(u)}" onerror="this.replaceWith('사진을 불러오지 못했어요')">`}</div>`;
            } else inner = `<div class="msg ${m.mine ? 'me' : 'them'}">${esc(b)}</div>`;
            return inner + `<div class="time-mini ${m.mine ? '' : 'left'}">${hm(m.at)}</div>`;
        }).join('') : '<div class="empty">첫 문자를 보내 보세요.</div>';
        $$('img[data-full]', chat).forEach(im => im.onclick = () => photoViewer({ url: im.dataset.full, id: 0 }, () => {}));
        chat.scrollTop = chat.scrollHeight;
        if (r.canReply === false && !composer) {
            composer = document.createElement('div');
            composer.className = 'note';
            composer.style.cssText = 'text-align:center;padding:10px 0 26px';
            composer.textContent = '답장할 수 없는 알림 문자예요.';
            v.appendChild(composer);
        } else if (r.canReply !== false && !composer) {
            composer = chatComposer(v, async t => { const s = await rpc('sms.send', { number, body: t }); if (s.ok) draw(); return s.ok; },
                async () => { const u = await pickMedia('보낼 사진 · 동영상'); if (!u) return; const s = await rpc('sms.send', { number, media: u }); if (s.ok) draw(); });
        }
    };
    v.refresh = draw;
    draw();
}

// ═════════════════════════════ 톡톡 ═════════════════════════════
function appTalk() {
    const v = view({ title: '톡톡', actions: [{ html: ICON.plus, fn: talkCreate }] });
    const body = $('.body', v);
    const draw = async () => {
        const r = await rpc('talk.groups');
        const list = r.list || [];
        S.badges.talk = list.reduce((a, g) => a + (g.unread || 0), 0);
        body.innerHTML = list.length ? `<div class="kt-list">${list.map((g, i) => `<div class="kt-room" data-i="${i}"><div class="kt-av" style="background:${ktColor(g.name)}">${initial(g.name)}</div><div class="main"><div class="t">${esc(g.name)} <span>${g.members}</span></div><div class="s">${esc(g.last || '대화를 시작해 보세요')}</div></div><div class="r"><div>${ktTime(g.at, true)}</div>${g.unread ? `<b>${g.unread > 999 ? '999+' : g.unread}</b>` : ''}</div></div>`).join('')}</div>` : '<div class="empty">아직 들어간 방이 없어요.<br>오른쪽 위 + 로 멤버를 초대해서<br>그룹 채팅방을 만들어 보세요.</div>';
        $$('.kt-room', body).forEach(rw => rw.onclick = () => talkRoom(list[+rw.dataset.i].id));
    };
    v.classList.add('kt-home');
    v.refresh = draw;
    draw();
}

// 톡톡 (카톡 모양): 사람마다 정해진 프로필 색 · 시간 표시
const KT_COLORS = ['#7EB6E8', '#F4A3A3', '#9BD3A8', '#C9A7E8', '#F6C177', '#8FCFD1', '#E8A0C8', '#A8B3E8'];
function ktColor(key) { let h = 0; for (const c of String(key)) h = (h * 31 + c.charCodeAt(0)) >>> 0; return KT_COLORS[h % KT_COLORS.length]; }
function ktTime(ts, list = false) {
    const d = new Date((Number(ts) || 0) * 1000);
    const hm = `${d.getHours() < 12 ? '오전' : '오후'} ${d.getHours() % 12 || 12}:${String(d.getMinutes()).padStart(2, '0')}`;
    if (!list) return hm;
    const n = new Date();
    if (d.toDateString() === n.toDateString()) return hm;
    const y = new Date(n); y.setDate(n.getDate() - 1);
    return d.toDateString() === y.toDateString() ? '어제' : `${d.getMonth() + 1}월 ${d.getDate()}일`;
}
function ktDay(ts) { const d = new Date((Number(ts) || 0) * 1000); return `${d.getFullYear()}년 ${d.getMonth() + 1}월 ${d.getDate()}일 ${'일월화수목금토'[d.getDay()]}요일`; }

async function talkCreate() {
    const v = view({ title: '새 채팅방' });
    const body = $('.body', v);
    let people = [];
    const draw = () => {
        body.innerHTML = `<div class="label">방 이름</div><input class="field" id="tc-name" maxlength="20" placeholder="예) 우리 갱단">` +
            `<div class="label">초대할 멤버 (${people.length}명)</div><div class="card">${people.map(n => `<div class="row" style="cursor:default"><div class="main"><div class="t">${esc(nameOf(n))}</div></div><div class="r" data-n="${esc(n)}" style="color:#ff3b30;cursor:pointer">빼기</div></div>`).join('')}<div class="row" id="tc-pick" style="color:var(--text);font-weight:700">+ 멤버 고르기</div></div>` +
            `<button class="big" id="tc-ok" style="background:#FEE500;color:#191919;margin-top:14px">방 만들기</button>`;
        $('#tc-pick', body).onclick = async () => {
            const name = $('#tc-name', body).value;
            const r = await pickContacts({ title: '멤버 초대', exclude: people });
            if (r) people = [...new Set([...people, ...r])];
            draw();
            $('#tc-name', body).value = name;
        };
        $$('[data-n]', body).forEach(x => x.onclick = () => { const name = $('#tc-name', body).value; people = people.filter(p => p !== x.dataset.n); draw(); $('#tc-name', body).value = name; });
        $('#tc-ok', body).onclick = async () => {
            const r = await rpc('talk.create', { name: $('#tc-name', body).value, numbers: people });
            if (!r.ok) return;
            back();
            if (r.skipped && r.skipped.length) showError(`없는 번호라서 빠졌어요: ${r.skipped.map(fmtNum).join(', ')}`);
            talkRoom(r.id);
        };
    };
    draw();
}

function talkRoom(id) {
    const v = view({ title: '', cls: 'talk', noBody: true, actions: [{ html: ICON.menu, fn: () => talkInfo(id) }] });
    v.dataset.room = id;
    const chat = document.createElement('div');
    chat.className = 'chat';
    v.appendChild(chat);
    chatComposer(v, async t => { const s = await rpc('talk.send', { id, body: t }); if (s.ok) draw(); return s.ok; });
    const draw = async () => {
        const r = await rpc('talk.messages', { id });
        if (!r.ok) { back(); return; }
        $('h1', v).innerHTML = `${esc(r.name)} <span class="kt-cnt">${(r.members || []).length}</span>`;
        // 카톡처럼: 같은 사람이 같은 분에 보낸 말은 한 묶음 (프로필 · 이름은 처음, 시간은 마지막에만)
        const list = r.list || [];
        const minute = m => Math.floor((Number(m.at) || 0) / 60);
        let html = '', day = '';
        list.forEach((m, i) => {
            const dd = ktDay(m.at);
            if (dd !== day) { day = dd; html += `<div class="kt-day">${dd}</div>`; }
            if (m.sender === 'system') { html += `<div class="sys">${esc(nameify(m.body))}</div>`; return; }
            const p = list[i - 1], n = list[i + 1];
            const first = !p || p.sender !== m.sender || minute(p) !== minute(m) || ktDay(p.at) !== dd;
            const last = !n || n.sender !== m.sender || minute(n) !== minute(m);
            const time = last ? `<span class="kt-time">${ktTime(m.at)}</span>` : '';
            const bub = `<div class="msg ${m.mine ? 'me' : 'them'}${first ? ' tail' : ''}">${esc(m.body)}</div>`;
            if (m.mine) html += `<div class="kt-row me${first ? ' first' : ''}"><div class="kt-line">${time}${bub}</div></div>`;
            else html += `<div class="kt-row them${first ? ' first' : ''}">${first ? `<div class="kt-av" style="background:${ktColor(m.sender)}">${initial(nameOf(m.sender))}</div>` : '<div class="kt-av sp"></div>'}` +
                `<div class="kt-col">${first ? `<div class="kt-name">${esc(nameOf(m.sender))}</div>` : ''}<div class="kt-line">${bub}${time}</div></div></div>`;
        });
        chat.innerHTML = html || '<div class="empty">첫 메시지를 보내 보세요.</div>';
        chat.scrollTop = chat.scrollHeight;
    };
    v.refresh = draw;
    draw();
}

async function talkInfo(id) {
    const v = view({ title: '채팅방 정보' });
    const body = $('.body', v);
    const draw = async () => {
        const r = await rpc('talk.messages', { id });
        if (!r.ok) return;
        const members = r.members || [];
        body.innerHTML = `<div class="section-title">방 이름</div><div class="card"><div class="row" id="ti-name"><div class="main"><div class="t">${esc(r.name)}</div></div><div class="r">바꾸기 ›</div></div></div>` +
            `<div class="section-title">멤버 ${members.length}명</div><div class="card"><div class="row" id="ti-inv" style="color:var(--text);font-weight:700">+ 멤버 초대하기</div>` +
            members.map(n => `<div class="row" data-n="${esc(n)}"><div class="avatar" style="width:34px;height:34px;font-size:14px">${initial(nameOf(n))}</div><div class="main"><div class="t">${esc(nameOf(n))}</div><div class="s">${n === S.phone ? '나' : (contactOf(n) ? fmtNum(n) : '연락처에 없는 번호')}</div></div></div>`).join('') + `</div>` +
            `<button class="big gray" id="ti-leave" style="margin-top:20px;color:#ff3b30">채팅방 나가기</button>`;
        $('#ti-name', body).onclick = async () => {
            const n = await sheet({ title: '방 이름 바꾸기', input: { value: r.name, max: 20 }, ok: '저장' });
            if (n) { const s = await rpc('talk.rename', { id, name: n }); if (s.ok) draw(); }
        };
        $('#ti-inv', body).onclick = async () => {
            const picked = await pickContacts({ title: '멤버 초대', exclude: members, okLabel: '초대' });
            if (picked && picked.length) {
                const s = await rpc('talk.invite', { id, numbers: picked });
                if (s.ok) banner('talk', '톡톡', `${s.added}명을 초대했어요.`);
                draw();
            }
        };
        $$('.row[data-n]', body).forEach(rw => rw.onclick = () => {
            const n = rw.dataset.n;
            if (n !== S.phone && !contactOf(n)) contactEdit(null, n);
        });
        $('#ti-leave', body).onclick = async () => {
            if (!await sheet({ title: '채팅방을 나갈까요?', sub: '나가면 대화 내용을 다시 볼 수 없어요.', ok: '나가기', red: true })) return;
            const s = await rpc('talk.leave', { id });
            if (s.ok) { back(); back(); }
        };
    };
    v.refresh = draw;
    draw();
}

// ═════════════════════════════ 카메라 · 갤러리 ═════════════════════════════
function openCamera() {
    if (!S.cameraReady) {
        return sheet({ title: '카메라를 쓸 수 없어요', sub: '서버 관리자가 사진 저장소를 아직 설정하지 않았어요.\n갤러리에서 사진 주소(https://…)를 붙여 넣어 추가할 수는 있어요.', ok: '갤러리 열기', cancel: '닫기' })
            .then(ok => { if (ok) appGallery(); });
    }
    post('camera');
}

function appGallery() {
    const v = view({ title: '갤러리', actions: [{ html: ICON.plus, fn: addByUrl }] });
    const body = $('.body', v);
    body.classList.add('flush');
    async function addByUrl() {
        const url = await sheet({ title: '사진 주소로 추가', sub: 'https://로 시작하는 사진 주소를 붙여 넣으세요.', input: { placeholder: 'https://…', max: 400 }, ok: '추가' });
        if (!url) return;
        const r = await rpc('gallery.add', { url });
        if (r.ok) draw(r.list);
    }
    const draw = async (list) => {
        if (!list) { const r = await rpc('gallery.list'); list = r.list || []; }
        body.innerHTML = `<div style="display:flex;gap:8px;padding:0 14px 10px"><button class="big gray" id="g-cam" style="margin:0">📷 촬영하기</button><button class="big gray" id="g-url" style="margin:0">🔗 주소로 추가</button></div>` +
            (list.length ? `<div class="photos">${list.map((p, i) => cell(p.url, `data-i="${i}"`)).join('')}</div>` : '<div class="empty">사진 · 동영상이 없어요.</div>');
        $('#g-cam', body).onclick = openCamera;
        $('#g-url', body).onclick = addByUrl;
        $$('.photos > div', body).forEach(d => d.onclick = () => photoViewer(list[+d.dataset.i], draw));
    };
    v.refresh = () => draw();
    draw();
}

function photoViewer(p, after) {
    const w = document.createElement('div');
    w.className = 'viewer';
    const vid = isVid(p.url);
    w.innerHTML = `<div style="height:50px"></div>` +
        (vid ? `<video class="vid" src="${esc(p.url)}" controls autoplay loop playsinline></video>` : `<div class="img" style='background-image:${cssUrl(p.url)}'></div>`) +
        `<div class="bar"><button data-k="close">닫기</button><button data-k="insta">선스타</button><button data-k="sms">문자로 보내기</button><button data-k="del" style="color:#ff453a">삭제</button></div>`;
    $('#screen').appendChild(w);
    $('[data-k=close]', w).onclick = () => w.remove();
    $('[data-k=insta]', w).onclick = () => { w.remove(); instaNewPost(p.url); };
    $('[data-k=sms]', w).onclick = async () => {
        const r = await pickContacts({ title: '받는 사람', multi: false });
        if (!r || !r[0]) return;
        const s = await rpc('sms.send', { number: r[0], media: p.url });
        if (s.ok) { w.remove(); banner('sms', '메시지', vid ? '동영상을 보냈어요.' : '사진을 보냈어요.'); }
    };
    $('[data-k=del]', w).onclick = async () => {
        if (!await sheet({ title: vid ? '동영상을 지울까요?' : '사진을 지울까요?', ok: '삭제', red: true })) return;
        const r = await rpc('gallery.delete', { id: p.id });
        if (r.ok) { w.remove(); after(r.list); }
    };
}

// 갤러리에서 사진 · 동영상 하나 고르기
function pickMedia(title = '갤러리에서 고르기') {
    return new Promise(async res => {
        const r = await rpc('gallery.list');
        const list = r.list || [];
        const v = view({ title });
        const body = $('.body', v);
        body.classList.add('flush');
        body.innerHTML = list.length ? `<div class="photos">${list.map((p, i) => cell(p.url, `data-i="${i}"`)).join('')}</div>` : '<div class="empty">갤러리가 비어 있어요.<br>카메라로 먼저 찍어 주세요.</div>';
        $$('.photos > div', body).forEach(d => d.onclick = () => { back(); res(list[+d.dataset.i].url); });
    });
}

// ═════════════════════════════ 선스타그램 ═════════════════════════════
let instaMe = null;
async function instaEnsureProfile() {
    if (instaMe) return true;
    const r = await rpc('insta.me', {}, true);
    if (r.ok && r.profile) { instaMe = r.profile; return true; }
    return false;
}

function appInsta() {
    S.badges.insta = 0;
    const v = view({ titleHtml: '<span class="insta-logo">선스타그램</span>', flush: true, actions: [
        { html: ICON.plus, fn: () => instaNewPost() },
        { html: ICON.user, fn: async () => { if (await instaEnsureProfile()) instaUser(instaMe.handle); else instaProfileEdit(); } },
    ] });
    v.querySelectorAll('.head .btn').forEach(b => { if (!b.classList.contains('back')) b.style.color = '#111'; });
    $('.head', v).style.background = '#fff';
    v.style.background = '#fafafa';
    const body = $('.body', v);
    const draw = async () => {
        const r = await rpc('insta.feed');
        const list = r.list || [];
        body.innerHTML = list.length ? list.map(postHtml).join('') : '<div class="empty">아직 올라온 게시물이 없어요.<br>첫 사진을 올려 보세요!</div>';
        bindPosts(body, list, draw);
    };
    v.refresh = draw;
    draw();
    instaEnsureProfile();
}

function postHtml(p, i) {
    return `<div class="post" data-i="${i}"><div class="ph"><div class="avatar">${initial(p.handle)}</div><span class="h" data-h="${esc(p.handle)}" style="cursor:pointer">${esc(p.handle)}</span>${p.mine ? '<span class="more" data-del="1">삭제</span>' : ''}</div>` +
        (isVid(p.image) ? `<video class="pimg" src="${esc(p.image)}" controls loop muted playsinline preload="metadata"></video>` : `<div class="pimg" style='background-image:${cssUrl(p.image)}'></div>`) +
        `<div class="pa">${ICON.heart.replace('<svg', `<svg data-like="1" class="${p.liked ? 'liked' : ''}"`)}${ICON.bubble.replace('<svg', '<svg data-cm="1"')}</div>` +
        `<div class="likes">좋아요 ${p.likes}개</div>` +
        (p.caption ? `<div class="cap"><b>${esc(p.handle)}</b>${esc(p.caption)}</div>` : '') +
        `<div class="meta" data-cm="1">${p.comments ? `댓글 ${p.comments}개 모두 보기 · ` : ''}${ago(p.at)}</div></div>`;
}

function bindPosts(root, list, redraw) {
    $$('.post', root).forEach(el => {
        const p = list[+el.dataset.i];
        $('[data-like]', el).onclick = async () => {
            const r = await rpc('insta.like', { id: p.id });
            if (!r.ok) return;
            p.liked = r.liked; p.likes = r.likes;
            $('[data-like]', el).classList.toggle('liked', r.liked);
            $('.likes', el).textContent = `좋아요 ${r.likes}개`;
        };
        $$('[data-cm]', el).forEach(x => x.onclick = () => instaComments(p));
        $('[data-h]', el).onclick = () => instaUser(p.handle);
        const del = $('[data-del]', el);
        if (del) del.onclick = async () => {
            if (!await sheet({ title: '게시물을 지울까요?', ok: '삭제', red: true })) return;
            const r = await rpc('insta.delete', { id: p.id });
            if (r.ok) redraw();
        };
    });
}

function instaProfileEdit() {
    const v = view({ title: instaMe ? '프로필 편집' : '선스타그램 가입' });
    const body = $('.body', v);
    body.innerHTML = `<div class="note">다른 사람에게 보이는 아이디예요. 본명 대신 별명을 써도 돼요.</div>` +
        `<div class="label">아이디</div><input class="field" id="ip-h" maxlength="20" placeholder="영어 소문자, 숫자, _ ." value="${esc(instaMe ? instaMe.handle : '')}">` +
        `<div class="label">소개</div><textarea class="field" id="ip-b" maxlength="100" placeholder="한 줄 소개">${esc(instaMe ? instaMe.bio : '')}</textarea>` +
        `<button class="big" id="ip-ok" style="background:#ff6a3d">${instaMe ? '저장' : '시작하기'}</button>`;
    $('#ip-ok', body).onclick = async () => {
        const r = await rpc('insta.setProfile', { handle: $('#ip-h', body).value, bio: $('#ip-b', body).value });
        if (r.ok) { instaMe = r.profile; back(); }
    };
}

async function instaNewPost(preset = '') {
    if (!await instaEnsureProfile()) return instaProfileEdit();
    const g = await rpc('gallery.list');
    const photos = g.list || [];
    let chosen = preset || (photos[0] && photos[0].url) || '';
    const v = view({ title: '새 게시물' });
    const body = $('.body', v);
    const draw = () => {
        body.innerHTML = (chosen ? (isVid(chosen) ? `<video src="${esc(chosen)}" autoplay loop muted playsinline style="width:100%;aspect-ratio:1;border-radius:12px;background:#000;object-fit:cover;margin-bottom:10px"></video>` : `<div style="width:100%;aspect-ratio:1;border-radius:12px;background:#ddd center/cover;background-image:${cssUrl(chosen)};margin-bottom:10px"></div>`) : '') +
            `<div class="label">갤러리에서 고르기</div>` +
            (photos.length ? `<div class="pick-photo">${photos.map((p, i) => cell(p.url, `data-i="${i}"`, p.url === chosen ? 'on' : '')).join('')}</div>` : '<div class="note">갤러리에 사진 · 동영상이 없어요. 카메라로 찍거나 갤러리에서 주소로 추가해 주세요.</div>') +
            `<div class="label">문구</div><textarea class="field" id="np-c" maxlength="300" placeholder="문구를 적어 주세요"></textarea>` +
            `<button class="big" id="np-ok" style="background:#ff6a3d" ${chosen ? '' : 'disabled'}>공유하기</button>`;
        $$('.pick-photo > div', body).forEach(d => d.onclick = () => { const c = $('#np-c', body).value; chosen = photos[+d.dataset.i].url; draw(); $('#np-c', body).value = c; });
        $('#np-ok', body).onclick = async () => {
            const r = await rpc('insta.post', { image: chosen, caption: $('#np-c', body).value });
            if (r.ok) { back(); banner('insta', '선스타그램', '게시물을 올렸어요.'); }
        };
    };
    draw();
}

function instaComments(p) {
    const v = view({ title: '댓글', noBody: true });
    const chat = document.createElement('div');
    chat.className = 'chat';
    chat.style.background = '#fff';
    v.appendChild(chat);
    const draw = (list) => {
        chat.innerHTML = (p.caption ? `<div style="font-size:13.5px;padding:6px 2px 12px;border-bottom:1px solid #eee;margin-bottom:6px"><b>${esc(p.handle)}</b> ${esc(p.caption)}</div>` : '') +
            (list.length ? list.map(c => `<div style="font-size:13.5px;padding:5px 2px;line-height:1.45;word-break:break-all"><b>${esc(c.handle)}</b> ${esc(c.body)} <span style="color:#a1a1a6;font-size:11px">${ago(c.at)}</span></div>`).join('') : '<div class="empty">첫 댓글을 남겨 보세요.</div>');
        chat.scrollTop = chat.scrollHeight;
    };
    rpc('insta.comments', { id: p.id }).then(r => draw(r.list || []));
    chatComposer(v, async t => {
        if (!await instaEnsureProfile()) { instaProfileEdit(); return false; }
        const r = await rpc('insta.comment', { id: p.id, body: t });
        if (r.ok) { draw(r.list || []); p.comments = (r.list || []).length; }
        return r.ok;
    });
}

function instaUser(handle) {
    const v = view({ title: handle, flush: true });
    v.style.background = '#fafafa';
    const body = $('.body', v);
    const draw = async () => {
        const r = await rpc('insta.user', { handle });
        if (!r.ok) { back(); return; }
        const pr = r.profile, list = r.list || [];
        body.innerHTML = `<div class="profile-top"><div class="avatar">${initial(pr.handle)}</div><div style="flex:1"><div class="n">${esc(pr.handle)}</div><div style="font-size:13px;color:#555;margin-top:3px">게시물 <b>${pr.posts}</b></div><div class="b">${esc(pr.bio)}</div></div></div>` +
            (pr.mine ? '<div style="padding:0 14px 10px;background:#fff"><button class="big gray" id="iu-edit" style="margin:0;padding:9px;font-size:14px">프로필 편집</button></div>' : '') +
            (list.length ? `<div class="photos">${list.map((p, i) => cell(p.image, `data-i="${i}"`)).join('')}</div>` : '<div class="empty">게시물이 없어요.</div>');
        const e = $('#iu-edit', body);
        if (e) e.onclick = instaProfileEdit;
        $$('.photos div', body).forEach(d => d.onclick = () => {
            const p = list[+d.dataset.i];
            const pv = view({ title: '게시물', flush: true });
            const pb = $('.body', pv);
            pb.innerHTML = postHtml(p, 0);
            bindPosts(pb, [p], () => { back(); draw(); });
        });
    };
    v.refresh = draw;
    draw();
}

// ═════════════════════════════ 통합 서비스 ═════════════════════════════
function svcPill(online, kind) {
    if (!online) return '<span class="pill off"><i></i>부재중</span>';
    return `<span class="pill"><i></i>${kind === 'service' ? '서비스 가능' : '통화 가능'}</span>`;
}
const CHEV = '<svg class="chev" viewBox="0 0 24 24"><path d="M9 5l7 7-7 7"/></svg>';

function appService() {
    S.badges.service = 0;
    const v = view({ title: '' });
    v.dataset.service = '1';
    const body = $('.body', v);
    const draw = async () => {
        const r = await rpc('service.list');
        const list = r.list || [];
        S.svcList = list;
        body.innerHTML = `<div class="svc-title">통합 서비스</div><div class="svc-sub">경찰 · EMS · 방송국 · 교통공사 · 시청에 민원과 지원 요청을 보내요.</div>` +
            (r.mine ? `<div class="svc-active" id="sv-mine"><span class="dotlive"></span><div class="main"><div class="t">진행 중인 호출</div><div class="s">${esc(r.mine.label)} · ${esc(r.mine.reasonLabel)} · ${r.mine.status === 'assigned' ? '직원 배정됨' : '배정 중'}</div></div>${CHEV}</div>` : '') +
            list.map((s, i) => `<div class="svc-card" data-i="${i}"><div class="svc-ic" style="background:${esc(s.color)}">${esc(s.icon)}</div><div class="main"><div class="t">${esc(s.label)}</div><div class="s">${esc(s.sub)}</div></div>${svcPill(s.online, s.kind)}${CHEV}</div>`).join('') +
            `<div class="svc-foot">직원용 호출 관리는 각 직업 전용 MDT에서 처리합니다.</div>`;
        if (r.mine) $('#sv-mine', body).onclick = () => serviceWait(r.mine);
        $$('.svc-card', body).forEach(d => d.onclick = () => serviceAgency(list[+d.dataset.i]));
    };
    v.refresh = draw;
    draw();
}

// ───────── 내 정보 (스탯) ─────────
function appStats() {
    const v = view({ title: '' });
    const body = $('.body', v);
    let timer = null;
    const money = n => (n || 0).toLocaleString('ko-KR') + '원';
    const bar = (label, icon, val, max, color, txt) => `<div class="st-row"><div class="st-l"><span>${icon}</span>${label}</div><div class="st-bar"><i style="width:${Math.max(0, Math.min(100, val / max * 100))}%;background:${color}"></i></div><b>${txt ?? Math.round(val)}</b></div>`;
    const draw = async () => {
        const r = await rpc('stats.me', {}, true);
        if (!r.ok) { body.innerHTML = `<div class="empty">${esc(r.error || '불러오지 못했어요.')}</div>`; return; }
        const bacTxt = r.bac >= 0.08 ? '만취' : r.bac >= 0.03 ? '취함' : r.bac > 0 ? '살짝' : '맑음';
        const lic = r.license ? '<span class="pill"><i></i>보유</span>' : r.licenseState === 'revoked' ? '<span class="pill red"><i></i>취소</span>' : '<span class="pill off"><i></i>없음</span>';
        const sc = body.scrollTop;
        body.innerHTML =
            `<div class="st-prof"><div class="st-av">${esc((r.name || '?').slice(0, 1))}</div><div class="main"><div class="t">${esc(r.name)}</div><div class="s">${esc(r.job)}${r.grade ? ' · ' + esc(r.grade) : ''}${r.jobName && r.jobName !== 'unemployed' ? (r.onduty ? ' · 근무 중' : ' · 퇴근') : ''}</div></div></div>` +
            `<div class="pol-card">` +
                `<div class="pol-kv"><span>시민번호</span><b>${esc(r.cid)}</b></div><div class="pol-kv"><span>전화번호</span><b>${esc(r.phone)}</b></div>` +
                `<div class="pol-kv"><span>생년월일 · 성별</span><b>${esc(r.birth)} · ${esc(r.gender)}</b></div><div class="pol-kv"><span>운전면허</span><b>${lic}</b></div></div>` +
            `<div class="section-title">상태</div><div class="pol-card st-card">` +
                bar('체력', '❤️', r.health, 100, '#ff375f') + bar('방탄', '🛡️', r.armor, 100, '#0a84ff') +
                bar('배고픔', '🍔', r.hunger, 100, '#ff9f0a') + bar('목마름', '💧', r.thirst, 100, '#32ade6') +
                bar('스트레스', '😣', r.stress, 100, '#af52de') + bar('취기', '🍺', r.bac, 0.25, '#ffcc00', `${r.bac.toFixed(3)}% <small>${bacTxt}</small>`) + `</div>` +
            `<div class="section-title">신체 능력 (헬스장에서 올려요)</div><div class="pol-card st-card">` +
                r.body.map(b => bar(b.label, b.icon, b.value, b.max, '#34c759', `${b.value}/${b.max}`)).join('') + `</div>` +
            (r.skills.length ? `<div class="section-title">직업 숙련도</div><div class="pol-card st-card">` + r.skills.map(k => {
                const span = k.next ? (k.next - k.cur) : 1, got = k.next ? (k.xp - k.cur) : 1;
                return bar(k.label, k.icon, got, span, '#5e5ce6', `Lv.${k.level}${k.next ? '' : ' MAX'}`) + `<div class="st-sub">${k.next ? `다음 레벨까지 ${(k.next - k.xp).toLocaleString('ko-KR')} XP` : '최고 레벨'} · 돈 +${Math.round(k.bonus * 100)}%</div>`;
            }).join('') + `</div>` : '') +
            `<div class="section-title">돈</div><div class="pol-card"><div class="pol-kv"><span>💵 현금</span><b>${money(r.cash)}</b></div><div class="pol-kv"><span>🏦 은행</span><b>${money(r.bank)}</b></div></div>`;
        body.scrollTop = sc;
    };
    v.refresh = draw;
    v.onLeave = () => clearInterval(timer);
    timer = setInterval(() => { if (topView() === v) draw(); }, 4000);
    draw();
}

// ───────── 경찰청 (경찰 전용) ─────────
function polDist(m) { return m == null ? '' : m >= 1000 ? (m / 1000).toFixed(1) + 'km' : m + 'm'; }
function polPlace(o) { return [o.zone, o.street].filter(Boolean).join(' · ') || '위치 확인 중'; }
function polState(o) {
    if (!o.onduty) return '<span class="pill off"><i></i>퇴근</span>';
    if (o.down) return '<span class="pill red"><i></i>부상</span>';
    if (o.task) return '<span class="pill blue"><i></i>출동 중</span>';
    return '<span class="pill"><i></i>대기</span>';
}
function appPolice(startTab = 'inc') {
    S.badges.police = 0;
    const v = view({ title: '' });
    v.dataset.police = '1';
    const body = $('.body', v);
    let tab = startTab, R = null, timer = null;
    const draw = async () => {
        const r = await rpc('police.home', {}, true);
        if (!r.ok) { body.innerHTML = `<div class="empty">${esc(r.error || '불러오지 못했어요.')}</div>`; return; }
        R = r;
        const open = r.incidents.filter(i => i.status === 'open');
        const wn = (r.wantedCount || 0), rq = (r.reqCount || 0);
        const tabs = [['inc', `출동 ${open.length ? `<b class="cnt">${open.length}</b>` : ''}`], ['wanted', `수배 ${wn ? `<b class="cnt">${wn}</b>` : ''}${rq ? `<b class="cnt y">${rq}</b>` : ''}`], ['crew', `인원 <b class="cnt g">${r.onCount}</b>`]].concat(r.chief ? [['chief', '청장']] : []);
        if (!tabs.some(t => t[0] === tab)) tab = 'inc';
        let h = `<div class="pol-head"><div class="pol-badge">${APP_ICON.police}</div><div class="main"><div class="t">선누도 경찰청</div><div class="s">${esc(r.me.grade)} ${esc(r.me.name)} · ${r.me.onduty ? '근무 중' : '퇴근 상태'}</div></div></div>` +
            `<div class="seg">${tabs.map(t => `<button data-t="${t[0]}" class="${tab === t[0] ? 'on' : ''}">${t[1]}</button>`).join('')}</div>`;
        if (tab === 'inc') {
            h += r.incidents.length ? r.incidents.map((e, i) => {
                const closed = e.status !== 'open';
                const who = (e.responders || []).map(x => x.name).filter(Boolean);
                return `<div class="req-card pol-inc ${e.mine ? 'mine' : ''} ${closed ? 'closed' : ''}" data-i="${i}">
                    <div class="req-top"><div class="svc-ic sm">${esc(e.icon || '🚨')}</div><div class="main"><div class="t">${esc(e.title)}</div><div class="s">${esc(polPlace(e))} · ${polDist(e.dist)} · ${ago(e.at)}</div></div>
                    ${closed ? '<span class="pill off"><i></i>종결</span>' : e.mine ? '<span class="pill blue"><i></i>내 출동</span>' : who.length ? '<span class="pill blue"><i></i>출동 중</span>' : '<span class="pill wait">대기</span>'}</div>
                    ${e.msg ? `<div class="req-body">${esc(e.msg)}</div>` : ''}
                    <div class="pol-meta">${e.tracking ? `<span>📡 위치 추적 중 ${Math.floor(e.left / 60)}:${String(e.left % 60).padStart(2, '0')}</span>` : ''}${who.length ? `<span>👮 ${esc(who.join(', '))}</span>` : ''}${e.number ? `<span>📞 ${esc(nameOf(e.number))}</span>` : ''}${closed && e.closedBy ? `<span>종결 · ${esc(e.closedBy)}</span>` : ''}</div>
                    ${closed ? '' : `<div class="req-acts"><button data-k="gps">위치</button>${e.number ? '<button data-k="call">전화</button>' : ''}${e.mine ? '<button data-k="close" class="pri red">종결</button>' : `${r.chief ? '<button data-k="close" class="red-t">종결</button>' : ''}<button data-k="go" class="pri blue">출동</button>`}</div>`}</div>`;
            }).join('') : '<div class="empty">들어온 출동 요청이 없어요.<br>신고가 오면 알림이 떠요.</div>';
        } else if (tab === 'wanted') {
            const w = await rpc('police.wanted', {}, true);
            R.W = w;
            const wl = w.wanted || [], rl = w.requests || [];
            h += `<button class="pol-big" id="wreq">🚨 ${r.chief ? '수배령 내리기' : '수배 요청하기'}</button>`;
            if (rl.length) h += `<div class="section-title">${r.chief ? '승인 대기 중인 요청' : '내 요청 (청장 승인 대기)'}</div>` + rl.map((q, i) => `<div class="req-card" data-q="${i}">
                <div class="req-top"><div class="svc-ic sm">📝</div><div class="main"><div class="t">${esc(q.name)} · ${q.minutes}분</div><div class="s">${esc(q.by)} 경관 요청 · ${ago(q.at)}</div></div><span class="pill wait">대기</span></div>
                <div class="req-body">${esc(q.reason)}</div>
                ${r.chief ? '<div class="req-acts"><button data-k="no" class="red-t">거절</button><button data-k="yes" class="pri red">승인 · 수배</button></div>' : ''}</div>`).join('');
            h += `<div class="section-title">수배 중 ${wl.length}명</div>` + (wl.length ? wl.map((x, i) => `<div class="req-card wanted" data-w="${i}">
                <div class="req-top"><div class="pol-av red">${esc((x.name || '?').slice(0, 1))}</div><div class="main"><div class="t">${esc(x.name)}</div><div class="s">${x.online ? `📍 ${esc(polPlace(x))} · ${polDist(x.dist)}` : '접속 안 함 (들어오면 다시 추적)'}</div></div><span class="pill red"><i></i>${Math.floor(x.left / 60)}:${String(x.left % 60).padStart(2, '0')}</span></div>
                <div class="req-body">${esc(x.reason)}</div>
                <div class="pol-meta"><span>요청 ${esc(x.by)}</span><span>승인 ${esc(x.approvedBy)}</span><span>${x.minutes}분 수배</span></div>
                <div class="req-acts">${x.online ? '<button data-k="gps" class="pri blue">위치</button>' : ''}${x.canClear ? '<button data-k="clear" class="red-t">해제</button>' : ''}</div></div>`).join('') : '<div class="empty">수배 중인 사람이 없어요.</div>');
        } else if (tab === 'crew') {
            const list = r.roster.filter(o => o.onduty || r.chief);
            h += `<div class="section-title" style="margin-top:2px">근무 중 ${r.onCount}명</div>` + (list.filter(o => o.onduty).map((o, i) => polRow(o, r.roster.indexOf(o), false)).join('') || '<div class="empty">근무 중인 경찰이 없어요.</div>');
        } else {
            const on = r.roster.filter(o => o.onduty), off = r.roster.filter(o => !o.onduty);
            h += `<div class="pol-stats"><div><b>${on.length}</b><span>근무</span></div><div><b>${on.filter(o => o.task).length}</b><span>출동 중</span></div><div><b>${off.length}</b><span>접속 · 퇴근</span></div><div><b>${(r.offline || []).length}</b><span>미접속</span></div></div>` +
                `<div class="section-title">접속 중인 경찰 (눌러서 상세)</div>` + (r.roster.map((o, i) => polRow(o, i, true)).join('') || '<div class="empty">접속한 경찰이 없어요.</div>') +
                ((r.offline || []).length ? `<div class="section-title">미접속</div>` + r.offline.map(o => `<div class="pol-row off"><div class="pol-av">${esc((o.name || '?').slice(0, 1))}</div><div class="main"><div class="t">${esc(o.grade)} ${esc(o.name)}</div><div class="s">마지막 접속 ${esc(o.last.slice(0, 16))}</div></div></div>`).join('') : '');
        }
        const sc = body.scrollTop; body.innerHTML = h; body.scrollTop = sc;
        $$('.seg button', body).forEach(b => b.onclick = () => { tab = b.dataset.t; body.scrollTop = 0; draw(); });
        $$('.pol-inc', body).forEach(c => {
            const e = r.incidents[+c.dataset.i];
            const on = (k, fn) => { const b = $(`[data-k=${k}]`, c); if (b) b.onclick = ev => { ev.stopPropagation(); fn(); }; };
            on('gps', () => post('waypoint', { x: e.x, y: e.y }));
            on('call', () => startCall(e.number));
            on('go', async () => { const s = await rpc('police.respond', { kind: e.kind, id: e.id }); if (s.ok) { post('waypoint', { x: e.x, y: e.y }); banner('police', '출동', `${e.title} · 지도에 위치를 표시했어요.`); } draw(); });
            on('close', async () => { if (!await sheet({ title: '이 출동을 종결할까요?', sub: e.mine ? '추적 아이콘도 함께 사라져요.' : '청장 권한으로 종결해요. 추적 아이콘도 함께 사라져요.', ok: '종결', red: true })) return; const x = await rpc('police.close', { kind: e.kind, id: e.id }); if (x.ok && !e.mine) banner('police', '출동 종결', `${e.title} · 청장 권한으로 종결했어요.`); draw(); });
        });
        const wr = $('#wreq', body); if (wr) wr.onclick = () => wantedForm(r.chief, R.W ? R.W.minutes : [10, 30, 60, 120], draw);
        $$('[data-q]', body).forEach(c => {
            const q = R.W.requests[+c.dataset.q];
            const on = (k, fn) => { const b = $(`[data-k=${k}]`, c); if (b) b.onclick = fn; };
            on('yes', async () => { if (!await sheet({ title: `${q.name} 님을 수배할까요?`, sub: `${q.minutes}분 동안 지도에 위치가 계속 표시돼요.`, ok: '승인', red: true })) return; const x = await rpc('police.wantedDecide', { id: q.id, approve: true }); if (!x.ok) showError(x.error); draw(); });
            on('no', async () => { if (!await sheet({ title: '이 요청을 거절할까요?', ok: '거절' })) return; await rpc('police.wantedDecide', { id: q.id, approve: false }); draw(); });
        });
        $$('[data-w]', body).forEach(c => {
            const x = R.W.wanted[+c.dataset.w];
            const on = (k, fn) => { const b = $(`[data-k=${k}]`, c); if (b) b.onclick = fn; };
            on('gps', () => post('waypoint', { x: x.x, y: x.y }));
            on('clear', async () => { if (!await sheet({ title: `${x.name} 님의 수배를 해제할까요?`, sub: '지도 추적도 함께 사라져요.', ok: '해제', red: true })) return; const y = await rpc('police.wantedClear', { cid: x.cid }); if (!y.ok) showError(y.error); draw(); });
        });
        $$('.pol-row[data-i]', body).forEach(c => c.onclick = () => {
            const o = r.roster[+c.dataset.i];
            if (c.dataset.d === '1') polDetail(o); else post('waypoint', { x: o.x, y: o.y });
        });
    };
    v.refresh = draw;
    v.onLeave = () => clearInterval(timer);
    timer = setInterval(() => { if (topView() === v) draw(); }, 5000);   // 5초마다 위치 · 상태 새로고침
    draw();
}
function wantedForm(chief, minutes, after) {
    const v = view({ title: chief ? '수배령 내리기' : '수배 요청' });
    const body = $('.body', v);
    let list = [], pick = null, min = minutes.includes(30) ? 30 : minutes[0], q = '';
    const draw = () => {
        const f = list.filter(p => !q || p.name.includes(q) || String(p.id) === q);
        body.innerHTML = `<div class="section-title" style="margin-top:2px">수배할 사람 (이름 · PID 검색)</div>
            <input class="field" id="wq" placeholder="예: 김철수 또는 12" value="${esc(q)}">
            <div class="pol-pick">${f.map(p => `<div class="pol-row ${pick === p.id ? 'sel' : ''}" data-id="${p.id}"><div class="pol-av">${esc((p.name || '?').slice(0, 1))}</div><div class="main"><div class="t">${esc(p.name)}</div><div class="s">PID ${p.id}${p.job ? ' · ' + esc(p.job) : ''}</div></div>${pick === p.id ? '<span class="pill red"><i></i>선택</span>' : ''}</div>`).join('') || '<div class="empty" style="padding:20px">찾는 사람이 없어요.</div>'}</div>
            <div class="section-title">수배 시간</div><div class="seg">${minutes.map(m => `<button data-m="${m}" class="${m === min ? 'on' : ''}">${m}분</button>`).join('')}</div>
            <div class="section-title">사유</div><textarea class="field" id="wr" maxlength="100" style="height:70px;resize:none" placeholder="예: 경찰관 폭행 후 도주 · 은행 강도"></textarea>
            <button class="pol-big" id="wgo" style="margin-top:12px">${chief ? '바로 수배령 내리기' : '청장에게 승인 요청'}</button>
            ${chief ? '' : '<div class="svc-foot">청장이 승인하면 지도에서 이 사람을 계속 추적해요.</div>'}`;
        const keep = $('#wr', body).value;
        $('#wq', body).oninput = e => { q = e.target.value.trim(); const r = $('#wr', body).value; draw(); $('#wr', body).value = r; const i = $('#wq', body); i.focus(); i.setSelectionRange(i.value.length, i.value.length); };
        $$('.pol-pick .pol-row', body).forEach(c => c.onclick = () => { const r = $('#wr', body).value; pick = +c.dataset.id; draw(); $('#wr', body).value = r; });
        $$('.seg button', body).forEach(b => b.onclick = () => { const r = $('#wr', body).value; min = +b.dataset.m; draw(); $('#wr', body).value = r; });
        $('#wgo', body).onclick = async () => {
            if (!pick) return showError('수배할 사람을 골라 주세요.');
            const reason = $('#wr', body).value.trim();
            if (reason.length < 2) return showError('사유를 적어 주세요.');
            const r = await rpc('police.wantedRequest', { target: pick, minutes: min, reason });
            if (!r.ok) return showError(r.error);
            banner('police', r.issued ? '수배령' : '수배 요청', r.issued ? '수배령을 내렸어요. 지도에서 추적돼요.' : '청장에게 승인 요청을 보냈어요.');
            back(); if (after) after();
        };
        return keep;
    };
    rpc('police.players').then(r => { list = r.list || []; draw(); });
    body.innerHTML = '<div class="empty">불러오는 중...</div>';
}
function polRow(o, i, detail) {
    return `<div class="pol-row ${o.onduty ? '' : 'off'}" data-i="${i}" data-d="${detail ? 1 : 0}"><div class="pol-av">${esc((o.name || '?').slice(0, 1))}</div>
        <div class="main"><div class="t">${esc(o.grade)} ${esc(o.name)}${o.callsign ? ` <small>#${esc(o.callsign)}</small>` : ''}</div>
        <div class="s">${o.task ? `🚨 ${esc(o.task)} · ` : ''}${o.inCar ? '🚓 ' : '🚶 '}${esc(polPlace(o))} · ${polDist(o.dist)}</div></div>${polState(o)}</div>`;
}
function polDetail(o) {
    const v = view({ title: `${o.grade} ${o.name}` });
    const row = (k, val) => `<div class="pol-kv"><span>${k}</span><b>${val}</b></div>`;
    const bar = (n, c) => `<div class="pol-bar"><i style="width:${Math.max(0, Math.min(100, n))}%;background:${c}"></i></div>`;
    $('.body', v).innerHTML = `<div class="pol-card">` +
        row('상태', polState(o)) + row('계급', esc(o.grade) + (o.callsign ? ` · #${esc(o.callsign)}` : '')) + row('전화', esc(o.number || '-')) +
        row('현재 업무', esc(o.task || (o.onduty ? '대기' : '퇴근'))) + row('위치', esc(polPlace(o))) + row('거리', polDist(o.dist)) + `</div>` +
        `<div class="pol-card">` + row('체력', `${o.health ?? '-'}`) + bar(o.health, '#34c759') + row('방탄복', `${o.armor ?? 0}`) + bar(o.armor, '#0a84ff') +
        row('들고 있는 것', esc(o.weapon || '맨손')) + row('무전 채널', o.radio ? `CH ${o.radio}` : '꺼짐') + (o.cuffed ? row('주의', '수갑 찬 상태') : '') + `</div>` +
        `<div class="pol-card">` + (o.inCar ? row('이동', `🚓 ${esc(o.vehicle || '차량')} ${o.driver ? '운전 중' : '탑승'}`) + row('번호판', esc(o.plate || '-')) + row('속도', `${o.speed || 0} km/h`) : row('이동', '🚶 걷는 중')) + `</div>` +
        `<div class="req-acts" style="padding:0 2px"><button data-k="gps" class="pri blue">위치 표시</button>${o.number ? '<button data-k="call">전화</button><button data-k="sms">문자</button>' : ''}</div>`;
    const b = k => $(`[data-k=${k}]`, v);
    b('gps').onclick = () => post('waypoint', { x: o.x, y: o.y });
    if (b('call')) b('call').onclick = () => startCall(o.number);
    if (b('sms')) b('sms').onclick = () => smsThread(o.number);
}

function serviceAgency(s) {
    const v = view({ title: s.label, noBody: true });
    const body = document.createElement('div');
    body.className = 'body';
    const foot = document.createElement('div');
    foot.className = 'svc-actions';
    v.append(body, foot);
    let picked = null;
    const draw = () => {
        body.innerHTML = `<div class="section-title" style="margin-top:2px">호출 사유</div>` +
            s.reasons.map((r, i) => `<div class="reason ${picked === i ? 'on' : ''}" data-i="${i}"><div class="r-ic">${esc(r.icon)}</div><div class="main"><div class="t">${esc(r.label)}</div>${r.online ? '' : '<div class="s">지금 근무자 없음</div>'}</div><span class="radio"></span></div>`).join('') +
            `<div class="info">ⓘ 호출 사유 중 하나를 선택하고 서비스 호출을 시작하세요.</div>` +
            (picked !== null ? `<div class="label">추가로 전할 말 (선택)</div><textarea class="field" id="sa-b" maxlength="150" style="height:70px" placeholder="예) 은행 앞 흰색 차 옆에 있어요"></textarea>` : '');
        foot.innerHTML = `<div class="two"><button class="big" id="sa-call" style="background:#34a853">📞 전화</button><button class="big" id="sa-msg" style="background:#2f80ed">💬 메시지</button></div>` +
            `<button class="big" id="sa-go" style="background:#34a853" ${picked === null ? 'disabled' : ''}>서비스 호출</button>`;
        $$('.reason', body).forEach(d => d.onclick = () => { const b = $('#sa-b', body); const keep = b ? b.value : ''; picked = +d.dataset.i; draw(); const nb = $('#sa-b', body); if (nb) nb.value = keep; });
        $('#sa-call', foot).onclick = async () => {
            if (S.call) return showError('이미 통화 중이에요.');
            const r = await rpc('service.callAgency', { id: s.id, reason: picked !== null ? s.reasons[picked].id : '' });
            if (r.ok && !ENDED.has(r.id)) { S.call = { id: r.id, number: r.number, state: 'calling', agency: s.label }; renderCall(); }
        };
        $('#sa-msg', foot).onclick = async () => {
            const t = await sheet({ title: `${s.label}에 메시지`, sub: '근무 중인 직원 모두에게 문자로 가요.', input: { placeholder: '내용', max: 200 }, ok: '보내기' });
            if (!t) return;
            const r = await rpc('service.send', { id: s.id, body: t });
            if (r.ok) banner('service', s.label, `직원 ${r.sent}명에게 보냈어요.`);
        };
        $('#sa-go', foot).onclick = async () => {
            if (picked === null) return;
            const b = $('#sa-b', body);
            const r = await rpc('service.request', { id: s.id, reason: s.reasons[picked].id, body: b ? b.value : '' });
            if (r.ok) { v.onLeave = null; back(); serviceWait(r.request); }
        };
    };
    draw();
}

function serviceWait(req) {
    const v = view({ title: req.label, noBody: true });
    v.dataset.req = req.id;
    const body = document.createElement('div');
    body.className = 'body';
    body.style.display = 'flex'; body.style.flexDirection = 'column';
    const foot = document.createElement('div');
    foot.className = 'svc-actions';
    v.append(body, foot);
    const draw = (r) => {
        const st = r.status;
        const card = `<div class="reason on" style="cursor:default"><div class="r-ic">${esc(r.icon)}</div><div class="main"><div class="t">${esc(r.reasonLabel)}</div><div class="s">${st === 'assigned' ? '직원 이동 중' : st === 'pending' ? '서비스 접수 진행 중' : '종료된 호출'}</div></div><span class="radio"></span></div>`;
        let mid = '', btn = '';
        if (st === 'pending') {
            mid = `<div class="spinner"></div><div class="wait-t">직원을 배정하는 중입니다.<br>잠시 기다려주세요.</div><div class="wait-s">호출은 언제든지 취소할 수 있습니다.</div>`;
            btn = '<button class="big red" id="sw-x">호출 취소</button>';
        } else if (st === 'assigned') {
            mid = `<div class="done-ic ok">✓</div><div class="wait-t">직원이 배정됐어요!</div><div class="wait-s">담당: ${esc(nameOf(r.workerNum))} · 내 위치로 오는 중이에요.</div>` +
                `<div class="two" style="width:100%;margin-top:16px"><button class="big" id="sw-call" style="background:#34a853">📞 전화</button><button class="big" id="sw-sms" style="background:#2f80ed">💬 문자</button></div>`;
            btn = '<button class="big red" id="sw-x">호출 취소</button>';
        } else {
            const txt = { done: '서비스가 완료됐어요.', cancelled: '호출이 취소됐어요.', expired: '받을 수 있는 직원이 없어서\n호출이 취소됐어요.' }[st] || '종료된 호출이에요.';
            mid = `<div class="done-ic ${st === 'done' ? 'ok' : ''}">${st === 'done' ? '✓' : '!'}</div><div class="wait-t" style="white-space:pre-line">${txt}</div>`;
            btn = '<button class="big gray" id="sw-ok">확인</button>';
        }
        body.innerHTML = card + `<div class="wait-mid">${mid}</div>`;
        foot.innerHTML = btn;
        const on = (sel, root, fn) => { const b = $(sel, root); if (b) b.onclick = fn; };
        on('#sw-x', foot, async () => { if (!await sheet({ title: '호출을 취소할까요?', ok: '호출 취소', red: true })) return; const x = await rpc('service.cancel'); if (x.ok) { req.status = 'cancelled'; draw(req); } });
        on('#sw-ok', foot, back);
        on('#sw-call', body, () => startCall(r.workerNum));
        on('#sw-sms', body, () => smsThread(r.workerNum));
    };
    v.refresh = async () => { const r = await rpc('service.status', { id: req.id }, true); if (r.ok) { req = r.request; draw(req); } };
    v.show = (r) => { req = r; draw(r); };
    draw(req);
}

// ═════════════════════════════ 뉴스 ═════════════════════════════
function saveSettings() { post('saveSettings', S.settings); }

function appNews() {
    const v = view({ title: '', dark: true });
    v.style.background = '#0f0f12';
    const body = $('.body', v);
    const draw = async () => {
        const [r, lv] = await Promise.all([rpc('news.list'), rpc('live.state', {}, true)]);
        const list = r.list || [];
        if (list.length && list[0].id > (S.settings.lastNews || 0)) { S.settings.lastNews = list[0].id; saveSettings(); }
        S.badges.news = 0;
        body.innerHTML = `<div class="news-mast">선누도 일보</div>` +
            (r.missing ? '<div class="empty">신문사 모드(bnd_press)가 아직 켜져 있지 않아요.</div>' :
                list.length ? list.map((a, i) => `<div class="news-card" data-i="${i}">${a.image ? (isVid(a.image) ? `<div class="nimg vcell"><video src="${esc(a.image)}" muted preload="metadata" playsinline></video><i>▶</i></div>` : `<div class="nimg" style='background-image:${cssUrl(a.image)}'></div>`) : ''}<div class="nt">${a.kind === 'scoop' ? '<span class="tag">단독</span>' : ''}${esc(a.title)}</div><div class="np">${esc(a.preview)}${a.preview.length >= 80 ? '…' : ''}</div><div class="nm">${esc(a.author)} 기자 · ${ago(a.at)} · 조회 ${(a.views || 0).toLocaleString('ko-KR')} · 댓글 ${a.comments || 0}</div></div>`).join('') : '<div class="empty">아직 실린 기사가 없어요.</div>');
        $$('.news-card', body).forEach(d => d.onclick = () => newsArticle(list[+d.dataset.i].id));
        body.querySelector('.news-mast').insertAdjacentHTML('afterend', liveBlock(lv));
        const bw = $('.lc-watch', body), bs = $('.lc-stop', body), st = $('.live-start', body);
        if (bw) bw.onclick = async () => { await rpc('live.watch'); };
        if (bs) bs.onclick = async () => {
            if (!await sheet({ title: '라이브를 끝낼까요?', ok: '끝내기', red: true })) return;
            await rpc('live.stop'); draw();
        };
        if (st) st.onclick = async () => {
            const t = await sheet({ title: '🔴 라이브 시작', sub: '지금 내 카메라 화면과 목소리가 시청자에게 나가요. 방송국 라이브는 한 번에 하나만 돼요.', ok: '시작', input: { placeholder: '라이브 제목 (예: 도심 추격전 현장)', max: 40 } });
            if (!t) return;
            const res = await rpc('live.start', { title: t });
            if (res.ok) draw();
        };
    };
    v.refresh = draw;
    v.isNews = true;
    draw();
}

function liveBlock(lv) {
    if (!lv || !lv.ok || lv.enabled === false) return '';
    const L = lv.live;
    if (L) {
        const mins = Math.floor((L.elapsed || 0) / 60);
        return `<div class="live-card"><div class="lc-top"><span class="lw-live"><i></i>LIVE</span><span>시청 ${L.viewers || 0}명 · ${mins}분째</span></div>` +
            `<div class="lc-title">${esc(L.title)}</div><div class="lc-sub">${esc(L.name)} 기자</div>` +
            (lv.mine ? '<button class="lc-stop gray">내 라이브 끝내기</button>' : '<button class="lc-watch">▶ 시청하기</button>') + '</div>';
    }
    return lv.canHost ? '<button class="live-start">🔴 라이브 시작</button>' : '';
}

// 📢 다른 사람이 주변에 트는 음악
const SPK = {};   // [id] = { url, title, name, t0, audio, vol, idle }
function spkAt(sp) { return Math.max(0, (performance.now() - sp.t0) / 1000); }
function spkKill(sp) { if (sp && sp.audio) { audioKill(sp.audio); sp.audio = null; } }
function audioKill(a) { if (a) { a._want = null; a.pause(); a.removeAttribute('src'); } }
function onSpk(m) {
    const id = String(m.id);
    spkKill(SPK[id]);
    if (!m.data) { delete SPK[id]; spkPill(); return; }
    SPK[id] = { url: m.data.url, title: m.data.title || '음악', name: m.data.name || '', t0: performance.now() - (+m.data.elapsed || 0) * 1000, audio: null, vol: 0, idle: 0, owner: m.data.vol ?? 0.85 };
    onSpkVol({ vols: { [id]: (SPK[id] && SPK[id].vol) || 0 } });
}
// 주변 사람 음악 끄기: 바로 조용히 (게임 쪽도 2초 안에 소리 계산을 멈춰요)
function spkMuteApply() {
    if (S.settings.hearOthers !== false) return;
    for (const sp of Object.values(SPK)) { sp.vol = 0; spkKill(sp); }
    spkPill();
}
function onSpkVol(m) {
    const muted = S.settings.hearOthers === false;
    for (const [id, v] of Object.entries(m.vols || {})) {
        const sp = SPK[id];
        if (!sp) continue;
        sp.vol = muted ? 0 : (+v || 0);
        if (sp.vol > 0.001) {
            sp.idle = 0;
            if (!sp.audio) {   // 들리는 거리에 들어왔을 때만 불러와요
                const a = new Audio();
                a.preload = 'auto';
                a.addEventListener('loadedmetadata', () => { const at = spkAt(sp); if (a.duration && at < a.duration) a.currentTime = at; else { spkKill(sp); } });
                a.addEventListener('ended', () => spkKill(sp));
                a.addEventListener('error', () => spkKill(sp));
                sp.audio = a;
                setAudioSrc(a, sp.url);
            }
            sp.audio.volume = Math.max(0, Math.min(1, sp.vol * (sp.owner ?? 0.85)));   // 거리 × 트는 사람이 정한 소리 크기
        } else if (sp.audio) {
            sp.audio.volume = 0;
            if (++sp.idle > 50) spkKill(sp);   // 10초 넘게 안 들리면 끊어요
        }
    }
    spkPill();
}
// 트는 사람이 소리 크기를 바꿨어요
function onSpkOwnerVol(m) {
    const sp = SPK[String(m.id)];
    if (!sp) return;
    sp.owner = Math.max(0, Math.min(1, +m.vol || 0));
    if (sp.audio && sp.vol > 0.001) sp.audio.volume = Math.min(1, sp.vol * sp.owner);
}
// 내가 소리 크기를 바꾸면 → 주변에 틀고 있을 때 듣는 사람도 같이
let spkVolTimer = null;
function spkVolSend() {
    if (!M.speaker) return;
    clearTimeout(spkVolTimer);
    spkVolTimer = setTimeout(() => post('speakerVol', { vol: musicVolume() }), 200);
}
function spkPill() {
    let best = null;
    for (const sp of Object.values(SPK)) if (sp.audio && sp.vol > 0.05 && (!best || sp.vol > best.vol)) best = sp;
    const el = $('#spk-pill');
    el.classList.toggle('hidden', !best);
    if (best) el.textContent = `🔊 ${best.title}${best.name ? ' · ' + best.name : ''}`;
}

// 라이브 화면 (휴대폰 밖, 게임 화면 위)
const LV = { start: 0, timer: null };
function liveFmt() {
    const s = Math.max(0, Math.floor((Date.now() - LV.start) / 1000));
    const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, x = s % 60;
    return (h ? h + ':' : '') + String(m).padStart(2, '0') + ':' + String(x).padStart(2, '0');
}
function onLive(m) {
    if (m.mode === 'vf') {
        $('#live-vf').classList.toggle('hidden', !m.on);
        $('#live-host').classList.toggle('hidden', !!m.on);
        if (m.fov) $('#vf-z').textContent = '×' + (50 / m.fov).toFixed(1);
        return;
    }
    if (m.mode === 'chat') { liveChatAdd(m.msg); return; }
    if (m.mode === 'chatInput') {
        const box = LV.mode === 'host' ? $('#lh-chat') : $('#lw-chat');
        box.classList.toggle('typing', !!m.on);
        const inp = $('.lc-in input', box);
        if (m.on) { inp.value = ''; setTimeout(() => inp.focus(), 30); } else inp.blur();
        return;
    }
    if (m.mode === 'frame') {
        $('#live-watch').classList.toggle('full', !m.phone);
        $('#lw-hint').textContent = m.phone ? 'Space 전체 화면 · Enter 채팅 · Backspace 나가기' : 'Space 휴대폰 화면 · Enter 채팅 · Backspace 나가기';
        return;
    }
    if (m.mode === 'viewers') {
        $('#vf-v').textContent = `시청 ${m.viewers}`;
        $('#lw-v').textContent = `시청 ${m.viewers}`;
        $('#lh-v').textContent = `시청자 ${m.viewers}명`;
        return;
    }
    clearInterval(LV.timer);
    LV.mode = m.mode;
    $('#live-vf').classList.add('hidden');
    $('#lh-chat').classList.toggle('hidden', m.mode !== 'host');
    if (m.mode !== 'off') { $$('.lchat .lc-list').forEach(x => x.innerHTML = ''); (m.chat || []).forEach(liveChatAdd); }
    $$('.lchat').forEach(x => x.classList.remove('typing'));
    $('#live-watch').classList.toggle('hidden', m.mode !== 'watch');
    $('#live-host').classList.toggle('hidden', m.mode !== 'host');
    if (m.mode === 'off') return;
    LV.start = Date.now() - (m.elapsed || 0) * 1000;
    if (m.mode === 'watch') {
        $('#live-watch').classList.toggle('full', m.phone === false);
        $('#lw-hint').textContent = m.phone === false ? 'Space 휴대폰 화면 · Enter 채팅 · Backspace 나가기' : 'Space 전체 화면 · Enter 채팅 · Backspace 나가기';
        $('#lw-title').textContent = m.title || '';
        $('#lw-name').textContent = (m.name || '') + ' 기자';
        $('#lw-v').textContent = `시청 ${m.viewers || 1}`;
    } else {
        $('#lh-v').textContent = `시청자 ${m.viewers || 0}명`;
        $('#vf-v').textContent = `시청 ${m.viewers || 0}`;
    }
    const tick = () => { const t = liveFmt(); $('#lw-t').textContent = t; $('#lh-t').textContent = t; $('#vf-t').textContent = t; };
    tick();
    LV.timer = setInterval(tick, 1000);
}

function liveChatAdd(c) {
    if (!c) return;
    const html = `<div class="lc-m${c.host ? ' host' : ''}"><b>${esc(c.name)}${c.host ? ' 기자' : ''}</b>${esc(c.text)}</div>`;
    $$('.lchat .lc-list').forEach(list => {
        list.insertAdjacentHTML('beforeend', html);
        while (list.children.length > 40) list.firstElementChild.remove();
    });
}
// 휴대폰을 켠 채 게임 키(스페이스 · 엔터)를 누르면 방금 누른 버튼이 다시 눌리지 않게 포커스를 풀어요
document.addEventListener('click', e => { const b = e.target.closest && e.target.closest('button'); if (b) setTimeout(() => b.blur(), 0); }, true);
document.addEventListener('keydown', e => {
    const inp = e.target && e.target.closest && e.target.closest('.lc-in input');
    if (!inp) return;
    if (e.key === 'Enter') { e.preventDefault(); post('liveChatSend', { text: inp.value.trim() }); inp.value = ''; }
    else if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); post('liveChatClose', {}); }
}, true);

async function newsArticle(id) {
    const r = await rpc('news.article', { id });
    if (!r.ok) return;
    const a = r.article;
    const v = view({ title: '선누도 일보', dark: true });
    v.style.background = '#0f0f12';
    const body = $('.body', v);
    body.innerHTML = `<div class="article">${a.kind === 'scoop' ? '<span class="tag">단독</span>' : ''}<h2>${esc(a.title)}</h2><div class="am">${esc(a.author)} 기자 · ${hm(a.at)} · ${ago(a.at)} · 조회 ${(a.views || 0).toLocaleString('ko-KR')}</div>` +
        (a.image ? (isVid(a.image) ? `<video class="aimg" src="${esc(a.image)}" controls playsinline preload="metadata"></video>` : `<img class="aimg" src="${esc(a.image)}" onerror="this.remove()">`) : '') + `<div class="ac rich-news">${/<\/?(b|i|u|s|p|div|ul|ol|li|br|span)\b/i.test(String(a.content || '')) ? String(a.content || "").replace(/<script[\s\S]*?<\/script>/gi, "") : esc(String(a.content || '')).replace(/\n/g, '<br>')}</div></div><div class="news-cmts"></div>`;
    // 댓글
    const box = $('.news-cmts', body);
    const drawCmts = (list) => {
        box.innerHTML = `<div class="ncm-h">댓글 ${list.length}</div>` + (list.length ? list.map(c => `<div class="ncm"><div class="ncm-t"><b>${esc(c.name)}</b><span>${ago(c.at)}</span>${c.del ? `<button class="ncm-del" data-del="${c.id}">삭제</button>` : ''}</div><div class="ncm-b">${esc(c.body)}</div></div>`).join('') : '<div class="ncm-empty">첫 댓글을 남겨 보세요.</div>');
        $$('[data-del]', box).forEach(b => b.onclick = async () => {
            if (!await sheet({ title: '댓글을 지울까요?', ok: '삭제', red: true })) return;
            const x = await rpc('news.commentDelete', { cid: +b.dataset.del });
            if (x.ok) drawCmts(x.comments || []);
        });
    };
    drawCmts(r.comments || []);
    chatComposer(v, async t => {
        const x = await rpc('news.comment', { id: a.id, body: t });
        if (x.ok) { drawCmts(x.comments || []); body.scrollTop = body.scrollHeight; }
        return x.ok;
    });
    const ta = $('.composer textarea', v); if (ta) { ta.placeholder = '댓글 달기 (200자)'; ta.maxLength = 200; }
}

async function checkNews() {
    const r = await rpc('news.list', {}, true);
    if (!r.ok || !r.list) return;
    const last = S.settings.lastNews || 0;
    S.badges.news = r.list.filter(a => a.id > last).length;
    if (!last && r.list.length) { S.settings.lastNews = r.list[0].id; S.badges.news = 0; saveSettings(); }
    if (!topView()) renderHome();
}

// ═════════════════════════════ 은행 ═════════════════════════════
function appBank() {
    S.badges.bank = 0;
    const v = view({ title: '선누도 은행' });
    const body = $('.body', v);
    const draw = async (r) => {
        if (!r) r = await rpc('bank.info');
        if (!r.ok) return;
        body.innerHTML = `<div class="bank-card"><div class="bn">입출금 통장 · ${esc(r.name)}</div><div class="bb">${money(r.bank)}</div><div class="bc"><span>현금 ${money(r.cash)}</span><span>계좌 ${esc(r.account)}</span></div></div>` +
            `<button class="big" id="bk-send" style="background:#17a673">송금하기</button>` +
            `<div class="section-title">거래 내역</div>` +
            ((r.log || []).length ? `<div class="card">${r.log.map(l => `<div class="row"${(String(l.label).match(/\d{7,15}/) || [])[0] ? ` data-n="${(String(l.label).match(/\d{7,15}/) || [])[0]}"` : ' style="cursor:default"'}><div class="main"><div class="t" style="font-weight:500;font-size:14px">${esc(nameify(l.label))}</div><div class="s">${ago(l.created)}</div></div><div class="amount ${l.amount >= 0 ? 'plus' : 'minus'}">${l.amount >= 0 ? '+' : '-'}${money(Math.abs(l.amount))}</div></div>`).join('')}</div>` : '<div class="empty">휴대폰으로 주고받은 내역이 여기에 나와요.</div>');
        $('#bk-send', body).onclick = () => bankTransfer('');
        $$('.row[data-n]', body).forEach(rw => rw.onclick = () => numberInfo(rw.dataset.n));
    };
    v.refresh = () => draw();
    draw();
}

function bankTransfer(preset) {
    const v = view({ title: '송금' });
    const body = $('.body', v);
    let number = preset || '';
    const draw = () => {
        const amt = $('#bt-a', body) ? $('#bt-a', body).value : '';
        const memo = $('#bt-m', body) ? $('#bt-m', body).value : '';
        body.innerHTML = `<div class="label">받는 사람</div><div class="card" style="margin-bottom:9px"><div class="row" id="bt-pick"><div class="main"><div class="t">${number ? esc(nameOf(number)) : '연락처에서 고르기'}</div>${number ? `<div class="s">${fmtNum(number)}</div>` : ''}</div><div class="r">›</div></div></div>` +
            `<div class="label">보낼 금액 (원)</div><input class="field" id="bt-a" inputmode="numeric" placeholder="0" value="${esc(amt)}">` +
            `<div class="label">받는 사람에게 보일 메모 (선택)</div><input class="field" id="bt-m" maxlength="20" placeholder="예) 밥값" value="${esc(memo)}">` +
            `<button class="big" id="bt-ok" style="background:#17a673">보내기</button>`;
        $('#bt-pick', body).onclick = async () => { const r = await pickContacts({ title: '받는 사람', multi: false }); if (r && r[0]) { number = r[0]; draw(); } };
        $('#bt-ok', body).onclick = async () => {
            const amount = Math.floor(Number($('#bt-a', body).value.replace(/[^\d]/g, '')) || 0);
            if (!number) return showError('받는 사람을 골라 주세요.');
            if (amount <= 0) return showError('금액을 적어 주세요.');
            if (!await sheet({ title: `${money(amount)} 보낼까요?`, sub: `${nameOf(number)} (${fmtNum(number)})`, ok: '보내기' })) return;
            const r = await rpc('bank.transfer', { number, amount, memo: $('#bt-m', body).value });
            if (r.ok) { back(); banner('bank', '은행', `${money(amount)} 보냈어요.`); }
        };
    };
    draw();
}

// ═════════════════════════════ 녹음 ═════════════════════════════
function appRec() {
    const v = view({ title: '녹음' });
    const body = $('.body', v);
    let started = 0, timer = null;
    v.onLeave = () => clearInterval(timer);
    const draw = async () => {
        const r = await rpc('rec.list');
        const list = r.list || [];
        body.innerHTML = `<div class="rec-face"><div class="rec-time" id="rc-t">${started ? mmss((Date.now() - started) / 1000) : '00:00'}</div><div class="wave ${started ? 'on' : ''}">${Array.from({ length: 22 }, (_, i) => `<i style="animation-delay:${(i * 0.07) % 0.9}s"></i>`).join('')}</div><button class="rec-btn ${started ? 'on' : ''}" id="rc-b"><span></span></button></div>` +
            `<div class="note" style="text-align:center">게임에서는 실제 목소리가 저장되지 않아요.<br>녹음을 멈추면 들은 내용을 적어서 기록으로 남겨요.</div>` +
            (list.length ? `<div class="section-title">녹음 기록</div><div class="card">${list.map((x, i) => `<div class="row" data-i="${i}"><div class="main"><div class="t">${esc(x.title)}</div><div class="s">${esc(x.place || '')} · ${ago(x.created)}</div></div><div class="r">${mmss(x.seconds)}</div></div>`).join('')}</div>` : '');
        $('#rc-b', body).onclick = toggle;
        $$('.row[data-i]', body).forEach(d => d.onclick = () => recDetail(list[+d.dataset.i], draw));
    };
    const toggle = async () => {
        if (!started) {
            started = Date.now();
            draw();
            timer = setInterval(() => { const t = $('#rc-t'); if (t) t.textContent = mmss((Date.now() - started) / 1000); }, 500);
            return;
        }
        clearInterval(timer);
        const secs = Math.max(1, Math.round((Date.now() - started) / 1000));
        started = 0;
        const pl = await post('place');
        recSave(secs, (pl && pl.place) || '', draw);
        draw();
    };
    v.refresh = draw;
    draw();
}

function recSave(seconds, place, after) {
    const v = view({ title: '녹음 저장' });
    const body = $('.body', v);
    const d = new Date();
    body.innerHTML = `<div class="note">녹음 시간 ${mmss(seconds)}${place ? ` · ${esc(place)}` : ''}</div>` +
        `<div class="label">제목</div><input class="field" id="rs-t" maxlength="30" value="녹음 ${d.getMonth() + 1}/${d.getDate()} ${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}">` +
        `<div class="label">녹음된 내용</div><textarea class="field" id="rs-m" maxlength="500" placeholder="누가 무슨 말을 했는지 적어 두세요"></textarea>` +
        `<button class="big red" id="rs-ok">저장</button><button class="big gray" id="rs-no">저장 안 함</button>`;
    $('#rs-ok', body).onclick = async () => {
        const r = await rpc('rec.save', { title: $('#rs-t', body).value, memo: $('#rs-m', body).value, seconds, place });
        if (r.ok) back();
    };
    $('#rs-no', body).onclick = back;
}

function recDetail(x, after) {
    sheet({ title: x.title, sub: `${mmss(x.seconds)} · ${x.place || ''} · ${ago(x.created)}\n\n${x.memo || '(적어 둔 내용 없음)'}`, ok: '삭제', cancel: '닫기', red: true }).then(async del => {
        if (!del) return;
        if (!await sheet({ title: '녹음을 지울까요?', ok: '삭제', red: true })) return;
        const r = await rpc('rec.delete', { id: x.id });
        if (r.ok) after();
    });
}

// ========================== 배달 주문 (사업체 앱 · 소속이 아닌 사람) =====================
const DELIV_STATUS = { pending: '가게 확인 대기', accepted: '수락됨 · 배달 준비 중', delivering: '배달 중', done: '배달 완료', rejected: '가게가 거절했어요', expired: '시간이 지나 취소됐어요', cancelled: '취소했어요', failed: '배달에 실패했어요' };

async function appDelivery() {
    const v = view({ title: '배달 주문' });
    const body = $('.body', v);

    const drawList = async () => {
        const r = await rpc('deliv.list', {}, true);
        if (!r.ok) { body.innerHTML = `<div class="empty">${esc(r.error || '불러오지 못했어요.')}</div>`; return; }
        let html = '';
        if (r.mine) {
            const o = r.mine;
            html += `<div class="section-title">내 주문</div><div class="card"><div class="row"><div class="main">
                <div class="t">${esc(o.rest)}</div>
                <div class="s">${esc(o.items.map(i => `${i.label} x${i.n}`).join(', '))}</div>
                <div class="s">${money(o.total)} · ${esc(DELIV_STATUS[o.status] || o.status)}${o.courier ? ` · ${esc(o.courier)}` : ''}</div>
            </div></div></div>`;
            if (o.status === 'pending' || o.status === 'accepted') html += `<button class="big" id="dv-cancel" style="background:#d9534f">주문 취소</button>`;
            html += `<button class="big" id="dv-refresh" style="background:#17a673;margin-top:8px">새로고침</button>`;
        }
        html += `<div class="section-title">음식점 고르기</div><div class="card">${
            r.list.map(x => `<div class="row" data-ri="${x.ri}"><div class="main"><div class="t">${esc(x.label)}</div>
                <div class="s">${x.open ? `주문 가능 메뉴 ${x.count}개 · 배달비 ${money(r.fee)}` : '지금은 주문할 수 없어요'}</div></div>
                <div class="r">${x.open ? '주문' : ''}</div></div>`).join('') || '<div class="empty">배달하는 음식점이 없어요.</div>'
        }</div>`;
        body.innerHTML = html;

        $$('.row[data-ri]', body).forEach(row => row.onclick = () => {
            const x = r.list.find(z => z.ri === +row.dataset.ri);
            if (x && x.open) drawMenu(x.ri);
        });
        const c = $('#dv-cancel', body);
        if (c) c.onclick = async () => { const s = await rpc('deliv.cancel', { id: r.mine.id }); if (s.ok) drawList(); };
        const f = $('#dv-refresh', body);
        if (f) f.onclick = () => drawList();
    };

    const drawMenu = async (ri) => {
        const m = await rpc('deliv.menu', { ri }, true);
        if (!m.ok) { showError(m.error || '메뉴를 불러오지 못했어요.'); return drawList(); }
        const cart = {};
        const draw = () => {
            const qty = Object.values(cart).reduce((a, b) => a + b, 0);
            const sum = m.list.reduce((s, x) => s + (cart[x.item] || 0) * x.price, 0);
            body.innerHTML = `<div class="section-title">${esc(m.label)}</div><div class="card">${
                m.list.map(x => `<div class="row"><div class="main"><div class="t">${esc(x.label)}</div>
                    <div class="s">${money(x.price)} · 최대 ${x.stock}개</div></div>
                    <div class="r" style="display:flex;gap:10px;align-items:center">
                        <span data-minus="${esc(x.item)}" style="padding:4px 12px">−</span><b>${cart[x.item] || 0}</b><span data-plus="${esc(x.item)}" style="padding:4px 12px">＋</span>
                    </div></div>`).join('')
            }</div>
            <div class="section-title">합계</div><div class="card"><div class="row"><div class="main">
                <div class="t">${qty ? money(sum + m.fee) : '음식을 골라 주세요'}</div>
                <div class="s">음식 ${money(sum)} + 배달비 ${money(m.fee)} · 배달이 끝나면 내요</div></div></div></div>
            <button class="big" id="dv-order" style="background:#17a673" ${qty ? '' : 'disabled'}>주문하기</button>
            <button class="big" id="dv-back" style="background:#555;margin-top:8px">뒤로</button>`;

            $$('[data-plus]', body).forEach(b => b.onclick = () => {
                const x = m.list.find(z => z.item === b.dataset.plus);
                if ((cart[x.item] || 0) < x.stock) { cart[x.item] = (cart[x.item] || 0) + 1; draw(); }
            });
            $$('[data-minus]', body).forEach(b => b.onclick = () => {
                const k = b.dataset.minus;
                if ((cart[k] || 0) > 0) { cart[k] -= 1; draw(); }
            });
            $('#dv-back', body).onclick = () => drawList();
            $('#dv-order', body).onclick = async () => {
                const ok = await sheet({ title: '주문할까요?', sub: `${money(sum + m.fee)}을 배달이 끝나면 내요.`, ok: '주문' });
                if (!ok) return;
                const items = Object.entries(cart).filter(([, n]) => n > 0).map(([item, n]) => ({ item, n }));
                const s = await rpc('deliv.order', { ri, items });
                if (s.ok) drawList();
            };
        };
        draw();
    };

    drawList();
}

// ========================== 사업체 =====================
async function appBusiness() {
    const v = view({ title: '사업체' });
    const body = $('.body', v);

    const draw = async () => {
        const r = await rpc('biz.info', {}, true);
        if (!r.ok) {
            body.innerHTML = `<div class="empty">${esc(r.error || '사업체 정보를 불러오지 못했어요.')}</div>`;
            return;
        }

        const biz = r.business;
        const isOwner = r.isOwner;
        const members = r.members || [];

        let html = `<div class="section-title">${esc(biz.label || '사업체')}</div>`;
        html += `<div class="card"><div class="row"><div class="main"><div class="t">소유자</div><div class="s">${esc(biz.ownerName || '모름')}</div></div></div>`;
        html += `<div class="row"><div class="main"><div class="t">인원</div><div class="s">${members.length}명 / ${r.maxMembers || 8}명</div></div></div></div>`;

        html += `<div class="section-title">멤버</div>`;
        if (members.length) {
            html += `<div class="card">${members.map(m => `
                <div class="row" data-cid="${esc(m.citizenid)}">
                    <div class="main"><div class="t">${esc(m.name)}</div><div class="s">${esc(m.citizenid || '').slice(0,6)}...</div></div>
                    ${isOwner ? `<div class="r">해고</div>` : ''}
                </div>`).join('')}</div>`;
        } else {
            html += `<div class="empty">멤버가 없어요.</div>`;
        }

        if (isOwner) {
            html += `<div class="section-title">관리</div>`;
            html += `<button class="big" id="biz-invite" style="background:#17a673">멤버 초대</button>`;
        }

        body.innerHTML = html;

        $('#biz-invite', body).onclick = async () => {
            const id = await sheet({ title: '멤버 초대', input: { placeholder: '서버 ID', max: 10 }, ok: '초대' });
            if (!id) return;
            const s = await rpc('biz.invite', { serverId: parseInt(id) }, true);
            if (s.ok) draw(); else showError(s.error || '초대 실패');
        };

        $$('.row[data-cid]', body).forEach(row => {
            row.onclick = async () => {
                const cid = row.dataset.cid;
                const act = await choose('멤버 관리', [
                    { k: 'kick', label: '해고(추방)', red: true }
                ]);
                if (act === 'kick') {
                    if (!await sheet({ title: '정말 해고할까요?', ok: '해고', red: true })) return;
                    const s = await rpc('biz.kick', { citizenid: cid }, true);
                    if (s.ok) draw(); else showError(s.error || '실패');
                }
            };
        });
    };

    v.refresh = draw;
    draw();
}

// ═════════════════════════════ 메모 ═════════════════════════════
function appMemo() {
    const v = view({ title: '메모', actions: [{ html: ICON.plus, fn: () => memoEdit(null) }] });
    v.style.background = '#fffdf6';
    const body = $('.body', v);
    const draw = async () => {
        const r = await rpc('notes.list');
        const list = r.list || [];
        body.innerHTML = list.length ? `<div class="card">${list.map((n, i) => `<div class="row" data-i="${i}"><div class="main"><div class="t">${esc(n.title || (n.body || '').split('\n')[0] || '새 메모')}</div><div class="s">${ago(n.updated)} · ${esc((n.body || '').replace(/\n/g, ' '))}</div></div></div>`).join('')}</div>` : '<div class="empty">메모가 없어요.<br>오른쪽 위 + 로 새 메모를 써 보세요.</div>';
        $$('.row', body).forEach(d => d.onclick = () => memoEdit(list[+d.dataset.i]));
    };
    v.refresh = draw;
    draw();
}

function memoEdit(n) {
    let id = n ? n.id : 0;
    const v = view({ title: '', noBody: true, actions: [{ html: '삭제', fn: async () => {
        if (!id) { v.onLeave = null; back(); return; }
        if (!await sheet({ title: '메모를 지울까요?', ok: '삭제', red: true })) return;
        await rpc('notes.delete', { id });
        v.onLeave = null; back();
    } }] });
    $('.act', v).style.color = '#ff3b30';
    $('.head', v).style.background = '#fff';
    const ed = document.createElement('div');
    ed.className = 'memo-edit';
    ed.innerHTML = `<input maxlength="40" placeholder="제목" value="${esc(n ? n.title : '')}"><textarea maxlength="2000" placeholder="내용을 적어 주세요">${esc(n ? n.body : '')}</textarea>`;
    v.appendChild(ed);
    const [ti, ta] = [$('input', ed), $('textarea', ed)];
    const orig = ti.value + '\u0000' + ta.value;
    setTimeout(() => (n ? ta : ti).focus(), 60);
    // 뒤로 가면 자동 저장
    v.onLeave = () => {
        if (ti.value + '\u0000' + ta.value === orig) return;
        if (!ti.value.trim() && !ta.value.trim()) return;
        rpc('notes.save', { id, title: ti.value, body: ta.value }).then(() => { const t = topView(); if (t && t.refresh) t.refresh(); });
    };
}

// ═════════════════════════════ 선포티파이 ═════════════════════════════
const M = {
    audio: new Audio(), list: [], index: -1, radio: null, now: null, loading: false,
    src: 'mine', q: [], speaker: false,   // src: 지금 트는 목록 ('mine' 내 음악 · 'lib' 선누도 음악), q: 그 목록
};
S.library = S.library || [];

// 📢 주변에 틀기: 트는 곡 · 위치를 서버로 (멈추면 끄기)
let spkTimer = null, spkLast = '';
function spkSend() {
    // 곡이 넘어갈 때 멈춤 → 재생이 붙어서 오니까 잠깐 모았다가 마지막 상태만 보내요
    clearTimeout(spkTimer);
    spkTimer = setTimeout(() => {
        const t = M.q[M.index];
        const on = M.speaker && t && !M.audio.paused && !M.loading;
        const url = t && t.url;
        const key = on ? url + '|' + Math.round(M.audio.currentTime || 0) : '';
        if (!on && spkLast === '') return;
        spkLast = key;
        post('speaker', on ? { url, title: t.title.slice(0, 40), pos: M.audio.currentTime || 0, vol: musicVolume() } : {});
    }, 450);
}
M.audio.preload = 'auto';
M.audio.addEventListener('ended', () => musicAdvance());
M.audio.addEventListener('error', () => {
    if (M.index < 0) return;
    M.loading = false;
    const t = M.q[M.index];
    if (M.src === 'lib' && t) showError(/%20|%[0-9A-F]{2}/i.test(t.url) ? `곡 파일을 못 불러왔어요. 파일 이름에 띄어쓰기 · 특수문자가 있으면 게임에서 못 읽어요. bnd_phone/html/music 의 파일 이름을 영어 소문자 · 숫자 · _ 로 바꿔 주세요.` : `곡 파일을 찾지 못했어요: bnd_phone/html/${decodeURIComponent(t.url)} 이 서버에 있는지 확인해 주세요.`);
    else showError('재생할 수 없는 주소예요. 음악 파일(mp3 등) 주소인지 확인해 주세요.');
    M.index = -1;
    musicRefresh();
});
M.audio.addEventListener('playing', () => { M.loading = false; musicRefresh(); spkSend(); });
M.audio.addEventListener('pause', () => { musicRefresh(); spkSend(); });

function musicVolume() { return Math.max(0, Math.min(1, (S.settings.musicVol ?? 50) / 100)); }
function musicRefresh() { const t = topView(); if (t && t.dataset.music) t.refresh(); else if (!t && S.open) renderHome(); npUpdate(); }

// 지금 재생 중 (곡 · 라디오) → 작은 창 · 위쪽 섬
function npNow() {
    if (M.radio) {
        const st = (S.radio || []).find(s => s.id === M.radio) || { label: M.radio };
        return { t: M.now && M.now.song ? M.now.song : st.label, s: M.now && M.now.artist ? `${M.now.artist} · ${st.label}` : '📻 라디오', playing: true };
    }
    if (M.index >= 0 && M.q && M.q[M.index]) {
        const t = M.q[M.index];
        return { t: t.title, s: M.loading ? '불러오는 중…' : (M.speaker ? '📢 주변에 트는 중' : (t.artist || (M.src === 'lib' ? '선누도 음악' : '내 음악'))), playing: !M.audio.paused };
    }
    return null;
}
function npUpdate() {
    const n = npNow();
    // 휴대폰을 닫았을 때: 화면 오른쪽 아래 작은 창
    const mini = $('#np-mini');
    if (mini) {
        const show = !!n && !S.open && (n.playing || M.callPaused);
        mini.classList.toggle('hidden', !show);
        if (show) {
            $('.np-t', mini).textContent = n.t;
            $('.np-s', mini).textContent = M.callPaused ? '📞 통화 중이라 잠깐 멈췄어요' : (n.playing ? n.s : '⏸ 일시정지');
            mini.classList.toggle('paused', !n.playing);
        }
    }
    // 휴대폰 안 · 선포티파이 밖: 위쪽 섬이 늘어나서 곡 이름 (누르면 선포티파이)
    const isl = $('#phone .statusbar .island');
    if (isl) {
        const tv = topView();
        const show = !!n && S.open && !(tv && tv.dataset.music) && !S.call;
        isl.classList.toggle('np', show);
        if (show) {
            isl.innerHTML = `<span class="np-dot"><span class="eq"><i></i><i></i><i></i></span></span><span class="np-x">${esc(n.t)}</span>`;
            isl.onclick = () => { if (!(topView() && topView().dataset.music)) APPS.music.open(); };
        } else if (isl.innerHTML) { isl.innerHTML = ''; isl.onclick = null; }
    }
}
// 전화가 오거나 걸면 음악 · 라디오를 멈추고, 통화가 끝나면 다시 틀어요
function callMusicGuard() {
    if (S.call && !M.callPaused) {
        if (M.radio) { M.callPaused = { kind: 'radio', id: M.radio }; radioStop(true); }
        else if (M.index >= 0 && !M.audio.paused) { M.callPaused = { kind: 'music' }; M.audio.pause(); }
        if (M.callPaused) npUpdate();
    } else if (!S.call && M.callPaused) {
        const p = M.callPaused; M.callPaused = null;
        if (p.kind === 'radio') radioPlay(p.id);
        else if (M.index >= 0) M.audio.play().catch(() => { });
        npUpdate();
    }
}
setInterval(() => { callMusicGuard(); npUpdate(); }, 500);

function musicPlayFrom(src, i) {
    M.src = src;
    M.q = src === 'lib' ? S.library : M.list;
    musicPlay(i);
}
function musicPlay(i) {
    const t = M.q[i];
    if (!t) return;
    if (M.radio) radioStop(true);
    M.index = i;
    M.loading = true;
    M.audio.volume = musicVolume();
    setAudioSrc(M.audio, t.url);   // 올린 곡('up:')은 게임 연결로 받아 와서
    musicRefresh();
}
function musicToggle() {
    if (M.index < 0) return musicPlayFrom(M.src, 0);
    if (M.audio.paused) M.audio.play().catch(() => { }); else M.audio.pause();
    musicRefresh();
}
function musicAdvance() { if (M.q.length) musicPlay((M.index + 1) % M.q.length); }
function musicNext() { musicAdvance(); }
function musicPrev() { if (M.q.length) musicPlay((M.index - 1 + M.q.length) % M.q.length); }
function musicStop() { M.audio._want = null; M.audio.pause(); M.audio.removeAttribute('src'); M.index = -1; M.loading = false; spkSend(); }

async function radioPlay(id) {
    if (M.index >= 0) musicStop();
    M.radio = id;
    musicRefresh();
    const r = await post('radio', { action: 'play', station: id });
    if (r && r.station !== undefined) M.now = r;
    musicRefresh();
}
async function radioStop(silent) {
    M.radio = null; M.now = null;
    await post('radio', { action: 'stop' });
    if (!silent) musicRefresh();
}
async function radioSkip() {
    const r = await post('radio', { action: 'skip' });
    if (r && r.station !== undefined) M.now = r;
    musicRefresh();
}

function appMusic(startTab = 'radio') {
    const v = view({ title: '선포티파이', dark: true, noBody: true, actions: [{ html: ICON.plus, fn: musicAdd }] });
    v.dataset.music = '1';
    v.style.background = 'linear-gradient(180deg,#2b1745 0%,#121214 45%)';
    $('.head', v).style.background = 'transparent';
    const body = document.createElement('div');
    body.className = 'body';
    const bar = document.createElement('div');
    bar.className = 'mbar';
    const tabs = document.createElement('div');
    tabs.className = 'tabs mtabs';
    tabs.innerHTML = '<button data-t="radio">📻<span>GTA 라디오</span></button><button data-t="lib">🏙️<span>선누도 음악</span></button><button data-t="mine">🎵<span>내 음악</span></button>';
    v.append(body, bar, tabs);
    let tab = startTab;
    const plusBtn = $('.act', v);

    const drawBar = () => {
        let title = '', sub = '', playing = false, kind = '';
        if (M.radio) {
            const st = S.radio.find(s => s.id === M.radio) || { label: M.radio };
            kind = 'radio'; playing = true;
            title = M.now && M.now.song ? M.now.song : st.label;
            sub = M.now && M.now.artist ? `${M.now.artist} · ${st.label}` : '라디오 듣는 중';
        } else if (M.index >= 0) {
            const t = M.q[M.index];
            kind = 'mine'; playing = !M.audio.paused;
            title = t ? t.title : ''; sub = M.loading ? '불러오는 중…' : (M.speaker ? '📢 주변에 트는 중' : (M.src === 'lib' ? '선누도 음악' : '내 음악'));
        }
        if (!kind) { bar.innerHTML = ''; bar.classList.add('hidden'); return; }
        bar.classList.remove('hidden');
        bar.innerHTML = `<div class="art ${playing ? 'spin' : ''}">♪</div><div class="main"><div class="t">${esc(title)}</div><div class="s">${esc(sub)}</div></div>` +
            (kind === 'mine' ? (S.speakerOn ? `<button data-k="spk" class="spk ${M.speaker ? 'on' : ''}" title="주변에 틀기">📢</button>` : '') + `<button data-k="prev">⏮</button><button data-k="toggle">${playing ? '⏸' : '▶'}</button><button data-k="next">⏭</button>`
                : `<button data-k="skip" title="다음 곡">⏭</button><button data-k="stop">⏹</button>`);
        const on = (k, fn) => { const b = $(`[data-k=${k}]`, bar); if (b) b.onclick = fn; };
        on('prev', musicPrev); on('toggle', musicToggle); on('next', musicNext);
        on('skip', radioSkip); on('stop', () => radioStop());
        on('spk', () => {
            M.speaker = !M.speaker;
            banner('music', '선포티파이', M.speaker ? '📢 주변 사람들도 같이 들어요' : '이제 나만 들어요');
            spkSend(); drawBar();
        });
    };

    const draw = async () => {
        $$('button', tabs).forEach(b => b.classList.toggle('on', b.dataset.t === tab));
        plusBtn.style.visibility = tab === 'mine' ? 'visible' : 'hidden';
        if (tab === 'radio') {
            body.innerHTML = `<div class="mhero">GTA 라디오</div><div class="note" style="color:#aaa">걸어 다니면서도 들을 수 있어요. 나에게만 들려요.</div>` +
                `<div class="card">${S.radio.map((s, i) => `<div class="row mrow ${M.radio === s.id ? 'on' : ''}" data-i="${i}"><div class="avatar mav">${M.radio === s.id ? '<span class="eq"><i></i><i></i><i></i></span>' : esc(s.label.charAt(0))}</div><div class="main"><div class="t">${esc(s.label)}</div><div class="s">${esc(s.genre)}</div></div></div>`).join('')}</div>`;
            $$('.mrow', body).forEach(r => r.onclick = () => { const s = S.radio[+r.dataset.i]; M.radio === s.id ? radioStop() : radioPlay(s.id); });
        } else if (tab === 'lib') {
            // 서버에서 최신 목록 · 파일 있는지 받아요 (게임 안 설정으로 바뀐 이름까지)
            const lr = await rpc('music.lib', {}, true);
            if (lr && lr.ok && Array.isArray(lr.list)) {
                const cur = M.src === 'lib' && M.index >= 0 ? (S.library[M.index] || {}).url : null;
                S.library = lr.list.map(t => ({ title: String(t.title || t.file), artist: String(t.artist || ''), ok: t.ok !== false, bad: !!t.bad, url: 'music/' + String(t.file).split('/').map(encodeURIComponent).join('/') }));
                if (M.src === 'lib') { M.q = S.library; if (cur) M.index = S.library.findIndex(x => x.url === cur); }
            }
            const L = S.library;
            body.innerHTML = `<div class="mhero">선누도 음악</div><div class="note" style="color:#aaa">서버에 들어 있는 곡이에요. 누구나 틀 수 있어요.${S.speakerOn ? ' 아래 재생 막대의 📢 를 누르면 주변 사람도 같이 들어요.' : ''}</div>` +
                `<div class="mvol"><span>🔈</span><input type="range" min="0" max="100" value="${S.settings.musicVol ?? 50}" id="m-vol"><span>🔊</span></div>` +
                (L.length ? `<div class="card">${L.map((t, i) => `<div class="row mrow ${M.src === 'lib' && M.index === i ? 'on' : ''}" data-i="${i}"><div class="avatar mav">${M.src === 'lib' && M.index === i && !M.audio.paused ? '<span class="eq"><i></i><i></i><i></i></span>' : i + 1}</div><div class="main"><div class="t">${esc(t.title)}</div><div class="s">${t.ok === false ? '⚠️ 서버에 곡 파일이 없어요' : t.bad ? '⚠️ 파일 이름에 띄어쓰기가 있어 재생이 안 될 수 있어요' : esc(t.artist || '선누도')}</div></div>${t.ok === false ? '' : `<div class="r" data-ring="${i}" style="font-size:18px;padding:4px">⋯</div>`}</div>`).join('')}</div>`
                    : '<div class="empty" style="color:#aaa">아직 서버에 넣은 곡이 없어요.</div>');
            { const vr = $('#m-vol', body); vr.oninput = () => { S.settings.musicVol = +vr.value; M.audio.volume = musicVolume(); spkVolSend(); }; vr.onchange = saveSettings; }
            $$('.mrow', body).forEach(r => r.onclick = e => { if (e.target.dataset.ring !== undefined) return; const i = +r.dataset.i; (M.src === 'lib' && M.index === i) ? musicToggle() : musicPlayFrom('lib', i); });
            $$('[data-ring]', body).forEach(d => d.onclick = async () => { const t = L[+d.dataset.ring]; if (await choose(t.title, [{ k: 'ring', label: '🔔 벨소리로 설정' }]) === 'ring') setRingtone(t); });
        } else {
            if (!M.loaded) { const r = await rpc('music.list'); M.list = r.list || []; M.loaded = true; if (M.src === 'mine') M.q = M.list; }
            const vol = S.settings.musicVol ?? 50;
            body.innerHTML = `<div class="mhero">내 음악</div>` +
                `<div class="mvol"><span>🔈</span><input type="range" min="0" max="100" value="${vol}" id="m-vol"><span>🔊</span></div>` +
                // 다른 사람이 📢 로 트는 음악 끄기 (설정 앱의 '주변 사람 음악 듣기' 와 같은 설정)
                `<div class="mhear" id="m-hear"><span>${S.settings.hearOthers !== false ? '🔊' : '🔇'}</span><div class="main"><div class="t">주변 사람 음악</div><div class="s">${S.settings.hearOthers !== false ? '다른 사람이 📢 로 트는 음악이 들려요' : '꺼짐 · 다른 사람 음악이 안 들려요'}</div></div><div class="switch ${S.settings.hearOthers !== false ? 'on' : ''}"></div></div>` +
                (M.list.length ? `<div class="card">${M.list.map((t, i) => `<div class="row mrow ${M.src === 'mine' && M.index === i ? 'on' : ''}" data-i="${i}"><div class="avatar mav">${M.src === 'mine' && M.index === i && !M.audio.paused ? '<span class="eq"><i></i><i></i><i></i></span>' : i + 1}</div><div class="main"><div class="t">${esc(t.title)}</div><div class="s">${esc(t.url.replace(/^https:\/\//, ''))}</div></div><div class="r" data-del="${i}" style="font-size:18px;padding:4px">⋯</div></div>`).join('')}</div>`
                    : '<div class="empty" style="color:#aaa">저장한 곡이 없어요.<br>오른쪽 위 + 로 음악 파일 주소를 추가해 보세요.</div>') +
                `<div class="note" style="color:#888">mp3 · ogg 음악 파일 주소를 넣거나, + › 내 PC 에서 올리기로 파일을 바로 올릴 수 있어요.</div>`;
            const vr = $('#m-vol', body);
            vr.oninput = () => { S.settings.musicVol = +vr.value; M.audio.volume = musicVolume(); spkVolSend(); };
            vr.onchange = saveSettings;
            $('#m-hear', body).onclick = () => { S.settings.hearOthers = S.settings.hearOthers === false; saveSettings(); spkMuteApply(); draw(); };
            $$('.mrow', body).forEach(r => r.onclick = e => {
                if (e.target.dataset.del !== undefined) return;
                const i = +r.dataset.i; (M.src === 'mine' && M.index === i) ? musicToggle() : musicPlayFrom('mine', i);
            });
            $$('[data-del]', body).forEach(d => d.onclick = async () => {
                const t = M.list[+d.dataset.del];
                const act = await choose(t.title, [{ k: 'ring', label: '🔔 벨소리로 설정' }, { k: 'share', label: '📤 다른 사람에게 보내기' }, { k: 'del', label: '🗑 삭제', red: true }]);
                if (act === 'ring') return setRingtone(t);
                if (act === 'share') {
                    const num = await sheet({ title: '곡 보내기', sub: `"${t.title}" 을(를) 받을 사람 전화번호`, ok: '보내기', input: { placeholder: '전화번호', max: 15 } });
                    if (!num) return;
                    const r = await rpc('music.share', { id: t.id, number: num });
                    if (r.ok) banner('music', '선포티파이', '곡을 보냈어요. 상대 내 음악에 저장됐어요.');
                    return;
                }
                if (act !== 'del') return;
                if (!await sheet({ title: '곡을 지울까요?', sub: t.title, ok: '삭제', red: true })) return;
                const mineNow = M.src === 'mine';
                if (mineNow && M.index === +d.dataset.del) musicStop();
                const r = await rpc('music.delete', { id: t.id });
                if (r.ok) {
                    const cur = mineNow && M.index >= 0 ? M.list[M.index].id : null;
                    M.list = r.list || [];
                    if (mineNow) { M.q = M.list; M.index = cur ? M.list.findIndex(x => x.id === cur) : -1; }
                    draw();
                }
            });
        }
        drawBar();
    };
    // 내 PC 브라우저로 올리기: 주소 + 6자리 코드 (올리면 서버가 'musicUploaded' 로 알려 줘요)
    async function musicUpload() {
        if (topView() && topView().dataset.upload) return;   // 이미 열려 있으면 새 코드 안 만들어요
        const r = await rpc('music.uploadCode');
        if (!r.ok) return;
        if (!r.url) {   // 웹 주소 설정이 없으면 내가 접속한 서버 IP:포트로
            const e = await post('endpoint');
            const ep = e && e.ep ? String(e.ep) : '';
            if (!ep) return showError('서버 주소를 알 수 없어요. 관리자에게 Config.Music.Upload.BaseUrl 을 부탁해 주세요.');
            r.url = 'http://' + ep + r.path;
        }
        const u = view({ title: '내 PC 에서 올리기' });
        const b = $('.body', u);
        u.dataset.upload = '1';
        b.innerHTML = `<div class="up-steps"><div><b>1</b>PC 브라우저(크롬 등)로 이 주소를 열어요</div></div>` +
            `<div class="card up-url" id="up-url">${esc(r.url)}</div>` +
            `<div class="two" style="margin-top:8px"><button class="big gray" id="up-copy">주소 복사</button><button class="big gray" id="up-open">PC 브라우저로 열기</button></div>` +
            `<div class="up-steps"><div><b>2</b>이 코드를 넣고 곡 이름 · 파일을 골라 올려요</div></div>` +
            `<div class="up-code">${esc(r.code)}</div>` +
            `<div class="note" style="text-align:center">${r.minutes}분 동안 쓸 수 있어요 · 파일 하나 ${r.maxMB}MB 까지 · mp3 · ogg · m4a<br>올리면 내 음악에 바로 들어가요.</div>`;
        $('#up-copy', b).onclick = () => {
            const t = document.createElement('textarea');
            t.value = r.url; document.body.appendChild(t); t.select();
            try { document.execCommand('copy'); banner('music', '선포티파이', '주소를 복사했어요. PC 브라우저 주소창에 붙여 넣어요.'); } catch (e) { }
            t.remove();
        };
        $('#up-open', b).onclick = () => {
            if (window.invokeNative) { window.invokeNative('openUrl', r.url); banner('music', '선포티파이', 'PC 브라우저에서 열었어요. 게임 밖 창을 확인하세요.'); }
            else showError('브라우저를 열지 못했어요. 주소를 복사해서 열어 주세요.');
        };
    }
    async function musicAdd() {
        const f = view({ title: '곡 추가' });
        f.dataset.madd = '1';
        const b = $('.body', f);
        b.innerHTML = `<button class="big" id="ma-up" style="background:#8e44ff;margin-top:6px">💻 내 PC 에서 올리기</button>` +
            `<div class="note">PC 에 있는 mp3 를 바로 올려요. 광고 없이 서버에서 들려줘요.</div>` +
            `<div class="section-title">또는 음악 파일 주소로 넣기</div>` +
            `<div class="label">곡 이름</div><input class="field" id="ma-t" maxlength="40" placeholder="예) 드라이브 음악">` +
            `<div class="label">음악 파일 주소</div><input class="field" id="ma-u" maxlength="400" placeholder="https://…/song.mp3">` +
            `<button class="big gray" id="ma-test">미리 듣기</button><button class="big" id="ma-ok" style="background:#8e44ff">저장</button>` +
            `<div class="note">.mp3 · .ogg · .m4a 파일 주소를 넣어요.</div>`;
        let test = null;
        f.onLeave = () => audioKill(test);
        $('#ma-up', b).onclick = musicUpload;
        $('#ma-test', b).onclick = () => {
            const u = $('#ma-u', b).value.trim();
            if (!/^https:\/\//.test(u)) return showError('https:// 로 시작하는 주소를 넣어 주세요.');
            audioKill(test);
            test = new Audio(u); test.volume = musicVolume();
            test.addEventListener('playing', () => banner('music', '선포티파이', '재생되는 주소예요!'));
            test.addEventListener('error', () => showError('재생할 수 없는 주소예요.'));
            test.play().catch(() => showError('재생할 수 없는 주소예요.'));
            const mine = test;
            setTimeout(() => { if (test === mine) { audioKill(test); test = null; } }, 8000);
        };
        $('#ma-ok', b).onclick = async () => {
            const r = await rpc('music.add', { title: $('#ma-t', b).value, url: $('#ma-u', b).value.trim() });
            if (r.ok) { audioKill(test); test = null; f.onLeave = null; M.list = r.list || []; if (M.src === 'mine') M.q = M.list; back(); }
        };
    }
    $$('button', tabs).forEach(b => b.onclick = () => { tab = b.dataset.t; draw(); });
    v.refresh = draw;
    draw();
}

// ═════════════════════════════ 지하철 ═════════════════════════════
function etaText(t) {
    if (!t) return '정보 없음';
    if (t.sec <= 15) return '곧 도착' + (t.sec === 0 ? ' · 정차 중' : '');
    return `${Math.ceil(t.sec / 60)}분 후`;
}
function appUnstuck() {
    const v = view({ title: '끼임 탈출' });
    const body = $('.body', v);
    body.innerHTML = `<div style="padding:22px 18px;text-align:center">
        <div class="ic i-unstuck" style="width:84px;height:84px;border-radius:22px;margin:6px auto 16px;display:flex;align-items:center;justify-content:center">${APP_ICON.unstuck}</div>
        <div style="font-size:19px;font-weight:700;margin-bottom:8px">어딘가에 끼었나요?</div>
        <div style="font-size:14px;color:#6b6b70;line-height:1.55;margin-bottom:22px">차에서 안 내려지거나 벽 · 물건에 끼었을 때 눌러 주세요.<br>몇 초 동안 가만히 있으면 가까운 안전한 자리로 빼 드려요.</div>
        <button class="big" id="us-go" style="background:#ff7a1a">끼임 탈출하기</button>
        <div style="font-size:12px;color:#9a9aa0;margin-top:14px">기절 · 수갑 상태에서는 못 써요 · 3분에 한 번</div></div>`;
    $('#us-go', body).onclick = async () => {
        const r = await rpc('unstuck.check');
        if (!r.ok) return;   // 이유는 rpc 가 알림으로 보여 줘요
        post('unstuck', { wait: r.wait });
    };
}

function appMetro() {
    const v = view({ title: '선누도 지하철' });
    const body = $('.body', v);
    let info = null, sel = null, timer = null;
    const W = 300, H = 380, X = 92, TOP = 22;
    // 노선도: 역을 위에서 아래로 같은 간격으로 (보기 쉬운 지하철 노선도 모양)
    const layout = st => st.map((s, i) => ({ ...s, px: X, py: TOP + i * ((H - TOP * 2) / Math.max(1, st.length - 1)) }));
    const draw = async () => {
        const r = await rpc('metro.stations');
        if (!r.ok) { body.innerHTML = `<div class="empty">${esc(r.error || '불러오지 못했어요.')}</div>`; return; }
        info = r;
        const pts = layout(r.stations);
        const at = idx => { const i = Math.floor(idx), f = idx - i, a = pts[Math.min(i, pts.length - 1)], b = pts[Math.min(i + 1, pts.length - 1)]; return [a.px + (b.px - a.px) * f, a.py + (b.py - a.py) * f]; };
        const line = pts.map(p => `${p.px},${p.py}`).join(' ');
        const trains = (r.trains || []).map(t => { const [x, y] = at(t.idx); const off = t.dir === 'up' ? -16 : 16; return `<g transform="translate(${x + off},${y})"><circle r="6" fill="${t.driver ? '#ff9500' : '#2b6cd8'}" stroke="#fff" stroke-width="2"/></g>`; }).join('');
        body.innerHTML = `<div class="metro-map"><svg viewBox="0 0 ${W} ${H}">
            <polyline points="${line}" fill="none" stroke="#2b6cd8" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" opacity=".9"/>
            ${pts.map((p, i) => `<g class="mst${sel === p.name ? ' on' : ''}" data-i="${i}"><circle cx="${p.px}" cy="${p.py}" r="${sel === p.name ? 8 : 6}" fill="#fff" stroke="#1a1a1a" stroke-width="2.5"/>
              <text x="${p.px + 30}" y="${p.py + 4}">${esc(p.name)}</text><rect x="${p.px - 30}" y="${p.py - 14}" width="190" height="28" fill="transparent"/></g>`).join('')}
            <text class="dirl" x="${X - 16}" y="10" text-anchor="middle">▼</text><text class="dirl" x="${X + 16}" y="${H - 2}" text-anchor="middle">▲</text>
            ${trains}</svg>
            <div class="metro-legend"><span>왼쪽 ▼ ${esc(r.upLabel)} · 오른쪽 ▲ ${esc(r.downLabel)}</span></div><div class="metro-legend"><span><i style="background:#2b6cd8"></i>자동 열차</span><span><i style="background:#ff9500"></i>기관사 운행</span><span>요금 ${money(r.fare)}</span></div></div>
            <div id="mpanel">${sel ? '' : '<div class="note">역을 누르면 다음 열차가 몇 분 뒤에 오는지 보여 줘요.</div>'}</div>`;
        $$('.mst', body).forEach(g => g.onclick = () => { sel = pts[+g.dataset.i].name; draw(); });
        if (sel) panel();
    };
    const panel = async () => {
        const box = $('#mpanel', body);
        if (!box) return;
        const r = await rpc('metro.arrivals', { name: sel });
        if (!r.ok) { box.innerHTML = `<div class="empty">${esc(r.error || '')}</div>`; return; }
        const row = (label, list) => `<div class="mrow2"><div class="dir">${esc(label)}</div><div class="eta"><b>${etaText(list && list[0])}</b><span>다음 ${etaText(list && list[1])}</span></div></div>`;
        box.innerHTML = `<div class="card metro-card"><div class="mtitle">🚇 ${esc(sel)}역</div>
            ${r.upStop ? row(info.upLabel, r.up) : ''}${r.downStop ? row(info.downLabel, r.down) : ''}
            <div class="req-acts"><button data-k="gps">📍 역까지 길찾기</button></div></div>`;
        $('[data-k=gps]', box).onclick = () => { const s = info.stations.find(x => x.name === sel); if (s) post('waypoint', { x: s.x, y: s.y }); };
    };
    v.refresh = draw;
    draw();
    timer = setInterval(() => { if (!document.body.contains(v)) { clearInterval(timer); return; } draw(); }, 10000);
}

// ═════════════════════════════ 벨소리 ═════════════════════════════
// 기본: 휴대폰 안에서 만든 마림바 소리 (파일 없음) · 선포티파이 곡을 고르면 그 곡을 반복해요
const RING = { audio: null, ctx: null, timer: null };
const RING_NOTES = [[0, 1046.5], [0.18, 1568], [0.36, 1318.5], [0.54, 1568], [0.9, 1046.5], [1.08, 1568], [1.26, 1760], [1.44, 1568]];
function ringSynthOnce() {
    const ctx = RING.ctx || (RING.ctx = new (window.AudioContext || window.webkitAudioContext)());
    if (ctx.state === 'suspended') ctx.resume();
    const t0 = ctx.currentTime + 0.05;
    for (const [at, f] of RING_NOTES) {
        for (const [mul, vol] of [[1, 0.32], [4, 0.05]]) {   // 마림바: 기본음 + 높은 배음, 짧게 사라져요
            const o = ctx.createOscillator(), g = ctx.createGain();
            o.type = 'sine'; o.frequency.value = f * mul;
            g.gain.setValueAtTime(0, t0 + at);
            g.gain.linearRampToValueAtTime(vol, t0 + at + 0.006);
            g.gain.exponentialRampToValueAtTime(0.0001, t0 + at + (mul === 1 ? 0.55 : 0.12));
            o.connect(g).connect(ctx.destination);
            o.start(t0 + at); o.stop(t0 + at + 0.6);
        }
    }
}
function ringStart(preview = false) {
    ringStop();
    if (S.settings.silent && !preview) return;
    const t = S.settings.ringtone;
    if (t && t.url) {
        const a = new Audio();
        a.loop = true; a.volume = 0.7;
        a.addEventListener('error', () => { if (RING.audio === a) { audioKill(a); RING.audio = null; ringSynthLoop(); } });
        RING.audio = a;
        setAudioSrc(a, t.url);   // 받아 오면 바로 울려요 (실패하면 기본 벨소리)
    } else ringSynthLoop();
    if (preview) RING.preview = setTimeout(ringStop, 6000);
}
function ringSynthLoop() { try { ringSynthOnce(); RING.timer = setInterval(ringSynthOnce, 2600); } catch (e) { } }
function ringStop() {
    clearInterval(RING.timer); clearTimeout(RING.preview); RING.timer = null;
    if (RING.audio) { audioKill(RING.audio); RING.audio = null; }
}
function setRingtone(t) {
    S.settings.ringtone = t ? { title: t.title, url: t.url } : null;
    saveSettings();
    banner('settings', '벨소리', t ? `"${t.title}" 으로 바꿨어요.` : '기본 벨소리로 바꿨어요.');
}

// ═════════════════════════════ 자전거 (따릉이식: 탄 시간만큼 반납할 때) ═════════════════════════════
function appBike() {
    const v = view({ title: '자전거' });
    const body = $('.body', v);
    let tick = null, poll = null;
    v.onLeave = () => { clearInterval(tick); clearInterval(poll); };
    const km = m => m >= 1000 ? `${(m / 1000).toFixed(1)}km` : `${m}m`;
    const draw = async () => {
        const r = await rpc('bike.status', {}, true);
        if (!document.body.contains(v)) return;
        if (!r.ok) { body.innerHTML = `<div class="empty">${esc(r.error || '불러오지 못했어요.')}</div>`; return; }
        const R = r.renting, unit = r.unit;
        let html = '';
        if (R) {
            const off = R.now * 1000 - Date.now();   // 서버 시계와 차이
            html += `<div class="bk-ride"><div class="bk-k">이용 중</div><div class="bk-n">${esc(R.label)}</div>` +
                `<div class="bk-time" id="bk-t">${mmss(Math.max(0, (Date.now() + off) / 1000 - R.at))}</div>` +
                `<div class="bk-fee">지금까지 <b>${money(R.fee)}</b> · ${unit}분마다 ${money(R.rate)}</div>` +
                `<div class="bk-sub">아무 대여소에 반납하면 탄 시간만큼 계좌에서 빠져요 (최대 ${r.maxMinutes}분 요금까지)</div></div>` +
                `<div class="acts2"><div class="pri" id="bk-go">가까운 대여소 길찾기</div><div id="bk-lost" style="color:var(--red)">분실 신고</div></div>`;
            clearInterval(tick);
            tick = setInterval(() => { const t = $('#bk-t', body); if (t) t.textContent = mmss(Math.max(0, (Date.now() + off) / 1000 - R.at)); }, 1000);
        } else if (r.atStation) {
            html += `<div class="section-title">📍 ${esc(r.atStation)} 대여소 · 지금은 돈을 안 내요</div><div class="card">` +
                r.bikes.map((b, i) => `<div class="row" data-rent="${i + 1}"><div class="main"><div class="t">${esc(b.label)}</div><div class="s">${unit}분마다 ${money(b.rate)}</div></div><div class="r" style="color:var(--blue);font-weight:600">빌리기</div></div>`).join('') + `</div>`;
        } else {
            html += `<div class="bk-hint">대여소 앞에 가면 여기서 바로 빌릴 수 있어요.<br>빌릴 땐 돈을 안 내고, 반납할 때 탄 시간만큼 계좌에서 빠져요.</div>` +
                `<div class="section-title">요금 (${unit}분마다)</div><div class="card">${r.bikes.map(b => `<div class="row" style="cursor:default"><div class="main"><div class="t">${esc(b.label)}</div></div><div class="r">${money(b.rate)}</div></div>`).join('')}</div>`;
        }
        html += `<div class="section-title">가까운 대여소</div><div class="card">${r.stations.map((st, i) => `<div class="row" data-st="${i}"><div class="main"><div class="t">${esc(st.label)}</div></div><div class="r">${km(st.dist)}</div></div>`).join('') || '<div class="empty">대여소가 없어요.</div>'}</div>` +
            `<div class="note">${r.lostFee ? `자전거를 잃어버리면 분실 요금 ${money(r.lostFee)}이 더해져요. ` : ''}게임을 나가면 그때까지 탄 요금은 다음 접속 때 빠져요.</div>`;
        body.innerHTML = html;
        const wp = st => { post('waypoint', { x: st.x, y: st.y }); };
        $$('[data-st]', body).forEach(d => d.onclick = () => wp(r.stations[+d.dataset.st]));
        const go = $('#bk-go', body); if (go && r.stations[0]) go.onclick = () => wp(r.stations[0]);
        const lost = $('#bk-lost', body);
        if (lost) lost.onclick = async () => {
            if (!await sheet({ title: '분실 신고할까요?', sub: `지금까지 요금 ${money(R.fee)} + 분실 요금 ${money(r.lostFee)}이 계좌에서 빠지고 대여가 끝나요.`, ok: '분실 신고', red: true })) return;
            const x = await rpc('bike.lost'); if (x.ok) { banner('bike', '자전거', x.message); draw(); }
        };
        $$('[data-rent]', body).forEach(d => d.onclick = async () => {
            const b = r.bikes[+d.dataset.rent - 1];
            if (!await sheet({ title: `${b.label} 빌릴까요?`, sub: `${unit}분마다 ${money(b.rate)} · 반납할 때 계좌에서 빠져요.`, ok: '빌리기' })) return;
            const x = await rpc('bike.rent', { idx: +d.dataset.rent });
            if (x.ok) { banner('bike', '자전거', x.message); draw(); }
        });
    };
    v.refresh = draw;
    draw();
    poll = setInterval(draw, 15000);
}

// ═════════════════════════════ 설정 ═════════════════════════════
function appSettings() {
    const v = view({ title: '설정' });
    const body = $('.body', v);
    const draw = () => {
        body.innerHTML = `<div class="section-title">내 정보</div><div class="card"><div class="row" id="st-num"><div class="main"><div class="t">내 전화번호</div></div><div class="r" style="font-size:14px">${fmtNum(S.phone)}</div></div></div>` +
            `<div class="section-title">배경화면</div><div class="card"><div class="walls">${S.wallpapers.map(w => `<div data-w="${esc(w.id)}" class="${w.id === S.settings.wallpaper ? 'on' : ''}" style="background:${w.css}" title="${esc(w.label)}"></div>`).join('')}</div></div>` +
            `<div class="section-title">화면</div><div class="card"><div class="row" id="st-dark"><div class="main"><div class="t">다크 모드</div></div><div class="switch ${S.settings.dark ? 'on' : ''}"></div></div></div>` +
            `<div class="section-title">소리</div><div class="card"><div class="row" id="st-silent"><div class="main"><div class="t">무음 모드</div><div class="s">알림음과 벨소리를 꺼요</div></div><div class="switch ${S.settings.silent ? 'on' : ''}"></div></div>` +
            `<div class="row" id="st-ring"><div class="main"><div class="t">벨소리</div><div class="s">선포티파이 곡의 ⋯ 메뉴에서도 바꿀 수 있어요</div></div><div class="r">${esc(S.settings.ringtone ? S.settings.ringtone.title : '기본')}</div></div>` +
            `<div class="row" id="st-hear"><div class="main"><div class="t">주변 사람 음악 듣기</div><div class="s">다른 사람이 📢 로 트는 음악을 들어요</div></div><div class="switch ${S.settings.hearOthers !== false ? 'on' : ''}"></div></div></div>` +
            `<div class="section-title">정보</div><div class="card"><div class="row" style="cursor:default"><div class="main"><div class="t">기기 이름</div></div><div class="r">선누도폰</div></div><div class="row" style="cursor:default"><div class="main"><div class="t">휴대폰 열기 키</div></div><div class="r">M (키 설정에서 변경)</div></div></div>`;
        $$('[data-w]', body).forEach(d => d.onclick = () => { S.settings.wallpaper = d.dataset.w; applyWallpaper(); saveSettings(); draw(); });
        $('#st-silent', body).onclick = () => { S.settings.silent = !S.settings.silent; saveSettings(); draw(); };
        $('#st-dark', body).onclick = () => { S.settings.dark = !S.settings.dark; applyWallpaper(); saveSettings(); draw(); };
        $('#st-ring', body).onclick = async () => {
            const k = await choose('벨소리', [{ k: 'test', label: '▶ 미리 듣기' }, { k: 'def', label: '기본 벨소리로' }, { k: 'pick', label: '🎵 선포티파이에서 고르기' }]);
            if (k === 'test') ringStart(true);
            else if (k === 'def') { setRingtone(null); draw(); }
            else if (k === 'pick') appMusic('mine');
        };
        $('#st-hear', body).onclick = () => { S.settings.hearOthers = S.settings.hearOthers === false; saveSettings(); spkMuteApply(); draw(); };
        $('#st-num', body).onclick = () => {
            const t = document.createElement('textarea');
            t.value = S.phone; document.body.appendChild(t); t.select();
            try { document.execCommand('copy'); banner('settings', '설정', '전화번호를 복사했어요.'); } catch (e) { }
            t.remove();
        };
    };
    draw();
}

// ═════════════════════════════ 서버 알림 ═════════════════════════════
function topIs(attr, val) { const t = topView(); return t && String(t.dataset[attr]) === String(val); }

function onPush(kind, d) {
    d = d || {};
    switch (kind) {
        case 'sms':
            if (S.open && topIs('thread', d.from)) { topView().refresh(); break; }
            S.badges.sms++;
            banner('sms', nameOf(d.from), smsPreview(d.body), () => { goHome(); smsThread(d.from); });
            break;
        case 'talk':
            if (S.open && topIs('room', d.id)) { topView().refresh(); break; }
            S.badges.talk++;
            banner('talk', d.name, `${nameOf(d.from)}: ${d.body}`, () => { goHome(); talkRoom(d.id); });
            break;
        case 'talkInvite':
            S.badges.talk++;
            banner('talk', '톡톡', `'${d.name}' 방에 초대됐어요.`, () => { goHome(); talkRoom(d.id); });
            break;
        case 'incoming':
            S.call = { id: d.id, number: d.from, state: 'ringing' };
            callMusicGuard();
            ringStart();
            if (S.open) renderCall();
            else S.ringToast = toast('phone', nameOf(d.from), '전화가 왔어요 · M 키로 받기 · X 거절', true);
            break;
        case 'outgoing':
            if (!S.call) S.call = { id: d.id, number: d.to, state: 'calling' };
            else if (S.call.state === 'calling') S.call.id = d.id;
            renderCall();
            break;
        case 'speakerOther':
            if (S.call) { S.call.otherSpeaker = !!d.on; renderCall(); }
            break;
        case 'musicUploaded':
            M.loaded = false;
            banner('music', '선포티파이', `"${d.title || '곡'}" 을(를) 올렸어요. 내 음악에 들어갔어요.`, () => { goHome(); appMusic('mine'); });
            // 올리기 · 곡 추가 화면을 닫고 내 음악을 다시 불러와요
            while (topView() && (topView().dataset.upload || topView().dataset.madd)) back();
            { const t = topView(); if (t && t.dataset.music) t.refresh(); }
            break;
        case 'callStarted':
            ringStop();
            if (S.call) { S.call.state = 'talking'; S.call.started = Date.now(); S.call.id = d.id; }
            if (S.ringToast) { S.ringToast.remove(); S.ringToast = null; }
            renderCall();
            callPeek();
            break;
        case 'callEnded': {
            if (d.id) ENDED.add(d.id);
            if (S.call && S.call.id && d.id && S.call.id !== d.id) break;   // 다른(새) 통화는 그대로
            ringStop();
            const wasRinging = S.call && S.call.state === 'ringing' && !d.reason;
            const who = S.call ? S.call.number : null;
            S.call = null;
            if (S.ringToast) { S.ringToast.remove(); S.ringToast = null; }
            renderCall();
            if (d.reason) banner('phone', '전화', d.reason);
            else if (wasRinging && who) { S.badges.phone++; banner('phone', '부재중 전화', nameOf(who)); }
            break;
        }
        case 'svcNew': {
            // 직원용 호출은 전용 MDT에서만 관리해요.
            post('mdtPush', { kind: 'svcNew', data: d });
            break;
        }
        case 'svcUpdate': {
            const r = d.request || {};
            const t = topView();
            if (d.worker) {
                post('mdtPush', { kind: 'svcUpdate', data: d });
                break;
            }
            if (S.open && t && String(t.dataset.req) === String(r.id) && t.show) t.show(r);
            else if (S.open && t && t.dataset.service) t.refresh();
            if (d.text && !(S.open && t && t.dataset.service)) S.badges.service++;
            if (d.text) banner('service', r.label || '통합 서비스', d.text, () => { goHome(); serviceWait(r); });
            break;
        }
        case 'policeNew': {
            post('mdtPush', { kind: 'policeNew', data: d });
            break;
        }
        case 'policeInfo': {
            post('mdtPush', { kind: 'policeInfo', data: d });
            break;
        }
        case 'bank':
            S.badges.bank++;
            banner('bank', '은행', nameify(d.text), () => { goHome(); S.badges.bank = 0; appBank(); });
            break;
        case 'insta':
            S.badges.insta++;
            banner('insta', '선스타그램', d.text, () => { goHome(); S.badges.insta = 0; appInsta(); });
            break;
    }
    if (S.open && !topView()) renderHome();
}

// ═════════════════════════════ 게임에서 오는 신호 ═════════════════════════════
function fitScale() { document.documentElement.style.setProperty('--s', Math.min(1.3, Math.max(0.6, window.innerHeight / 1080)).toFixed(3)); }
window.addEventListener('resize', fitScale);
fitScale();

async function onOpen(m) {
    S.open = true;
    if (m.settings) S.settings = Object.assign({ wallpaper: 'mint', silent: false, lastNews: 0, musicVol: 50 }, m.settings);
    if (m.wallpapers) S.wallpapers = m.wallpapers;
    if (m.radio) S.radio = m.radio;
    if (Array.isArray(m.library)) S.library = m.library.filter(t => t && t.file).map(t => ({ title: String(t.title || t.file), artist: String(t.artist || ''), url: 'music/' + String(t.file).split('/').map(encodeURIComponent).join('/') }));
    if (m.speakerOn !== undefined) S.speakerOn = !!m.speakerOn;
    if (m.time) $('#clock').textContent = m.time;
    applyWallpaper();
    $('#phone').classList.remove('hidden');
    if (S.ringToast) { S.ringToast.remove(); S.ringToast = null; }
    PEEK.ring = null; clearTimeout(PEEK.timer); peekHide();
    renderCall();
    if (!topView()) renderHome();
    const r = await rpc('init', {}, true);
    if (r.ok) {
        S.phone = r.phone; S.contacts = r.contacts || []; S.job = r.job; S.gang = r.gang || ''; S.business = r.business || ''; S.cameraReady = !!r.camera;
        Object.assign(S.badges, r.badges || {});
        if (!topView()) renderHome();
        checkNews();
    } else if (r.error) showError(r.error);
}

window.addEventListener('message', e => {
    const m = e.data || {};
    switch (m.action) {
        case 'open': onOpen(m); break;
        case 'close':
            S.open = false;
            if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
            closeOverlays();
            $('#phone').classList.add('hidden');
            if (S.call && S.call.state === 'ringing') S.ringToast = toast('phone', nameOf(S.call.number), '전화가 왔어요 · M 키로 휴대폰을 열어 받기', true);
            else callPeek();
            break;
        case 'time': $('#clock').textContent = m.time; break;
        case 'hangup':   // 휴대폰을 닫은 채로 X
            if (S.call && !S.open) {
                const id = S.call.id;
                ringStop(); S.call = null;
                if (S.ringToast) { S.ringToast.remove(); S.ringToast = null; }
                renderCall();
                rpc('call.end', { id }, true);
            }
            break;
        case 'nowPlaying':
            if (M.radio && m.data && m.data.station === M.radio) {
                const changed = !M.now || M.now.song !== m.data.song;
                M.now = m.data;
                if (changed) musicRefresh();
            }
            break;
        case 'stopMusic': musicStop(); M.radio = null; M.now = null; break;
        case 'upChunk': upChunk(m); break;   // 올린 곡 조각 (upmusic.js)
        case 'upFail': upFail(m); break;
        case 'push': if (m.settings && !S.open) S.settings = Object.assign(S.settings || {}, m.settings); onPush(m.kind, m.data); break;
        case 'camera':
            S.camera = !!m.on;
            $('#camera-hint').classList.toggle('hidden', !m.on);
            $('#phone').classList.toggle('hidden', !!m.on || !S.open);
            if (m.on) camOpen(m.cfg || {}, m.max || 15); else camClose();
            break;
        case 'cameraHint': $('#camphone').classList.toggle('hidden', !!m.hide); break;
        case 'camKey': camKey(m.k); break;
        case 'sysNotify': sysNotify(m); break;
        case 'appNotify':
            if (m.app === 'news') S.badges.news = (S.badges.news || 0) + 1;
            banner(APPS[m.app] ? m.app : 'news', m.title, m.body, APPS[m.app] ? () => { goHome(); APPS[m.app].open(); } : null);
            break;
        case 'live': onLive(m); break;
        case 'spk': onSpk(m); break;
        case 'spkOwnerVol': onSpkOwnerVol(m); break;
        case 'spkVol': onSpkVol(m); break;
        case 'liveState': { const tv = topView(); if (tv && tv.isNews && tv.refresh) tv.refresh(); break; }
        case 'camTalk': camTalk(m.on); break;
        case 'camAim': CAM.aim = { x: +m.x || 0.5, y: +m.y || 0.5 }; break;
        case 'camPan': CAM.pan = { x: +m.x || 0, y: +m.y || 0 }; break;
        case 'openApp': if (m.app === 'gallery') appGallery(); break;
        case 'camCursor': $('#camphone').classList.toggle('cursor', !!m.on); CAM.cursor = !!m.on; camKeys(); break;
    }
});

document.addEventListener('keydown', e => {
    if (!S.open || S.camera || e.repeat) return;
    const typing = ['INPUT', 'TEXTAREA'].includes(document.activeElement && document.activeElement.tagName);
    // M 은 게임 키(휴대폰 열기)가 닫아 줘요 (걸으면서 쓸 수 있게 게임 입력이 살아 있어서, 여기서도 닫으면 두 번 눌린 셈이 돼요)
    if (e.key === 'Escape') { e.preventDefault(); post('close'); return; }
    if (e.key === 'Backspace' && !typing) {
        e.preventDefault();
        if ($('.sheet-wrap, .viewer')) closeOverlays();
        else if (topView()) back();
    }
});

// ═════════════════════════════ 카메라 (휴대폰 화면 안 미리보기 · 사진 · 동영상) ═════════════════════════════
// FiveM 전용 three.js (CfxTexture) 로 게임 화면을 휴대폰 화면 안에 그대로 그려요.
// 사진은 그 화면을 그대로 저장하고, 동영상은 그 화면을 녹화해요. (소리는 안 들어가요)
const CAM = { aim: { x: 0.5, y: 0.5 }, view: { x: 0.5, y: 0.5 }, pan: { x: 0, y: 0 }, on: false, mode: 'photo', land: false, zoom: 1, cfg: {}, max: 15, ready: false, recOn: false, busy: false, sec: 0, cursor: false };
const pad2 = n => String(n).padStart(2, '0');

function camKeys() {
    const k = $('#cam-keys');
    if (!k) return;
    const key = (b, t) => `<span class="ck"><b>${b}</b>${t}</span>`;
    if (CAM.busy) { k.innerHTML = `<span class="ck">${CAM.mode === 'video' ? '동영상' : '사진'}을 올리는 중이에요…</span>`; return; }
    if (CAM.recOn) { k.innerHTML = key('ENTER', '녹화 멈추기') + key('BACKSPACE', '나가기'); return; }
    k.innerHTML = key('ENTER', CAM.mode === 'video' ? '녹화' : '촬영') + key('ALT', CAM.cursor ? '커서 끄기' : '커서 전환') + key('SCROLL', '확대/축소') +
        key('←', CAM.land ? '세로 모드' : '가로 모드') + key('→', '카메라 전환') + key('↑', '사진/동영상') +
        key('우클릭+드래그', '구도 옮기기') + key('R', '구도 가운데') + key('BACKSPACE', '나가기');
}

function camLayout() {
    const ph = $('#camphone');
    ph.classList.toggle('land', CAM.land);
    $$('.cp-modes span', ph).forEach(e => e.classList.toggle('on', e.dataset.m === CAM.mode));
    $('#cp-shutter').classList.toggle('video', CAM.mode === 'video');
    $('#cp-shutter').classList.toggle('rec', CAM.recOn);
    $('#cp-zoom').textContent = CAM.zoom.toFixed(1) + '×';
    $('.cp-rec', ph).classList.toggle('hidden', !CAM.recOn);
    $('#cp-rec-t').textContent = `${pad2(Math.floor(CAM.sec / 60))}:${pad2(CAM.sec % 60)}`;
    const d = new Date();
    $('#cp-clock').textContent = `${d.getHours()}:${pad2(d.getMinutes())}`;
    camKeys();
    requestAnimationFrame(camSize);
}

async function camThumb(url) {
    if (!url) { const r = await rpc('gallery.list', {}, true); url = r && r.list && r.list[0] && r.list[0].url; }
    const t = $('#cp-thumb');
    if (!url) { t.innerHTML = ''; t.style.backgroundImage = ''; return; }
    if (isVid(url)) { t.style.backgroundImage = ''; t.innerHTML = `<video src="${esc(url)}" muted preload="metadata"></video>`; }
    else { t.innerHTML = ''; t.style.backgroundImage = cssUrl(url); }
}

function loadThree() {
    if (window.THREE && THREE.CfxTexture) return Promise.resolve();
    return new Promise((ok, no) => {
        const sc = document.createElement('script');
        sc.src = 'https://cdn.jsdelivr.net/npm/@citizenfx/three@0.100.0/build/three.min.js';
        sc.onload = () => (window.THREE && THREE.CfxTexture) ? ok() : no(new Error('no CfxTexture'));
        sc.onerror = () => no(new Error('load failed'));
        document.head.appendChild(sc);
    });
}

function camInitGL() {
    if (CAM.gl) return;
    const canvas = $('#cp-canvas');
    const renderer = new THREE.WebGLRenderer({ canvas, antialias: false, preserveDrawingBuffer: true });
    renderer.autoClear = false;
    const cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 10);
    cam.position.z = 1;
    const scene = new THREE.Scene();
    const tex = new THREE.CfxTexture();
    tex.needsUpdate = true;
    const mat = new THREE.ShaderMaterial({
        uniforms: { tDiffuse: { value: tex }, uScale: { value: new THREE.Vector2(1, 1) }, uCenter: { value: new THREE.Vector2(0.5, 0.5) } },
        vertexShader: 'varying vec2 vUv; void main() { vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
        fragmentShader: 'varying vec2 vUv; uniform sampler2D tDiffuse; uniform vec2 uScale; uniform vec2 uCenter; void main() { gl_FragColor = texture2D(tDiffuse, uCenter + (vUv - vec2(0.5)) * uScale); }',
    });
    const quad = new THREE.Mesh(new THREE.PlaneBufferGeometry(2, 2), mat);
    scene.add(quad);
    CAM.gl = { renderer, cam, scene, mat, canvas };
    camSize();
}

// 휴대폰 화면 비율에 맞춰 게임 화면 가운데를 잘라서 보여 줘요 (+ 확대)
function camSize() {
    if (!CAM.gl) return;
    const c = CAM.gl.canvas, box = c.parentElement;
    const w = Math.max(2, Math.round(box.clientWidth * 1.5)), h = Math.max(2, Math.round(box.clientHeight * 1.5));
    if (c.width !== w || c.height !== h) CAM.gl.renderer.setSize(w, h, false);
    const sA = window.innerWidth / window.innerHeight, tA = w / h;
    CAM.gl.mat.uniforms.uScale.value.set(Math.min(1, tA / sA) / CAM.zoom, Math.min(1, sA / tA) / CAM.zoom);
}

// 구도: 셀카면 얼굴을 따라가고(camAim) + 오른쪽 마우스로 옮긴 만큼(camPan). 화면 밖으로는 안 나가게
function camCenter() {
    const sc = CAM.gl.mat.uniforms.uScale.value, c = CAM.gl.mat.uniforms.uCenter.value;
    const tx = CAM.aim.x + CAM.pan.x * 0.5, ty = (1 - CAM.aim.y) - CAM.pan.y * 0.5;
    CAM.view.x += (tx - CAM.view.x) * 0.18;
    CAM.view.y += (ty - CAM.view.y) * 0.18;
    const hx = sc.x / 2, hy = sc.y / 2;
    c.set(Math.min(1 - hx, Math.max(hx, CAM.view.x)), Math.min(1 - hy, Math.max(hy, CAM.view.y)));
}
function camDraw() { const g = CAM.gl; camCenter(); g.renderer.clear(); g.renderer.render(g.scene, g.cam); }
function camLoop() { if (!CAM.on || !CAM.ready) return; camDraw(); CAM.raf = requestAnimationFrame(camLoop); }

async function camOpen(cfg, max) {
    CAM.aim = { x: 0.5, y: 0.5 }; CAM.view = { x: 0.5, y: 0.5 }; CAM.pan = { x: 0, y: 0 };
    CAM.on = true; CAM.cfg = cfg; CAM.max = max; CAM.mode = 'photo'; CAM.zoom = 1; CAM.land = false; CAM.cursor = false;
    $('#camphone').classList.remove('hidden', 'cursor');
    $('.cp-fallback').textContent = '카메라를 켜는 중…';
    $('.cp-fallback').classList.remove('hidden');
    camLayout();
    camThumb();
    try {
        await loadThree();
        camInitGL();
        CAM.ready = true;
        $('.cp-fallback').classList.add('hidden');
        if (CAM.on) camLoop();
    } catch (e) {
        CAM.ready = false;
        $('.cp-fallback').textContent = '미리보기를 쓸 수 없어요.\n사진은 전체 화면으로 찍혀요.';
    }
}

function camClose() {
    CAM.on = false;
    cancelAnimationFrame(CAM.raf);
    if (CAM.recOn) recStop();
    setTimeout(() => { if (!CAM.on) camMicOff(); }, 1500);   // 녹화가 마저 끝난 뒤 마이크를 놓아요
}

function camFlash() {
    const f = $('.cp-flash');
    f.classList.remove('go'); void f.offsetWidth; f.classList.add('go');
}

function camKey(k) {
    if (!CAM.on) return;
    if (k === 'shoot') return camShoot();
    if (CAM.recOn || CAM.busy) return;          // 녹화 · 업로드 중에는 화면을 안 바꿔요
    if (k === 'mode') {
        if (CAM.mode === 'photo' && !CAM.cfg.video) return post('vidNotify', { text: '동영상 저장소가 설정되지 않았어요.', type: 'error' });
        CAM.mode = CAM.mode === 'photo' ? 'video' : 'photo';
    } else if (k === 'land') CAM.land = !CAM.land;
    else if (k === 'zoomIn') CAM.zoom = Math.min(3, Math.round((CAM.zoom + 0.1) * 10) / 10);
    else if (k === 'zoomOut') CAM.zoom = Math.max(1, Math.round((CAM.zoom - 0.1) * 10) / 10);
    camLayout();
}

let lastUploadError = '';
async function uploadBlob(cfg, blob, name) {
    lastUploadError = '';
    if (!cfg || !cfg.url) { lastUploadError = '저장소 없음'; return null; }
    try {
        const fd = new FormData();
        fd.append(cfg.field, blob, name);
        const res = await fetch(cfg.url, { method: 'POST', headers: cfg.headers || {}, body: fd });
        const txt = await res.text();
        let j = {};
        try { j = JSON.parse(txt); } catch (e) {}
        const url = j.url || (j.attachments && j.attachments[0] && j.attachments[0].url) || (j.data && j.data.url) || null;
        if (!url) {
            lastUploadError = `HTTP ${res.status}` + (res.status === 413 ? ' · 파일이 너무 커요' : '');
            console.log('[bnd_phone] 업로드 실패', res.status, txt.slice(0, 300));
        }
        return url;
    } catch (e) { lastUploadError = '연결 실패'; console.log('[bnd_phone] 업로드 오류', String(e)); return null; }
}

async function camShoot() {
    if (CAM.mode === 'video') return CAM.recOn ? recStop() : recStart();
    if (CAM.busy) return;
    if (!CAM.ready || !CAM.cfg.image) return post('camFallbackShot');   // 미리보기가 안 되면 예전 방식(전체 화면)으로
    post('camSound', { k: 'shot' });
    camDraw();
    camFlash();
    const blob = await new Promise(r => CAM.gl.canvas.toBlob(r, 'image/jpeg', 0.9));
    CAM.busy = true; camKeys();
    const url = blob ? await uploadBlob(CAM.cfg.image, blob, 'photo.jpg') : null;
    CAM.busy = false; camKeys();
    if (!url) return post('vidNotify', { text: `사진을 올리지 못했어요. (${lastUploadError || '알 수 없음'})`, type: 'error' });
    const r = await rpc('gallery.add', { url }, true);
    post('vidNotify', r.ok ? { text: '갤러리에 사진을 저장했어요.', type: 'success' } : { text: r.error || '사진을 저장하지 못했어요.', type: 'error' });
    if (r.ok) camThumb(url);
}

// 동영상 목소리: 내 마이크를 담되, 게임에서 말하는 중일 때만 소리가 들어가요
async function camMic() {
    if (CAM.mic) return CAM.mic;
    if (CAM.micDenied || !navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) return null;
    try {
        const stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } });
        const ctx = new (window.AudioContext || window.webkitAudioContext)();
        if (ctx.state === 'suspended') ctx.resume().catch(() => { });
        const src = ctx.createMediaStreamSource(stream);
        const gain = ctx.createGain();
        gain.gain.value = CAM.talking ? 1 : 0;
        const dst = ctx.createMediaStreamDestination();
        src.connect(gain); gain.connect(dst);
        CAM.mic = { stream, ctx, gain, track: dst.stream.getAudioTracks()[0] };
        return CAM.mic;
    } catch (e) {
        CAM.micDenied = true;
        post('vidNotify', { text: '마이크를 쓸 수 없어서 소리 없이 찍어요. (FiveM 이 마이크 허용을 물어보면 허용해 주세요)', type: 'error' });
        return null;
    }
}
function camMicOff() {
    if (!CAM.mic) return;
    try { CAM.mic.stream.getTracks().forEach(t => t.stop()); CAM.mic.ctx.close(); } catch (e) {}
    CAM.mic = null;
}
function camTalk(on) {
    CAM.talking = !!on;
    if (CAM.mic) { const g = CAM.mic.gain.gain, t = CAM.mic.ctx.currentTime; g.cancelScheduledValues(t); g.setTargetAtTime(on ? 1 : 0, t, on ? 0.02 : 0.12); }
}

async function recStart() {
    if (CAM.recOn || CAM.busy || CAM.micWait) return;
    if (!CAM.ready) return post('vidNotify', { text: '동영상 촬영을 준비하지 못했어요. 인터넷 연결을 확인해 주세요.', type: 'error' });
    if (!CAM.cfg.video) return post('vidNotify', { text: '동영상 저장소가 설정되지 않았어요.', type: 'error' });
    const mime = ['video/webm;codecs=vp9', 'video/webm;codecs=vp8', 'video/webm'].find(t => window.MediaRecorder && MediaRecorder.isTypeSupported(t));
    if (!mime) return post('vidNotify', { text: '이 PC 에서는 동영상 녹화를 할 수 없어요.', type: 'error' });
    const chunks = [];
    CAM.micWait = true;
    const mic = await camMic();
    CAM.micWait = false;
    if (!CAM.on || CAM.recOn) return;
    const stream = CAM.gl.canvas.captureStream(30);
    if (mic && mic.track) stream.addTrack(mic.track);
    const vmime = mic ? (['video/webm;codecs=vp9,opus', 'video/webm;codecs=vp8,opus'].find(t => MediaRecorder.isTypeSupported(t)) || mime) : mime;
    const rec = new MediaRecorder(stream, { mimeType: vmime, videoBitsPerSecond: 2000000, audioBitsPerSecond: 64000 });
    rec.ondataavailable = e => { if (e.data && e.data.size) chunks.push(e.data); };
    rec.onstop = async () => {
        CAM.busy = true; camLayout();
        const vblob = new Blob(chunks, { type: 'video/webm' });
        const size = vblob.size;
        const url = await uploadBlob(CAM.cfg.video, vblob, 'video.webm');
        CAM.busy = false; camLayout();
        if (!url) return post('vidNotify', { text: `동영상을 올리지 못했어요. (${lastUploadError || '알 수 없음'} · ${(size / 1048576).toFixed(1)}MB)`, type: 'error' });
        const full = isVid(url) ? url : url + '#bndvideo';
        const r = await rpc('gallery.add', { url: full }, true);
        post('vidNotify', r.ok ? { text: '갤러리에 동영상을 저장했어요.', type: 'success' } : { text: r.error || '동영상을 저장하지 못했어요.', type: 'error' });
        if (r.ok && CAM.on) camThumb(full);
    };
    CAM.recOn = true; CAM.sec = 0; CAM.rec = rec;
    post('camSound', { k: 'rec' });
    rec.start(1000);
    CAM.tick = setInterval(() => { CAM.sec++; camLayout(); if (CAM.sec >= CAM.max) recStop(); }, 1000);
    camLayout();
}

function recStop() {
    if (!CAM.recOn) return;
    CAM.recOn = false;
    clearInterval(CAM.tick);
    try { CAM.rec.stop(); } catch (e) {}
    camLayout();
}

// 커서(ALT)로 누르는 버튼들
$('#cp-shutter').onclick = e => { e.stopPropagation(); camShoot(); };
$('#cp-flip').onclick = e => { e.stopPropagation(); post('camAction', { act: 'flip' }); };
$('#cp-thumb').onclick = e => { e.stopPropagation(); post('camAction', { act: 'gallery' }); };
$$('#camphone .cp-modes span').forEach(e => e.onclick = () => { if (e.dataset.m !== CAM.mode) camKey('mode'); });
window.addEventListener('resize', camSize);

$('#homebar').onclick = () => {
    if (S.call && S.call.state !== 'ringing' && !S.callMin) { S.callMin = true; renderCall(); return; }   // 통화 중: 통화 화면만 내려요
    goHome();
};
renderHome();

// 글자 칠 때는 게임 입력을 막아 달라고 알려요 (걸으면서 휴대폰 쓰기)
(function () {
    const isField = el => el && (['INPUT', 'TEXTAREA'].includes(el.tagName) || el.isContentEditable);
    let last = false;
    const tell = on => { if (on !== last) { last = on; post('typing', { on }); } };
    document.addEventListener('focusin', e => tell(isField(e.target)));
    document.addEventListener('focusout', () => setTimeout(() => tell(isField(document.activeElement)), 0));
})();
