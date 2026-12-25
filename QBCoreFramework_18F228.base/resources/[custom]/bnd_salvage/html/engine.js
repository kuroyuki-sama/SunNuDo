'use strict';
// 엔진 교체 미니게임: 분해(폐오일 → 낡은 부품 → 엔진 들어내기) · 조립(엔진 내리기 → 새 부품 → 오일). games.js 의 도구(c, mouse, clamp, chain...)를 같이 써요.
function engineSwap(d) { return d.phase === 'in' ? chain(hoist(false), fit(), pour()) : chain(drain(), strip(), hoist(true)); }
const rr = (x, y, w, h, r, f, s) => { c.beginPath(); c.roundRect(x, y, w, h, r); if (f) { c.fillStyle = f; c.fill(); } if (s) { c.strokeStyle = s; c.lineWidth = 3; c.stroke(); } };
const say = (t, x, y, px = 13, col = '#9aa3a7', w = 700) => { font(px, w); c.textAlign = 'center'; c.fillStyle = col; c.fillText(t, x, y); };

// 부품 그림 (가운데 기준) · 분해와 조립이 같이 써요
const PARTS = {
  battery: { name: '배터리', x: 92, y: 74, w: 92, h: 62 }, belt: { name: '구동벨트', x: 86, y: 206, w: 70, h: 112 },
  plug: { name: '점화플러그', x: 252, y: 66, w: 136, h: 48 }, filter: { name: '오일필터', x: 366, y: 206, w: 56, h: 76 },
};
function part(k, x, y, old) {
  c.save(); c.translate(x, y); const E = '#1b2022';
  if (k === 'battery') { rr(-44, -24, 88, 52, 6, old ? '#4c4a44' : '#2c3a44', E); rr(-34, -34, 16, 11, 2, old ? '#7a5a3a' : '#c0282e', E); rr(18, -34, 16, 11, 2, old ? '#6b5a44' : '#59646a', E); rr(-34, -10, 68, 24, 3, old ? '#6b6250' : '#ffd34d'); say('12V', 0, 8, 15, '#1b2022', 800); }
  if (k === 'belt') { c.lineWidth = 11; c.strokeStyle = old ? '#4a4038' : '#15191a'; c.beginPath(); c.arc(0, -26, 24, Math.PI, 0); c.lineTo(16, 32); c.arc(0, 32, 16, 0, Math.PI); c.closePath(); c.stroke(); c.setLineDash(old ? [3, 9] : [4, 4]); c.lineWidth = 2; c.strokeStyle = old ? '#8a7560' : '#59646a'; c.stroke(); c.setLineDash([]); }
  if (k === 'plug') for (let i = 0; i < 4; i++) { const px = -51 + i * 34; rr(px - 5, -22, 10, 20, 2, old ? '#a08d74' : '#f4f4f0', E); rr(px - 9, -4, 18, 9, 2, old ? '#6b5a44' : '#aab4b8', E); rr(px - 4, 5, 8, 14, 1, old ? '#3a2f25' : '#d9b46a', E); }
  if (k === 'filter') { rr(-24, -28, 48, 62, 8, old ? '#6e4a2c' : '#e0761f', E); rr(-18, -36, 36, 10, 3, '#59646a', E); c.fillStyle = old ? '#3a2718' : '#fff'; c.fillRect(-24, -4, 48, 12); if (!old) say('OIL', 0, 6, 11, '#e0761f', 800); }
  c.restore();
}
function bay() {   // 위에서 본 엔진룸
  rr(8, 8, 404, 284, 14, '#232a2d', '#39444a'); rr(150, 98, 180, 150, 10, '#59646a', '#2b3235');
  for (let i = 0; i < 4; i++) rr(166 + i * 38, 116, 28, 112, 6, '#6d777c', '#424c51'); say('엔진', 240, 268, 12);
}
const over2 = (k, x, y, p = PARTS[k]) => Math.abs(x - p.x) < p.w / 2 + 8 && Math.abs(y - p.y) < p.h / 2 + 8;

// ① 폐오일 빼기: 렌치로 마개를 반시계로 풀고 → 받침통을 움직여 쏟아지는 오일 받기
function drain() {
  const P = { x: 286, y: 96 }, TURN = 3 * Math.PI * 2, POUR = 8; let turn = 0, on = false, last = null, t2 = 0, got = 0, all = 0; const drops = [];
  const open = () => turn >= TURN;
  const sx = () => P.x + (Math.sin(t2 * 1.5) * 88 + Math.sin(t2 * 3.7) * 34) * Math.min(1, t2 / 1.2);
  const g = { limit: 45, round: () => open() ? '폐오일 받기' : '드레인 마개 풀기', get tip() { return '차 밑이에요. 빛나는 <b>오일 마개</b>를 누른 채 <b>반시계 방향</b>으로 돌려 풀고, <b>받침통</b>을 움직여 폐오일을 받으세요.'; },
    score: () => (open() ? 30 : turn / TURN * 30) + (all ? got / all * 70 * Math.min(1, t2 / POUR) : 0),
    down() { if (!open() && Math.hypot(mouse.x - P.x, mouse.y - P.y) < 30) { on = true; last = null; } },
    move() {
      if (!on || open()) return; const r = Math.hypot(mouse.x - P.x, mouse.y - P.y); if (r > 130) { on = false; return; } if (r < 9) { last = null; return; }
      const a = Math.atan2(mouse.y - P.y, mouse.x - P.x); if (last === null) { last = a; return; } let k = last - a; if (k > Math.PI) k -= Math.PI * 2; if (k < -Math.PI) k += Math.PI * 2; last = a; if (Math.abs(k) < 1.3) turn = Math.max(0, turn + k);
    },
    dbg: () => ({ open: open(), sx: drops.length ? drops[0].x : sx(), P }),
    tick(dt) {
      if (!mouse.on) on = false; const px = clamp(mouse.x, 60, W - 60);
      if (open()) {
        t2 += dt; if (t2 < POUR) for (let i = 0; i < 2; i++) drops.push({ x: sx() + Math.random() * 6 - 3, y: P.y + 14, v: 60 });
        for (const o of drops) { o.v += dt * 620; o.y += o.v * dt; if (!o.d && o.y > 236) { o.d = 1; all++; if (Math.abs(o.x - px) < 44) { got++; o.y = 999; } } }
        while (drops.length && drops[0].y > H + 10) drops.shift();
        if (t2 > POUR + 0.9) return true;
      }
      c.fillStyle = '#2b3235'; c.fillRect(0, 0, W, 46); rr(150, 30, 272, 54, 12, '#59646a', '#2b3235'); say('오일팬', 196, 62, 13, '#1b2022');
      if (!open()) {
        c.save(); c.translate(P.x, P.y); c.rotate(-turn); c.shadowColor = Y; c.shadowBlur = 20; c.beginPath(); for (let i = 0; i < 6; i++) c.lineTo(Math.cos(i * Math.PI / 3) * 18, Math.sin(i * Math.PI / 3) * 18); c.closePath(); c.fillStyle = '#ffe28a'; c.fill(); c.restore();
        c.beginPath(); c.arc(P.x, P.y, 27, -Math.PI / 2, -Math.PI / 2 - turn / TURN * Math.PI * 2, true); c.lineWidth = 5; c.strokeStyle = G; c.stroke();
        if (!on) { c.beginPath(); c.arc(P.x, P.y, 40, 0.5, 2.6); c.lineWidth = 3; c.strokeStyle = Y; c.stroke(); c.beginPath(); c.moveTo(P.x + 43, P.y + 9); c.lineTo(P.x + 28, P.y + 14); c.lineTo(P.x + 40, P.y + 27); c.fillStyle = Y; c.fill(); }
        const a = on ? Math.atan2(mouse.y - P.y, mouse.x - P.x) : 0.9, wx = on ? P : mouse; c.save(); c.translate(wx.x, wx.y); c.rotate(a); rr(14, -7, 96, 14, 6, '#aab4b8', '#2b3235'); c.beginPath(); c.arc(0, 0, 23, 0.5, -0.5); c.lineWidth = 8; c.strokeStyle = '#aab4b8'; c.stroke(); c.restore();
      } else { rr(P.x - 11, P.y - 14, 22, 16, 3, '#15191a'); c.fillStyle = '#1a120a'; for (const o of drops) { c.beginPath(); c.ellipse(o.x, o.y, 4, 8, 0, 0, 7); c.fill(); c.strokeStyle = '#6b4a22'; c.lineWidth = 1; c.stroke(); } }
      c.fillStyle = '#3a4246'; c.fillRect(0, 284, W, 16);
      c.beginPath(); c.moveTo(px - 52, 240); c.lineTo(px + 52, 240); c.lineTo(px + 42, 284); c.lineTo(px - 42, 284); c.closePath(); c.fillStyle = '#c0282e'; c.fill(); c.lineWidth = 3; c.strokeStyle = '#5e1114'; c.stroke(); rr(px - 47, 240, 94, 6, 2, '#1a120a');
      if (all) say(`받은 오일 ${Math.round(got / all * 100)}%`, W - 72, 72, 14, got / all > 0.8 ? G : Y);
      return false;
    } };
  return g;
}

// ② 낡은 부품 빼기: 빛나는 순서대로 끌어서 폐기통에
function strip() {
  const seq = ['battery', 'belt', 'plug', 'filter']; let i = 0, held = null, miss = 0, warn = 0, tray = [];
  const g = { limit: 40, round: () => `부품 분리 ${Math.min(i + 1, 4)}/4`, tip: '<b>빛나는 부품</b>을 잡아 오른쪽 <b>폐기통</b>으로 끌어다 놓으세요. 순서를 틀리면 감점이에요. (배터리부터!)',
    score: () => i / 4 * 100 - miss * 12 - Math.max(0, g.t - 16) * 2,
    down() { const k = seq.slice(i).find(k => over2(k, mouse.x, mouse.y)); if (!k) return; if (k !== seq[i]) { miss++; warn = 0.8; return; } held = k; },
    dbg: () => ({ next: seq[i] && PARTS[seq[i]] }),
    tick(dt) {
      if (warn > 0) warn -= dt;
      if (held && !mouse.on) { if (mouse.x > 424) { tray.push(held); i++; } held = null; }
      if (i >= 4) return true;
      bay(); rr(424, 20, 138, 262, 10, '#2f2a26', held ? Y : '#5c5148'); say('폐기통', 493, 46, 14, '#c9b9a6');
      tray.forEach((k, n) => { c.save(); c.translate(493, 96 + n * 52); c.scale(0.55, 0.55); part(k, 0, 0, true); c.restore(); });
      seq.slice(i).forEach((k, n) => { if (k === held) return; const p = PARTS[k]; c.save(); if (n === 0) { c.shadowColor = Y; c.shadowBlur = 24; } part(k, p.x, p.y, true); c.restore(); if (n === 0) rr(p.x - p.w / 2 - 6, p.y - p.h / 2 - 6, p.w + 12, p.h + 12, 8, null, Y); say(p.name, p.x, p.y + p.h / 2 + 20, 12, n ? '#8b9498' : Y); });
      if (held) part(held, mouse.x, mouse.y, true);
      if (warn > 0) say(`먼저 ${PARTS[seq[i]].name}부터 빼야 해요!`, 210, 162, 18, R, 800);
      return false;
    } };
  return g;
}

// ③ 엔진 들어내기 · 내리기: 크레인을 좌우로 옮기고, 누르고 있으면 올라가요(내려가요). 흔들리는 엔진이 벽에 닿으면 감점
function hoist(up) {
  const GAP = 82, CX = 286, HW = 58, HH = 40, TOP = 96, BOT = 232, L = 70;
  let x = up ? CX : 120, px = x, vx = 0, y = up ? BOT : TOP, a = up ? 0 : 0.18, w = 0, bump = 0, cool = 0;
  const ex = () => x + Math.sin(a) * L;
  const g = { limit: 45, round: () => up ? '엔진 들어내기' : '새 엔진 내리기', tip: up ? '마우스로 <b>크레인을 좌우로</b> 옮기고, <b>누르고 있으면</b> 엔진이 올라가요. 흔들려서 벽에 부딪히지 않게 하세요.' : '새 엔진을 <b>엔진룸 가운데</b>로 옮기고, 흔들림이 멎으면 <b>누르고 있어서</b> 천천히 내리세요. 벽에 닿으면 감점이에요.',
    score: () => { const p = up ? (BOT - y) / (BOT - TOP) : (y - TOP) / (BOT - TOP); return clamp(p, 0, 1) * 100 - bump * 12 - Math.max(0, g.t - 18) * 2; },
    dbg: () => ({ CX, a, ex: ex(), y }),
    tick(dt) {
      if (cool > 0) cool -= dt;
      const to = clamp(mouse.x, 60, W - 60), nv = clamp((to - x) * 4, -260, 260), acc = clamp((nv - vx) / Math.max(dt, 0.001), -900, 900); vx = nv; x += vx * dt; px = x;
      w += (-(9.8 * 5.2) / 5 * Math.sin(a) - acc / 260 * Math.cos(a) - w * 0.75) * dt; a = clamp(a + w * dt, -0.7, 0.7);
      if (up) { a += Math.sin(g.t * 2.1) * 0.0016; } else a += Math.sin(g.t * 1.7) * 0.0012;
      const deep = y + HH > 176; let ny = y; if (mouse.on) ny += (up ? -1 : 1) * 30 * dt;
      const off = Math.abs(ex() - CX) + HW > GAP;
      if (off && (deep || ny + HH > 176)) {   // 벽에 닿음
        if (deep) { const s = Math.sign(ex() - CX); x -= ex() - (CX + s * (GAP - HW)); w = -w * 0.4; }
        ny = deep ? ny : y; if (cool <= 0) { bump++; cool = 0.8; }
      }
      y = ny; if (up ? y <= TOP : y >= BOT) return true;
      c.fillStyle = '#2b3235'; c.fillRect(0, 0, W, 16); rr(px - 26, 10, 52, 18, 4, '#e0a51f', '#5e4510');
      c.fillStyle = '#39444a'; c.fillRect(0, 176, CX - GAP, 124); c.fillRect(CX + GAP, 176, W, 124); c.fillStyle = '#59646a'; c.fillRect(CX - GAP, 276, GAP * 2, 24); c.fillStyle = '#c0282e'; c.fillRect(CX - GAP - 6, 172, 6, 104); c.fillRect(CX + GAP, 172, 6, 104); say('엔진룸', 90, 236, 14);
      const X = ex(); c.strokeStyle = '#c4ccd0'; c.lineWidth = 3; c.beginPath(); c.moveTo(px, 28); c.lineTo(X, y - HH - 14); c.lineTo(X - 34, y - HH + 4); c.moveTo(X, y - HH - 14); c.lineTo(X + 34, y - HH + 4); c.stroke();
      c.save(); c.translate(X, y); c.rotate(-a * 0.5); if (cool > 0.4) { c.shadowColor = R; c.shadowBlur = 24; }
      rr(-HW, -HH + 8, HW * 2, HH * 2 - 16, 8, up ? '#6e5a48' : '#aab4b8', '#23282b'); rr(-HW + 10, -HH - 2, HW * 2 - 20, 16, 5, up ? '#574636' : '#c0282e', '#23282b'); for (let i = 0; i < 4; i++) rr(-HW + 14 + i * 24, -8, 16, 26, 4, up ? '#4b3d30' : '#7d878c'); c.beginPath(); c.arc(-HW + 2, 14, 13, 0, 7); c.fillStyle = '#23282b'; c.fill(); c.restore();
      if (!up && !mouse.on && Math.abs(X - CX) < 12 && Math.abs(a) < 0.05) say('지금이에요! 누르고 있으세요', CX, 60, 17, G, 800);
      if (bump) say(`부딪힘 ${bump}번`, W - 66, 60, 14, R);
      return false;
    } };
  return g;
}

// ④ 새 부품 끼우기: 알맞은 자리에 끌어다 놓기
function fit() {
  const rest = ['battery', 'belt', 'plug', 'filter'].sort(() => Math.random() - 0.5), done = {}, home = k => ({ x: 493, y: 62 + rest.indexOf(k) * 62 }); let held = null, miss = 0, warn = 0, pts = 0;
  const g = { limit: 40, round: () => `부품 조립 ${Math.min(Object.keys(done).length + 1, 4)}/4`, tip: '오른쪽 <b>새 부품</b>을 엔진룸의 <b>알맞은 자리</b>에 끌어다 놓으세요. 가운데에 정확히 맞출수록 점수가 높아요.',
    score: () => pts / 4 - miss * 12 - Math.max(0, g.t - 18) * 2,
    down() { held = rest.find(k => !done[k] && Math.abs(mouse.x - home(k).x) < 60 && Math.abs(mouse.y - home(k).y) < 30) || null; },
    dbg: () => { const k = rest.find(k => !done[k]); return k && { from: home(k), to: PARTS[k] }; },
    tick(dt) {
      if (warn > 0) warn -= dt;
      if (held && !mouse.on) {
        const at = Object.keys(PARTS).find(k => !done[k] && over2(k, mouse.x, mouse.y));
        if (at === held) { const e = Math.hypot(mouse.x - PARTS[held].x, mouse.y - PARTS[held].y); done[held] = 1; pts += clamp(100 - Math.max(0, e - 6) * 1.6, 40, 100); } else if (at) { miss++; warn = 0.8; }
        held = null;
      }
      if (Object.keys(done).length >= 4) return true;
      bay(); rr(424, 20, 138, 262, 10, '#1d2a24', '#2f6b4a'); say('새 부품', 493, 38, 12, G);
      for (const k in PARTS) { const p = PARTS[k]; if (done[k]) part(k, p.x, p.y, false); else { c.setLineDash([7, 6]); rr(p.x - p.w / 2, p.y - p.h / 2, p.w, p.h, 8, 'rgba(255,211,77,.07)', held ? Y : '#6d777c'); c.setLineDash([]); } }
      rest.forEach(k => { if (done[k] || k === held) return; const h = home(k); c.save(); c.translate(h.x, h.y); c.scale(k === 'belt' ? 0.42 : 0.6, k === 'belt' ? 0.42 : 0.6); part(k, 0, 0, false); c.restore(); });
      if (held) { part(held, mouse.x, mouse.y, false); say(PARTS[held].name, mouse.x, mouse.y - PARTS[held].h / 2 - 12, 13, '#fff'); }
      if (warn > 0) say('그 자리가 아니에요!', 210, 162, 18, R, 800);
      return false;
    } };
  return g;
}

// ⑤ 엔진오일 붓기: 누르고 있으면 부어져요. 게이지는 조금 늦게 따라 올라와요
function pour() {
  const LO = 0.62 + Math.random() * 0.12, HI = LO + 0.13; let poured = 0, level = 0, flow = 0, idle = 0;
  const g = { limit: 35, round: () => '오일 붓기', tip: '<b>누르고 있으면</b> 새 오일이 부어져요. 게이지는 <b>조금 늦게</b> 올라오니 <b>MIN 과 MAX 사이</b>에 맞춰 멈추세요. 한번 넘치면 못 빼요.',
    score: () => { const m = (LO + HI) / 2, e = Math.abs(level - m), half = (HI - LO) / 2; return e <= half ? 100 - e / half * 15 : clamp(80 - (e - half) * 420, 0, 80); },
    dbg: () => ({ LO, HI, poured, level }),
    tick(dt) {
      flow = clamp(flow + (mouse.on ? 1.6 : -3.2) * dt, 0, 1); poured = Math.min(1.05, poured + flow * dt * 0.2); level += (poured - level) * Math.min(1, dt * 1.5);
      idle = flow === 0 && !mouse.on && poured - level < 0.004 ? idle + dt : 0; if (idle > 1.1 && level >= LO) return true;
      rr(60, 176, 250, 104, 12, '#59646a', '#2b3235'); rr(150, 154, 60, 26, 5, '#3a4246', '#2b3235'); c.fillStyle = '#15191a'; c.beginPath(); c.ellipse(180, 156, 24, 7, 0, 0, 7); c.fill(); say('엔진', 185, 236, 15, '#23282b');
      if (flow > 0) { c.strokeStyle = '#d99a1c'; c.lineWidth = 3 + flow * 9; c.beginPath(); c.moveTo(196, 74); c.quadraticCurveTo(182, 92, 180, 156); c.stroke(); }
      c.save(); c.translate(256, 60); c.rotate(-0.35 - flow * 0.5); rr(-34, -34, 92, 66, 10, '#c0282e', '#5e1114'); rr(-58, -20, 28, 18, 4, '#c0282e', '#5e1114'); rr(-10, -14, 56, 30, 4, '#ffd34d'); say('OIL', 18, 8, 17, '#1b2022', 800); c.restore();
      const gx = 420, gy = 30, gh = 240, yy = v => gy + gh * (1 - v); rr(gx, gy, 46, gh, 8, '#1b2022', '#59646a'); c.fillStyle = 'rgba(61,220,132,.28)'; c.fillRect(gx + 2, yy(HI), 42, yy(LO) - yy(HI));
      c.fillStyle = level > HI ? R : '#d99a1c'; c.fillRect(gx + 9, yy(Math.min(1, level)), 28, gh * Math.min(1, level) - 2);
      for (const [v, t] of [[HI, 'MAX'], [LO, 'MIN']]) { c.fillStyle = '#fff'; c.fillRect(gx - 5, yy(v) - 1, 56, 2); say(t, gx + 74, yy(v) + 5, 14, '#fff'); }
      if (level > HI) say('너무 많이 부었어요!', 250, 128, 17, R, 800); else if (poured > 0.05 && flow === 0 && level < LO && poured - level < 0.02) say('조금 더 부어 주세요', 330, 128, 15, Y);
      return false;
    } };
  return g;
}
