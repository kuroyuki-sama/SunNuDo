// 습격 미니게임: 타자 해킹 (떨어지는 영단어) · 자물쇠 따기 · 금고 문 소리
(() => {
const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'bnd_raid';
const post = (n, d) => fetch(`https://${RES}/${n}`, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(d || {}) }).catch(() => {});
const css = document.createElement('style');
css.textContent = `
.mg { position: fixed; left: 50%; top: 50%; transform: translate(-50%,-50%); background: rgba(24,28,29,.96); color: #e8efec; display: none;
  font-family: 'Malgun Gothic','Apple SD Gothic Neo',sans-serif; box-shadow: 0 1.4vh 5vh rgba(0,0,0,.55); border: 1px solid rgba(77,220,140,.45); user-select: none; }
.mg h1 { margin: 0; padding: 1.5vh 0 1.3vh; text-align: center; font-size: 1.75vh; font-weight: 700; background: linear-gradient(rgba(61,180,110,.05), rgba(61,180,110,.22)); border-bottom: 1px solid rgba(255,255,255,.12); }
.mg .in { padding: 1.6vh 2vh; }
.mg .ln { display: flex; justify-content: space-between; align-items: center; font-size: 1.45vh; color: #a9b6b1; }
.mg .ln b { color: #fff; }
.mg button { font: inherit; font-size: 1.45vh; color: #fff; background: #34504a; border: 1px solid rgba(255,255,255,.14); padding: .9vh 2.4vh; cursor: pointer; }
.mg button:hover { background: #43675e; }
#ty { width: 52vh; }
#tySeg { display: flex; gap: .25vh; margin: .8vh 0 1.4vh; } #tySeg i { flex: 1; height: .75vh; background: #4b5353; } #tySeg i.on { background: #4ddc8c; }
#tyF { position: relative; height: 46vh; overflow: hidden; background: #171c1d; border: 1px solid rgba(255,255,255,.18); }
#tyD { position: absolute; left: 0; right: 0; bottom: 0; height: 5vh; border-top: 2px solid #e0455a; background: linear-gradient(rgba(224,69,90,.06), rgba(224,69,90,.3)); display: flex; align-items: center; justify-content: flex-end; gap: .7vh; padding-right: 1.4vh; box-sizing: border-box; }
#tyD i { width: 1.1vh; height: 1.1vh; border-radius: 50%; background: #ff4d63; } #tyD i.off { background: #4a3034; }
#tyF.hit { animation: tyhit .35s; } @keyframes tyhit { 40% { background: #4a1f27; } }
.wd { position: absolute; top: 0; white-space: pre; font-size: 1.65vh; font-weight: 600; padding: .75vh 1.2vh; background: #3b4746; border: 1px solid rgba(255,255,255,.16); color: #f2f6f4; }
.wd u { text-decoration: none; color: #4ddc8c; }
#tyI { margin: 1.4vh 0; height: 4vh; display: flex; align-items: center; padding: 0 1.3vh; font-size: 1.7vh; background: #12171a; border: 1px solid rgba(255,255,255,.22); }
#tyI::after { content: ''; width: 1px; height: 2vh; background: #fff; margin-left: 1px; animation: bl 1s steps(2) infinite; } @keyframes bl { 50% { opacity: 0; } }
#tyI.bad { border-color: #ff4d63; }
#lk { width: 44vh; } #lk svg { display: block; width: 34vh; height: 34vh; margin: .6vh auto 1.2vh; }
#lkH { display: flex; gap: .6vh; } #lkH i { width: 3.4vh; height: .8vh; background: #4ddc8c; } #lkH i.off { background: #4b5353; }
.mg .tip { text-align: center; font-size: 1.4vh; color: #a9b6b1; margin-top: 1vh; }`;
document.head.appendChild(css);
const add = h => { const d = document.createElement('div'); d.innerHTML = h; document.body.appendChild(d.firstElementChild); };
add(`<div id="ty" class="mg"><h1>보안 해킹</h1><div class="in"><div class="ln"><span id="tyN"></span><span id="tyC"></span></div><div id="tySeg"></div>
<div id="tyF"><div id="tyD"></div></div><div id="tyI"></div><div class="ln"><span>시간 <b id="tyT"></b></span><button id="tyX">중단</button></div></div></div>`);
add(`<div id="lk" class="mg"><h1>자물쇠 따기</h1><div class="in"><div class="ln"><span>락픽</span><span id="lkH"></span></div>
<svg viewBox="-100 -100 200 200"><circle r="92" fill="#2b3234" stroke="#59666a" stroke-width="3"/><circle r="70" fill="#8d9698"/><circle r="66" fill="#a9b2b3"/>
<g id="lkC"><circle r="50" fill="#c9a24a"/><circle r="50" fill="none" stroke="#7d6226" stroke-width="3"/><circle r="38" fill="#d8b461"/><path d="M-6 -20 a9 9 0 1 1 12 0 L10 24 L-10 24 Z" fill="#241d10"/></g>
<g id="lkP"><rect x="-2.2" y="-96" width="4.4" height="88" rx="2" fill="#e9eef0" stroke="#5b6468" stroke-width="1"/><rect x="-5" y="-99" width="10" height="26" rx="3" fill="#c0392b"/></g></svg>
<div class="ln"><span class="tip" style="margin:0">마우스로 각도를 찾고, 스페이스를 꾹 눌러 돌리세요</span><button id="lkX">중단</button></div></div></div>`);
const $ = i => document.getElementById(i);
let G = null;                                  // 지금 하는 게임 { type, id, ... }
function end(ok) {
  if (!G) return;
  const g = G; G = null; cancelAnimationFrame(g.raf);
  setTimeout(() => { if (!G) { $('ty').style.display = $('lk').style.display = 'none'; } }, ok ? 350 : 500);
  post('heistGame', { id: g.id, ok: !!ok });
}
let ac; const tone = (f, t, v, type) => { try { ac = ac || new AudioContext(); const o = ac.createOscillator(), g = ac.createGain(); o.type = type || 'square'; o.frequency.value = f; g.gain.setValueAtTime(v, ac.currentTime); g.gain.exponentialRampToValueAtTime(.0001, ac.currentTime + t); o.connect(g).connect(ac.destination); o.start(); o.stop(ac.currentTime + t); } catch (e) {} };

// ───── 타자 해킹
const WORDS = 'access admin agent alarm array binary branch buffer bypass cache cipher client cluster commit cookie crypto daemon debug decode delete deploy device domain driver encrypt engine error exploit export filter firewall folder format gateway hacker handle header import inject input kernel keyboard library login malware matrix memory method mirror module monitor network number object output packet parser password patch payload permit phantom pixel port process protocol proxy public python query random record reboot remote render reset router runtime sandbox scanner schema script secure server shadow signal socket source static stream string switch syntax system target terminal thread token trace trigger tunnel update upload vault vector virus wallet window worker'.split(' ');
function typing(d) {
  G = { type: 'ty', id: d.id, need: d.words || 15, lives: d.lives || 3, max: d.lives || 3, secs: d.seconds || 45, fall: d.fall || 11, every: d.every || 2, done: 0, buf: '', list: [], t0: performance.now(), next: 0, last: performance.now() };
  $('tyN').textContent = d.name || 'D01'; document.querySelectorAll('.wd').forEach(e => e.remove());
  $('tySeg').innerHTML = '<i></i>'.repeat(G.need); $('ty').style.display = 'block'; draw(); G.raf = requestAnimationFrame(tick);
}
function draw() {
  $('tyC').textContent = `${G.done} / ${G.need}`;
  [...$('tySeg').children].forEach((e, i) => e.className = i < G.done ? 'on' : '');
  $('tyD').innerHTML = Array.from({ length: G.max }, (_, i) => `<i class="${i < G.max - G.lives ? 'off' : ''}"></i>`).join('');
  $('tyI').textContent = G.buf;
  for (const w of G.list) w.el.innerHTML = G.buf && w.word.startsWith(G.buf) ? `<u>${G.buf}</u>${w.word.slice(G.buf.length)}` : w.word;
}
function spawn() {
  const ok = WORDS.filter(w => !G.list.some(x => x.word.startsWith(w) || w.startsWith(x.word)) && w !== G.prev);   // 화면의 단어끼리 겹치지 않게
  const word = ok[Math.random() * ok.length | 0], el = document.createElement('div');
  el.className = 'wd'; el.textContent = word; $('tyF').insertBefore(el, $('tyD'));
  el.style.left = Math.random() * ($('tyF').clientWidth - el.offsetWidth - 8) + 4 + 'px';
  G.prev = word; G.list.push({ word, el, y: -el.offsetHeight });
}
function tick(now) {
  if (!G || G.type !== 'ty') return;
  const dt = Math.min(.1, (now - G.last) / 1000); G.last = now;
  const left = G.secs - (now - G.t0) / 1000;
  $('tyT').textContent = Math.max(0, left).toFixed(1) + '초';
  if (left <= 0) return end(false);
  if (now >= G.next || !G.list.length) { spawn(); G.next = now + G.every * 1000; }
  const line = $('tyF').clientHeight - $('tyD').offsetHeight;
  for (const w of [...G.list]) {
    w.y += dt * line / G.fall; w.el.style.transform = `translateY(${w.y}px)`;
    if (w.y + w.el.offsetHeight >= line) {
      w.el.remove(); G.list.splice(G.list.indexOf(w), 1); G.lives--; tone(140, .35, .08, 'sawtooth');
      if (w.word.startsWith(G.buf)) G.buf = '';
      const f = $('tyF'); f.className = ''; void f.offsetWidth; f.className = 'hit'; draw();
      if (G.lives <= 0) return end(false);
    }
  }
  G.raf = requestAnimationFrame(tick);
}
function typeKey(e) {
  const m = /^Key([A-Z])$/.exec(e.code);       // 한글 입력 상태여도 영어로 쳐져요
  if (m && !e.ctrlKey && !e.altKey) { if (G.buf.length < 14) G.buf += m[1].toLowerCase(); }
  else if (e.code === 'Backspace') G.buf = G.buf.slice(0, -1);
  else if (['Enter', 'NumpadEnter', 'Space'].includes(e.code)) { if (G.buf) { $('tyI').className = 'bad'; setTimeout(() => $('tyI').className = '', 200); } G.buf = ''; }
  else return;
  const w = G.list.find(x => x.word === G.buf);
  if (w) { w.el.remove(); G.list.splice(G.list.indexOf(w), 1); G.buf = ''; G.done++; tone(880, .12, .05); }
  draw();
  if (G.done >= G.need) end(true);
}

// ───── 자물쇠 따기: 맞는 각도에 가까울수록 많이 돌아가요 · 틀린 데서 억지로 돌리면 락픽이 부러져요
function lockpick(d) {
  G = { type: 'lk', id: d.id, picks: d.picks || 3, max: d.picks || 3, pad: d.pad || 6, goal: Math.random() * 150 - 75, a: 0, rot: 0, hp: 1, push: false, last: performance.now() };
  $('lk').style.display = 'block'; heads(); G.raf = requestAnimationFrame(lockTick);
}
const heads = () => $('lkH').innerHTML = Array.from({ length: G.max }, (_, i) => `<i class="${i < G.picks ? '' : 'off'}"></i>`).join('');
function lockTick(now) {
  if (!G || G.type !== 'lk') return;
  const dt = Math.min(.05, (now - G.last) / 1000); G.last = now;
  if (G.keys) G.a = Math.max(-90, Math.min(90, G.a + G.keys * 70 * dt));
  const off = Math.max(0, Math.abs(G.a - G.goal) - G.pad), lim = 90 * Math.max(.04, 1 - off / 45);
  let shake = 0;
  if (G.push) {
    G.rot = Math.min(lim, G.rot + 150 * dt);
    if (G.rot >= 89.9) { $('lkC').setAttribute('transform', 'rotate(90)'); tone(520, .1, .07); setTimeout(() => tone(780, .15, .07), 90); return end(true); }
    if (G.rot >= lim - .01) {
      shake = Math.sin(now / 12) * 2.2; G.hp -= dt / .9;
      if (G.hp <= 0) { G.picks--; G.hp = 1; G.push = false; tone(190, .25, .1, 'sawtooth'); heads(); if (G.picks <= 0) return end(false); }
    }
  } else G.rot = Math.max(0, G.rot - 260 * dt);
  $('lkC').setAttribute('transform', `rotate(${G.rot})`); $('lkP').setAttribute('transform', `rotate(${G.a + shake})`);
  G.raf = requestAnimationFrame(lockTick);
}
document.addEventListener('mousemove', e => { if (G && G.type === 'lk') G.a = Math.max(-90, Math.min(90, (e.clientX / innerWidth - .5) * 360)); });
document.addEventListener('mousedown', e => { if (G && G.type === 'lk' && e.target.tagName !== 'BUTTON') G.push = true; });
document.addEventListener('mouseup', () => { if (G) G.push = false; });
document.addEventListener('keydown', e => {
  if (!G) return;
  e.preventDefault();
  if (e.code === 'Escape') return end(false);
  if (G.type === 'ty') return typeKey(e);
  if (e.code === 'Space' && !e.repeat) G.push = true;
  if (e.code === 'KeyA' || e.code === 'ArrowLeft') G.keys = -1;
  if (e.code === 'KeyD' || e.code === 'ArrowRight') G.keys = 1;
});
document.addEventListener('keyup', e => { if (!G) return; if (e.code === 'Space') G.push = false; if (['KeyA', 'KeyD', 'ArrowLeft', 'ArrowRight'].includes(e.code)) G.keys = 0; });
$('tyX').onclick = $('lkX').onclick = () => end(false);

// ───── 금고 문: 걸쇠 풀리는 소리 → 묵직하게 돌아가는 소리
function vault(sec, vol) {
  try {
    ac = ac || new AudioContext(); const t = ac.currentTime, out = ac.createGain(); out.gain.value = vol; out.connect(ac.destination);
    const n = ac.createBuffer(1, ac.sampleRate * 2, ac.sampleRate), b = n.getChannelData(0); for (let i = 0; i < b.length; i++) b[i] = Math.random() * 2 - 1;
    const play = (at, dur, f, v, fade) => { const s = ac.createBufferSource(), l = ac.createBiquadFilter(), g = ac.createGain(); s.buffer = n; s.loop = true; l.type = 'lowpass'; l.frequency.value = f; g.gain.setValueAtTime(.0001, t + at); g.gain.linearRampToValueAtTime(v, t + at + fade); g.gain.setValueAtTime(v, t + at + dur - fade); g.gain.linearRampToValueAtTime(.0001, t + at + dur); s.connect(l).connect(g).connect(out); s.start(t + at); s.stop(t + at + dur); };
    play(0, .16, 900, .9, .01); play(.45, .16, 700, .9, .01); play(.9, sec - .9, 150, .8, .5); play(sec - .1, .4, 260, 1, .02);
  } catch (e) {}
}
window.addEventListener('message', e => {
  const d = e.data || {};
  if (d.action === 'typing') typing(d);
  else if (d.action === 'lockpick') lockpick(d);
  else if (d.action === 'gameStop') end(false);
  else if (d.action === 'vault') vault(d.seconds || 7, d.volume || .5);
});
})();
