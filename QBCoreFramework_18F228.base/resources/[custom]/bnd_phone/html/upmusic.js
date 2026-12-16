'use strict';
// ─────────────────────────────────────────────────────────────
// 선포티파이 올린 곡 ('up:<파일>')
//   웹 주소 없이 게임 연결로 받아요: 화면 → upGet → 서버가 조각을 보내요 → Blob 주소로 재생
//   한 번 받은 곡은 이 PC (휴대폰 화면 저장소 IndexedDB) 에 저장해 두고 다음부터는 바로 틀어요
// ─────────────────────────────────────────────────────────────
const UP = { mem: {}, wait: {} };
const UP_TYPE = { mp3: 'audio/mpeg', ogg: 'audio/ogg', m4a: 'audio/mp4' };
function upName(url) { const m = /^up:([0-9a-f]+\.(mp3|ogg|m4a))$/i.exec(String(url || '')); return m ? m[1].toLowerCase() : null; }

let upDb = null;
function upIdb() {
    if (upDb) return upDb;
    upDb = new Promise(resolve => {
        try {
            const r = indexedDB.open('bnd_phone_music', 1);
            r.onupgradeneeded = () => r.result.createObjectStore('songs');
            r.onsuccess = () => resolve(r.result);
            r.onerror = () => resolve(null);
        } catch (e) { resolve(null); }
    });
    return upDb;
}
async function upIdbGet(name) {
    const db = await upIdb();
    if (!db) return null;
    return new Promise(resolve => {
        try { const q = db.transaction('songs').objectStore('songs').get(name); q.onsuccess = () => resolve(q.result || null); q.onerror = () => resolve(null); }
        catch (e) { resolve(null); }
    });
}
async function upIdbPut(name, blob) {
    const db = await upIdb();
    if (!db) return;
    try { db.transaction('songs', 'readwrite').objectStore('songs').put(blob, name); } catch (e) { }
}

// 'up:<파일>' → 재생할 수 있는 blob: 주소
function upSrc(url) {
    const name = upName(url);
    if (!name) return Promise.reject(new Error('not up'));
    if (UP.mem[name]) return Promise.resolve(UP.mem[name]);
    if (UP.wait[name]) return UP.wait[name].promise;
    const w = { parts: [], got: 0 };
    w.promise = new Promise((resolve, reject) => { w.resolve = resolve; w.reject = reject; });
    UP.wait[name] = w;
    w.timer = setTimeout(() => upDone(name, null), 180000);   // 3분 안에 다 안 오면 포기
    upIdbGet(name).then(blob => {
        if (blob) return upDone(name, blob, true);
        post('upGet', { name });
    });
    return w.promise;
}
function upDone(name, blob, cached) {
    const w = UP.wait[name];
    if (!w) return;
    clearTimeout(w.timer);
    delete UP.wait[name];
    if (!blob) return w.reject(new Error('fail'));
    UP.mem[name] = URL.createObjectURL(blob);
    if (!cached) upIdbPut(name, blob);
    w.resolve(UP.mem[name]);
}
// 서버에서 온 조각 (base64)
function upChunk(m) {
    const name = String(m.name || '').toLowerCase();
    const w = UP.wait[name];
    if (!w) return;
    const bin = atob(m.b64 || '');
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    if (!w.parts[m.i]) w.got++;
    w.parts[m.i] = bytes;
    w.n = m.n;
    if (w.got >= m.n) upDone(name, new Blob(w.parts.slice(1), { type: UP_TYPE[name.split('.').pop()] || 'audio/mpeg' }));
}
function upFail(m) { upDone(String(m.name || '').toLowerCase(), null); }

// <audio> 에 주소 넣기: 'up:' 곡은 받아 온 다음에 (그사이 다른 곡으로 바뀌면 무시) · 실패하면 error 이벤트
function setAudioSrc(a, url, autoplay = true) {
    a._want = url;
    if (!upName(url)) { a.src = url; if (autoplay) a.play().catch(() => { }); return; }
    upSrc(url).then(u => {
        if (a._want !== url) return;
        a.src = u;
        if (autoplay) a.play().catch(() => { });
    }).catch(() => { if (a._want === url) a.dispatchEvent(new Event('error')); });
}
