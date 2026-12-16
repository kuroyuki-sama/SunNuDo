'use strict';
// ─────────────────────────────────────────────────────────────
// 유튜브 재생 (선포티파이 · 📢 주변 · 벨소리)
//   유튜브 공식 임베드 플레이어(IFrame API)를 화면 밖에 숨겨 두고 소리만 써요.
//   HTML <audio> 와 같은 모양(src · play · pause · volume · currentTime · 이벤트)이라
//   app.js 는 mediaFor(주소) 만 부르면 mp3 든 유튜브든 똑같이 다뤄요.
// ─────────────────────────────────────────────────────────────

// 주소 → { video, list } (유튜브가 아니면 null)
function ytParse(url) {
    let u;
    try { u = new URL(String(url || '')); } catch (e) { return null; }
    const h = u.hostname.replace(/^(www|m|music)\./, '');
    let video = null;
    if (h === 'youtu.be') video = u.pathname.slice(1).split('/')[0];
    else if (h === 'youtube.com' || h === 'youtube-nocookie.com') {
        video = u.searchParams.get('v') || (u.pathname.match(/^\/(?:shorts|embed|live)\/([\w-]{6,})/) || [])[1] || null;
    } else return null;
    const list = u.searchParams.get('list');
    if (!video && !list) return null;
    return { video: video && /^[\w-]{6,20}$/.test(video) ? video : null, list: list && /^[\w-]{6,64}$/.test(list) ? list : null };
}
const isYt = url => !!ytParse(url);

let ytApi = null;
function ytReady() {
    if (ytApi) return ytApi;
    ytApi = new Promise(resolve => {
        if (window.YT && window.YT.Player) return resolve(window.YT);
        const prev = window.onYouTubeIframeAPIReady;
        window.onYouTubeIframeAPIReady = () => { if (prev) prev(); resolve(window.YT); };
        const s = document.createElement('script');
        s.src = 'https://www.youtube.com/iframe_api';
        document.head.appendChild(s);
    });
    return ytApi;
}

class YtAudio {
    constructor() {
        this._src = ''; this._vol = 1; this._ls = {}; this._state = -1; this._player = null; this._pending = null; this._started = false;
        this.loop = false; this.preload = 'auto';
        const box = document.createElement('div');
        box.className = 'ytbox';
        box.appendChild(document.createElement('div'));
        document.body.appendChild(box);
        this._box = box;
    }
    addEventListener(ev, fn) { (this._ls[ev] = this._ls[ev] || []).push(fn); }
    _emit(ev) { (this._ls[ev] || []).forEach(fn => { try { fn(); } catch (e) { } }); }
    get src() { return this._src; }
    set src(url) {
        this._src = String(url || '');
        this._started = false;
        const p = ytParse(this._src);
        if (!p) { this._emit('error'); return; }
        this._pending = p;
        ytReady().then(YT => this._load(YT));
    }
    _load(YT) {
        const p = this._pending;
        if (!p) return;
        const cue = () => {
            if (p.list) this._player.loadPlaylist({ list: p.list, listType: 'playlist', index: 0 });
            else this._player.loadVideoById(p.video);
            this._player.setVolume(Math.round(this._vol * 100));
        };
        if (this._player) { this._pending = null; return cue(); }
        this._player = new YT.Player(this._box.firstChild, {
            width: 320, height: 180,
            playerVars: { autoplay: 1, controls: 0, disablekb: 1, playsinline: 1, origin: location.origin },
            events: {
                onReady: () => { this._pending = null; cue(); },
                onStateChange: e => {
                    this._state = e.data;
                    if (e.data === YT.PlayerState.PLAYING) {
                        if (!this._started) { this._started = true; this._emit('loadedmetadata'); }
                        this._emit('playing');
                    } else if (e.data === YT.PlayerState.PAUSED) this._emit('pause');
                    else if (e.data === YT.PlayerState.ENDED) {
                        // 재생목록은 유튜브가 알아서 넘기고, 끝까지 가면 여기로 와요
                        if (this.loop) { this._player.seekTo(0, true); this._player.playVideo(); } else this._emit('ended');
                    }
                },
                onError: () => this._emit('error'),   // 101 · 150: 임베드 금지 영상, 100: 없는 영상
            },
        });
    }
    play() { if (this._player && this._player.playVideo) this._player.playVideo(); return Promise.resolve(); }
    pause() { if (this._player && this._player.pauseVideo) this._player.pauseVideo(); }
    get paused() { return !(this._state === 1 || this._state === 3) || !this._player; }
    get volume() { return this._vol; }
    set volume(v) { this._vol = Math.max(0, Math.min(1, +v || 0)); if (this._player && this._player.setVolume) this._player.setVolume(Math.round(this._vol * 100)); }
    get currentTime() { return this._player && this._player.getCurrentTime ? this._player.getCurrentTime() : 0; }
    set currentTime(t) { if (this._player && this._player.seekTo) this._player.seekTo(+t || 0, true); }
    get duration() { return this._player && this._player.getDuration ? this._player.getDuration() : 0; }
    removeAttribute() { this._src = ''; this._pending = null; if (this._player && this._player.stopVideo) this._player.stopVideo(); }
    destroy() { this.removeAttribute(); if (this._player && this._player.destroy) this._player.destroy(); this._box.remove(); }
    // 재생목록 안에서 앞뒤 곡 · 지금 곡 제목 · 지금 곡 주소 (📢 로 다른 사람에게 보낼 때)
    get isList() { return !!(ytParse(this._src) || {}).list; }
    next() { if (this._player && this._player.nextVideo) this._player.nextVideo(); }
    prev() { if (this._player && this._player.previousVideo) this._player.previousVideo(); }
    get title() { const d = this._player && this._player.getVideoData ? this._player.getVideoData() : null; return d && d.title || ''; }
    get nowUrl() { const d = this._player && this._player.getVideoData ? this._player.getVideoData() : null; return d && d.video_id ? `https://youtu.be/${d.video_id}` : this._src; }
}

// 주소에 맞는 재생기 하나 (mp3 → <audio>, 유튜브 → YtAudio)
function mediaFor(url) {
    if (isYt(url)) { const y = new YtAudio(); y.src = url; return y; }
    return new Audio(url);
}
// 다 쓴 재생기 치우기 (유튜브는 iframe 까지 지워요)
function mediaKill(a) { if (!a) return; if (a.destroy) a.destroy(); else { a.pause(); a.removeAttribute('src'); } }

// 선포티파이 본 재생기: 곡마다 <audio> 와 YtAudio 를 바꿔 써도 이벤트는 한 곳으로
class HybridAudio {
    constructor() {
        this._a = new Audio(); this._y = null; this._cur = this._a; this._ls = {};
        ['ended', 'error', 'playing', 'pause', 'loadedmetadata'].forEach(ev => this._a.addEventListener(ev, () => { if (this._cur === this._a) this._emit(ev); }));
    }
    _yt() {
        if (!this._y) {
            this._y = new YtAudio();
            ['ended', 'error', 'playing', 'pause', 'loadedmetadata'].forEach(ev => this._y.addEventListener(ev, () => { if (this._cur === this._y) this._emit(ev); }));
        }
        return this._y;
    }
    addEventListener(ev, fn) { (this._ls[ev] = this._ls[ev] || []).push(fn); }
    _emit(ev) { (this._ls[ev] || []).forEach(fn => fn()); }
    get src() { return this._cur.src; }
    set src(url) {
        const next = isYt(url) ? this._yt() : this._a;
        if (next !== this._cur) { this._cur.pause(); if (this._cur === this._a) this._a.removeAttribute('src'); else this._y.removeAttribute(); }
        this._cur = next;
        next.volume = this._vol ?? 1;
        next.src = url;
    }
    set preload(v) { this._a.preload = v; }
    play() { return this._cur.play(); }
    pause() { this._cur.pause(); }
    get paused() { return this._cur.paused; }
    get volume() { return this._vol ?? 1; }
    set volume(v) { this._vol = v; this._cur.volume = v; }
    get currentTime() { return this._cur.currentTime; }
    set currentTime(t) { this._cur.currentTime = t; }
    get duration() { return this._cur.duration; }
    removeAttribute(k) { this._cur.pause(); this._cur.removeAttribute(k); }
    get isYt() { return this._cur === this._y; }
    get isList() { return this.isYt && this._y.isList; }
    next() { if (this.isYt) this._y.next(); }
    prev() { if (this.isYt) this._y.prev(); }
    get ytTitle() { return this.isYt ? this._y.title : ''; }
    get nowUrl() { return this.isYt ? this._y.nowUrl : this._a.src; }
}
