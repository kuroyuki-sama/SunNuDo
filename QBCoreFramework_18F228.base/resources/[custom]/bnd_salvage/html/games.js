'use strict';
// 폐차 수리 화면: 진행표 + 미니게임 6종. 게임마다 0~100점을 돌려줘요.
const $ = id => document.getElementById(id);
const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const post = (n, d) => fetch(`https://${typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'bnd_salvage'}/${n}`, { method: 'POST', body: JSON.stringify(d || {}) }).catch(() => null);
const cv = $('cv'), c = cv.getContext('2d'), W = cv.width, H = cv.height;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const G = '#3ddc84', Y = '#ffd34d', R = '#ff6b6b', DIM = '#2a3032';
const font = (px, w = 800) => { c.font = `${w} ${px}px Pretendard, 'Malgun Gothic', sans-serif`; };

let endAt = 0;
let cur = null;      // 지금 게임 { id, tick, down, up, move, press, score, limit, start }
const mouse = { x: W / 2, y: H / 2, on: false };
const page = { x: 0, y: 0 };   // 화면 전체 기준 커서

// ───────── 엔진 수리: 바늘이 초록 칸에 올 때 [SPACE] ─────────
function timing() {
  const N = 5, pts = [];
  let pos = 0, dir = 1, zone, flash = 0, last = 0;
  const next = () => { zone = 0.15 + Math.random() * 0.7; };
  next();
  const g = { limit: 25, tip: '바늘이 <b>초록 칸 한가운데</b>에 올 때 <b>SPACE</b> 를 누르세요.', round: () => `볼트 ${Math.min(pts.length + 1, N)}/${N}`,
    score: () => pts.reduce((a, b) => a + b, 0) / N,
    press(k) {
      if (k !== ' ' || flash > 0) return;
      const d = Math.abs(pos - zone);
      last = d < 0.015 ? 100 : d < 0.06 ? Math.round(100 - (d - 0.015) / 0.045 * 40) : d < 0.12 ? 25 : 0;
      pts.push(last); flash = 0.45;
    },
    tick(dt) {
      if (flash > 0) { flash -= dt; if (flash <= 0) { if (pts.length >= N) return true; next(); } }
      else { pos += dir * dt * (0.62 + pts.length * 0.13); if (pos > 1) { pos = 1; dir = -1; } if (pos < 0) { pos = 0; dir = 1; } }
      const x0 = 46, w = W - 92, y = 150;
      c.fillStyle = DIM; c.fillRect(x0, y - 22, w, 44);
      c.fillStyle = 'rgba(61,220,132,.35)'; c.fillRect(x0 + (zone - 0.06) * w, y - 22, 0.12 * w, 44);
      c.fillStyle = G; c.fillRect(x0 + (zone - 0.015) * w, y - 22, 0.03 * w, 44);
      c.fillStyle = '#fff'; c.fillRect(x0 + pos * w - 2, y - 34, 4, 68);
      for (let i = 0; i < N; i++) bolt(W / 2 + (i - 2) * 58, 236, pts[i]);
      if (flash > 0) label(last);
    } };
  return g;
}
function bolt(x, y, pt) {
  c.beginPath(); for (let i = 0; i < 6; i++) { const a = i * Math.PI / 3; c.lineTo(x + Math.cos(a) * 16, y + Math.sin(a) * 16); } c.closePath();
  c.fillStyle = pt === undefined ? '#3a4245' : pt >= 80 ? G : pt >= 40 ? Y : R; c.fill();
  c.beginPath(); c.arc(x, y, 7, 0, 7); c.fillStyle = '#111516'; c.fill();
}
function label(pt) {
  font(26); c.textAlign = 'center'; c.fillStyle = pt >= 80 ? G : pt >= 40 ? Y : R;
  c.fillText(pt >= 95 ? '완벽!' : pt >= 60 ? '좋아요' : pt > 0 ? '아쉬워요' : '빗나감', W / 2, 78);
}

// ───────── 엔진 교체: 나오는 키를 순서대로 ─────────
function keys() {
  const N = 12, K = ['W', 'A', 'S', 'D'], seq = Array.from({ length: N }, () => K[Math.floor(Math.random() * 4)]), pts = [];
  let t = 0;
  const lim = () => 1.5 - pts.length * 0.055;
  return { limit: 30, tip: '표시된 키 <b>W A S D</b> 를 순서대로 빠르게 누르세요. 틀리면 그 칸은 0점이에요.', round: () => `배선 ${Math.min(pts.length + 1, N)}/${N}`,
    score: () => pts.reduce((a, b) => a + b, 0) / N,
    press(k) {
      k = { 'ㅈ': 'W', 'ㅁ': 'A', 'ㄴ': 'S', 'ㅇ': 'D' }[k] || k.toUpperCase();
      if (!K.includes(k) || pts.length >= N) return;
      pts.push(k === seq[pts.length] ? (t < lim() * 0.6 ? 100 : 80) : 0); t = 0;
    },
    tick(dt) {
      if (pts.length >= N) return true;
      t += dt; if (t > lim()) { pts.push(0); t = 0; }
      for (let i = 0; i < N; i++) {
        const x = 61 + (i % 6) * 90, y = 90 + Math.floor(i / 6) * 100, now = i === pts.length;
        c.fillStyle = pts[i] === undefined ? (now ? '#fff' : DIM) : pts[i] ? 'rgba(61,220,132,.8)' : 'rgba(255,107,107,.8)';
        c.fillRect(x - 30, y - 30, 60, 60);
        font(26); c.textAlign = 'center'; c.fillStyle = now ? '#111516' : pts[i] === undefined ? '#8b9498' : '#111516'; c.fillText(seq[i], x, y + 9);
        if (now) { c.fillStyle = Y; c.fillRect(x - 30, y + 34, 60 * clamp(1 - t / lim(), 0, 1), 5); }
      }
    } };
}

// ───────── 타이어 교체: 바퀴를 크게 보면서 빛나는 나사를 순서대로 꾹 누르기 (뺄 때 1→5 · 끼울 때 5→1) ─────────
const bv = $('bv'), b = bv.getContext('2d');
function bolts(d) {
  const N = 5, STAR = [0, 2, 4, 1, 3], HOLD = 0.85, R0 = () => Math.max(22, innerHeight * 0.026);
  const seq = d.mount ? [5, 4, 3, 2, 1] : [1, 2, 3, 4, 5];
  let done = 0, held = 0, miss = 0, shake = 0, flash = -1, fly = [];
  const pt = no => {   // 나사 번호 → 화면 자리
    const i = STAR[no - 1];
    if (d.pts) return { x: d.pts[i].x * innerWidth, y: d.pts[i].y * innerHeight };
    const a = -Math.PI / 2 + i * Math.PI * 2 / N; return { x: innerWidth / 2 + Math.cos(a) * innerHeight * 0.12, y: innerHeight / 2 + Math.sin(a) * innerHeight * 0.12 };
  };
  const over = no => { const p = pt(no); return Math.hypot(page.x - p.x, page.y - p.y) < R0() * 1.35; };
  const hex = (x, y, r, rot) => { b.beginPath(); for (let i = 0; i < 6; i++) { const a = rot + i * Math.PI / 3; b.lineTo(x + Math.cos(a) * r, y + Math.sin(a) * r); } b.closePath(); };
  const g = { full: true, limit: 45, round: () => `나사 ${Math.min(done + 1, N)}/${N}`,
    tip: d.mount ? '새 타이어를 끼웠어요. <b>빛나는 나사</b>를 <b>5번부터 거꾸로</b> 꾹 눌러 조이세요.' : '<b>빛나는 나사</b>에 커서를 올리고 <b>왼쪽 마우스를 꾹</b> 눌러 순서대로 푸세요.',
    score: () => done / N * 100 - miss * 10 - Math.max(0, g.t - 10) * 3,
    down() { for (const no of seq.slice(done + 1)) if (over(no)) { miss++; shake = 0.4; flash = no; return; } },
    tick(dt) {
      if (shake > 0) shake -= dt; else flash = -1;
      const now = seq[done], on = mouse.on && over(now) && shake <= 0;
      held = on ? held + dt : Math.max(0, held - dt * 2.5);
      if (held >= HOLD) { if (!d.mount) fly.push({ ...pt(now), v: 0 }); done++; held = 0; }
      b.clearRect(0, 0, bv.width, bv.height);
      const r = R0();
      for (const no of [1, 2, 3, 4, 5]) {
        const k = seq.indexOf(no), p = pt(no), cur1 = k === done, there = d.mount ? k < done || (cur1 && held > 0) : k >= done;
        const x = p.x + (no === flash ? Math.sin(shake * 60) * 5 : 0), rot = cur1 ? (d.mount ? 1 : -1) * held * 7 : 0;
        if (cur1) { b.save(); b.shadowColor = '#ffd34d'; b.shadowBlur = 26 + Math.sin(g.t * 6) * 9; }
        hex(x, p.y, r, rot); b.fillStyle = there ? (no === flash ? '#ff6b6b' : cur1 ? '#ffe28a' : d.mount ? '#3ddc84' : '#aab4b8') : 'rgba(10,12,13,.55)'; b.fill();
        b.lineWidth = 2.5; b.strokeStyle = cur1 ? Y : 'rgba(255,255,255,.55)'; b.stroke(); if (cur1) b.restore();
        b.font = `800 ${Math.round(r * 0.95)}px 'Malgun Gothic', sans-serif`; b.textAlign = 'center'; b.textBaseline = 'middle'; b.fillStyle = there ? '#15191a' : '#fff'; b.fillText(no, x, p.y + 1);
        if (cur1 && held > 0) { b.beginPath(); b.arc(x, p.y, r * 1.55, -Math.PI / 2, -Math.PI / 2 + held / HOLD * Math.PI * 2); b.lineWidth = 6; b.strokeStyle = G; b.stroke(); }
      }
      fly = fly.filter(f => f.y < innerHeight + 40);
      for (const f of fly) { f.v += dt * 1500; f.y += f.v * dt; hex(f.x, f.y, r * 0.8, f.v / 200); b.fillStyle = '#aab4b8'; b.fill(); }
      return done >= N;
    } };
  return g;
}

// ───────── 문 · 유리: 흔들리는 판을 틀에 맞추고 클릭 ─────────
function align(glass) {
  const N = 3, pts = [];
  let t = Math.random() * 9, wait = 0, fx, fy, last = 0, hit = null;
  const next = () => { fx = 170 + Math.random() * 230; fy = 120 + Math.random() * 60; hit = null; };
  next();
  const shape = (x, y) => {
    c.beginPath();
    if (glass) { c.moveTo(x - 62, y + 36); c.lineTo(x - 26, y - 36); c.lineTo(x + 62, y - 36); c.lineTo(x + 62, y + 36); }
    else { c.moveTo(x - 62, y + 74); c.lineTo(x - 66, y - 6); c.lineTo(x - 26, y - 72); c.lineTo(x + 58, y - 72); c.lineTo(x + 62, y + 74); }
    c.closePath();
  };
  const now = () => ({ x: mouse.x + Math.sin(t * 2.3) * (16 + pts.length * 7), y: mouse.y + Math.cos(t * 1.7) * (11 + pts.length * 5) });
  return { limit: 24, tip: `${glass ? '유리' : '문'}가 계속 흔들려요. <b>점선 틀</b>에 딱 맞을 때 <b>클릭</b>하세요.`.replace('문가', '문이'), round: () => `맞추기 ${Math.min(pts.length + 1, N)}/${N}`,
    score: () => pts.reduce((a, b) => a + b, 0) / N,
    down() {
      if (wait > 0) return;
      hit = now(); const d = Math.hypot(hit.x - fx, hit.y - fy);
      last = Math.round(d < 5 ? 100 : clamp(100 - (d - 5) * 2.2, 0, 100)); pts.push(last); wait = 0.6;
    },
    tick(dt) {
      t += dt;
      if (wait > 0) { wait -= dt; if (wait <= 0) { if (pts.length >= N) return true; next(); } }
      const m = hit || now();
      shape(fx, fy); c.setLineDash([8, 6]); c.lineWidth = 3; c.strokeStyle = Y; c.stroke(); c.setLineDash([]);
      shape(m.x, m.y); c.fillStyle = glass ? 'rgba(140,205,235,.45)' : 'rgba(120,135,142,.75)'; c.fill(); c.lineWidth = 2; c.strokeStyle = '#dfe6e8'; c.stroke();
      if (!glass) { c.fillStyle = '#dfe6e8'; c.fillRect(m.x + 30, m.y + 4, 20, 5); }
      if (wait > 0) label(last);
    } };
}

// ───────── 녹 제거 · 도색: 차 모양 위를 문질러서 채우기 ─────────
function carPath(x) {
  x.beginPath(); x.moveTo(40, 208); x.lineTo(44, 160); x.quadraticCurveTo(50, 146, 80, 142); x.lineTo(160, 130); x.lineTo(224, 78);
  x.quadraticCurveTo(234, 70, 250, 70); x.lineTo(372, 70); x.quadraticCurveTo(388, 70, 398, 80); x.lineTo(446, 130); x.lineTo(512, 142); x.quadraticCurveTo(530, 146, 532, 164); x.lineTo(534, 208); x.closePath();
}
const mk = () => { const k = document.createElement('canvas'); k.width = W; k.height = H; return k; };
function rub(kind, color) {
  const paint = kind === 'paint', layer = mk(), L = layer.getContext('2d', { willReadFrequently: true }), mask = mk(), M = mask.getContext('2d');
  carPath(M); M.fill();
  const inside = M.getImageData(0, 0, W, H).data;
  if (!paint) {   // 녹 얼룩
    L.save(); carPath(L); L.clip(); L.fillStyle = '#7a3d17'; L.fillRect(0, 0, W, H);
    for (let i = 0; i < 420; i++) { L.fillStyle = ['#a0541f', '#5c2b0e', '#b96a2c', '#8a4518'][i % 4]; L.beginPath(); L.arc(Math.random() * W, 60 + Math.random() * 160, 3 + Math.random() * 11, 0, 7); L.fill(); }
    L.restore();
  }
  const size = paint ? 24 : 21, limit = paint ? 15 : 14;
  let last = null, sc = 0, acc = 1, out = 0;
  const measure = () => {
    const d = L.getImageData(0, 0, W, H).data; let all = 0, ok = 0, over = 0;
    for (let y = 2; y < H; y += 4) for (let x = 2; x < W; x += 4) {
      const i = (y * W + x) * 4 + 3, a = d[i] > 110;
      if (inside[i] > 128) { all++; if (a === paint) ok++; } else if (paint && a) over++;
    }
    out = over / all; const cover = ok / all;
    return clamp((cover * 100 / 0.97) - Math.max(0, out - 0.4) * 90, 0, 100);
  };
  const stroke = () => {
    if (!mouse.on) { last = null; return; }
    L.globalCompositeOperation = paint ? 'source-over' : 'destination-out';
    L.lineCap = 'round'; L.lineWidth = size * 2; L.strokeStyle = paint ? color.hex : '#000';
    L.beginPath(); const p = last || mouse; L.moveTo(p.x, p.y); L.lineTo(mouse.x + 0.01, mouse.y); L.stroke(); last = { x: mouse.x, y: mouse.y };
  };
  return { limit, tip: paint ? `의뢰 색은 <b>${esc(color.name)}</b>! 마우스를 누른 채 차를 빈틈없이 칠하세요. 차 밖에 많이 튀면 감점이에요.` : '마우스를 누른 채 문질러서 <b>녹을 모두</b> 벗겨 내세요.',
    round: () => paint ? '스프레이' : '사포질', live: true, score: () => measure(), move: stroke, down: stroke,
    tick(dt) {
      stroke(); acc += dt; if (acc > 0.25) { acc = 0; sc = measure(); if (sc >= 100) return true; }
      c.save(); carPath(c); c.fillStyle = paint ? '#7d868a' : '#b9c2c6'; c.fill(); c.restore();
      c.drawImage(layer, 0, 0);
      c.fillStyle = 'rgba(15,20,22,.82)'; c.beginPath(); c.moveTo(186, 128); c.lineTo(238, 84); c.lineTo(296, 84); c.lineTo(296, 128); c.closePath(); c.fill();
      c.beginPath(); c.moveTo(308, 128); c.lineTo(308, 84); c.lineTo(374, 84); c.lineTo(418, 128); c.closePath(); c.fill();
      for (const x of [134, 440]) { c.beginPath(); c.arc(x, 208, 36, 0, 7); c.fillStyle = '#0c0f10'; c.fill(); c.beginPath(); c.arc(x, 208, 18, 0, 7); c.fillStyle = '#59646a'; c.fill(); }
      c.beginPath(); c.arc(mouse.x, mouse.y, size, 0, 7); c.lineWidth = 2; c.strokeStyle = mouse.on ? G : '#fff'; c.stroke();
      return false;
    }, now: () => Math.round(sc) };
}

const MAKE = { engine_fix: timing, engine_swap: keys, tire: bolts, door_attach: () => align(false), door_swap: () => align(false), glass: () => align(true), rust: () => rub('rust'), paint: d => rub('paint', d.color || { name: '빨강', hex: '#c00e1a' }) };

function startGame(d) {
  cur = (MAKE[d.kind] || timing)(d); cur.id = d.id; cur.t = 0; cur.ready = 1.2; cur.over = false;
  mouse.on = false; mouse.x = W / 2; mouse.y = H - 40;
  $('gs').textContent = $('bs').textContent = '';
  if (cur.full) { cur.ready = 0.5; bv.width = innerWidth; bv.height = innerHeight; $('bt').textContent = d.label; $('bi').innerHTML = cur.tip; $('b').style.display = 'block'; }
  else { $('gt').textContent = d.label; $('tip').innerHTML = cur.tip; $('g').style.display = 'block'; }
}
function endGame(full) {
  if (!cur || cur.over) return;
  cur.over = true; cur.full100 = full === true; cur.final = Math.round(clamp(cur.score(), 0, 100)); cur.t = 0;
  $('gs').textContent = $('bs').textContent = cur.final + '점';
  if (cur.full) b.clearRect(0, 0, bv.width, bv.height);
}
function closeGame(send) {
  const g = cur; cur = null; $('g').style.display = $('b').style.display = 'none';
  if (g && send) post('done', { id: g.id, score: g.final, full: g.full100 });
}

let prev = performance.now();
function frame(now) {
  const dt = Math.min(0.05, (now - prev) / 1000); prev = now;
  if (cur) {
    c.clearRect(0, 0, W, H);
    if (cur.over) {
      cur.t += dt; font(54); c.textAlign = 'center'; c.fillStyle = cur.final >= 80 ? G : cur.final >= 50 ? Y : R; c.fillText(cur.final + '점', W / 2, 160);
      font(17, 600); c.fillStyle = '#9aa3a7'; c.fillText(cur.final >= 90 ? '새 차 같아요!' : cur.final >= 60 ? '이 정도면 괜찮아요.' : '다음엔 더 꼼꼼하게!', W / 2, 200);
      if (cur.t > 1.6) closeGame(true);
    } else if (cur.ready > 0) {
      cur.ready -= dt; font(30); c.textAlign = 'center'; c.fillStyle = '#fff'; c.fillText('준비...', W / 2, 160);
    } else {
      cur.t += dt;
      const done = cur.tick(dt);
      $('gr').textContent = $('br').textContent = cur.round(); if (cur.now) $('gs').textContent = cur.now() + '점';
      $('tb').style.width = $('bb').style.width = clamp(100 - cur.t / cur.limit * 100, 0, 100) + '%';
      if (done || cur.t >= cur.limit) endGame(done === true);
    }
  }
  requestAnimationFrame(frame);
}
requestAnimationFrame(frame);

const playing = () => cur && !cur.over && cur.ready <= 0;
const at = e => { page.x = e.clientX; page.y = e.clientY; const r = cv.getBoundingClientRect(); mouse.x = (e.clientX - r.left) * W / r.width; mouse.y = (e.clientY - r.top) * H / r.height; };
addEventListener('mousemove', e => { at(e); if (playing() && cur.move) cur.move(); });
addEventListener('mousedown', e => { if (e.button !== 0) return; at(e); mouse.on = true; if (playing() && cur.down) cur.down(); });
addEventListener('mouseup', () => { mouse.on = false; });
addEventListener('keydown', e => {
  if (!cur) return; e.preventDefault(); if (e.repeat) return;
  if (e.key === 'Escape') { if (!cur.over) endGame(); return; }
  // 한글 입력 상태여도 되게 e.code 를 먼저 봐요
  const k = e.code === 'Space' ? ' ' : /^Key[A-Z]$/.test(e.code) ? e.code.slice(3) : e.key;
  if (playing() && cur.press) cur.press(k);
});
addEventListener('keyup', e => { if (playing() && cur.up) cur.up(e.code === 'Space' ? ' ' : e.key); });

addEventListener('message', e => {
  const d = e.data || {};
  if (d.action === 'hide') { $('p').style.display = 'none'; endAt = 0; }
  else if (d.action === 'panel') {
    $('p').style.display = 'block'; $('pt').textContent = d.title; $('pg').textContent = d.progress; $('pn').textContent = d.name;
    $('list').innerHTML = d.steps.map(s => `<div class="row ${s.done ? 'done' : ''} ${s.now ? 'now' : ''}"><span class="bx"></span>${esc(s.label)}${s.sub ? `<i>${esc(s.sub)}</i>` : ''}</div>`).join('');
    endAt = Date.now() + d.left * 1000;
  } else if (d.action === 'game') startGame(d);
  else if (d.action === 'stopGame') closeGame(false);
});
setInterval(() => {
  if (!endAt) return;
  const s = Math.max(0, Math.floor((endAt - Date.now()) / 1000));
  $('tm').textContent = `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`; $('tm').className = s < 120 ? 'late' : '';
}, 500);
