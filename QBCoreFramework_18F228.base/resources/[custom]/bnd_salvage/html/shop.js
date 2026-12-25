'use strict';
// 차량 부품 상점 팝업창: 부품 고르기 → 장바구니 → 결제 · 폐타이어 팔기
(() => {
  let S = null, cart = {}, cat = '전체', busy = false, timer = 0;
  const el = $('shop'), won = n => Number(n).toLocaleString('ko-KR') + '원', img = f => `nui://qb-inventory/html/images/${f}`;
  const ask = (act, list) => fetch(`https://${typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'bnd_salvage'}/shopAct`, { method: 'POST', body: JSON.stringify({ act, cart: list }) }).then(r => r.json()).catch(() => ({ ok: false, msg: '연결이 끊겼어요.' }));
  const have = i => S.status.have[i] || 0;
  const tires = () => have(S.old) + have(S.used) + have(S.new);
  const room = it => Math.max(0, (it.tire ? S.maxTires - tires() : it.max - have(it.item)) - (cart[it.item] || 0));
  const left = it => Math.max(0, it.need - (cart[it.item] || 0));
  const total = () => S.list.reduce((a, it) => a + it.price * (cart[it.item] || 0), 0);

  function draw() {
    const cats = ['전체', ...new Set(S.list.map(i => i.cat))], need = S.list.filter(i => i.need > 0), sum = total(), lines = S.list.filter(i => cart[i.item]);
    const keep = el.querySelector('.sg'), top = keep ? keep.scrollTop : 0;
    el.innerHTML = `<div class="sw"><div class="st"><h1>${esc(S.name)}</h1><div class="mn"><span>현금 <b>${won(S.status.cash)}</b></span><span>은행 <b>${won(S.status.bank)}</b></span></div><button class="x" data-a="close">✕</button></div>
      <div class="sb"><div class="sl"><div class="tabs">${cats.map(k => `<button data-a="cat" data-k="${esc(k)}" class="${k === cat ? 'on' : ''}">${esc(k)}</button>`).join('')}${need.length ? '<button class="nd" data-a="need">의뢰에 필요한 것 담기</button>' : ''}</div>
        <div class="sg">${S.list.filter(i => cat === '전체' || i.cat === cat).map(i => `<div class="cd ${i.need > 0 ? 'need' : ''}">${i.need > 0 ? `<em>의뢰에 ${i.need}개 필요</em>` : ''}<img src="${img(esc(i.image))}"><b>${esc(i.label)}</b><small>${esc(i.desc)}</small><small>${i.kg}kg · 가진 것 ${have(i.item)}개</small>
          <div class="pr"><span>${won(i.price)}</span><button data-a="add" data-k="${esc(i.item)}" ${room(i) ? '' : 'disabled'}>${room(i) ? '담기' : '가득'}</button></div></div>`).join('')}</div></div>
      <div class="sr"><h2>장바구니</h2><div class="ct">${lines.length ? lines.map(i => `<div class="ln"><div><b>${esc(i.label)}</b><small>${won(i.price * cart[i.item])}</small></div><button data-a="sub" data-k="${esc(i.item)}">−</button><i>${cart[i.item]}</i><button data-a="add" data-k="${esc(i.item)}" ${room(i) ? '' : 'disabled'}>+</button></div>`).join('') : '<p>왼쪽에서 부품을 담아 주세요.</p>'}</div>
        <div class="tt"><span>합계</span><b>${won(sum)}</b></div><button class="pay" data-a="pay" ${sum && !busy ? '' : 'disabled'}>${sum > S.status.cash && sum > S.status.bank ? '돈이 모자라요' : sum ? (S.status.cash >= sum ? '현금으로 결제' : '은행으로 결제') : '결제'}</button>
        <h2 class="s2">팔기</h2><div class="ln"><img src="${img(esc(S.sell.image))}"><div><b>${esc(S.sell.label)}</b><small>가진 것 ${have(S.old)}개</small></div><button class="sell" data-a="sell" ${have(S.old) && !busy ? '' : 'disabled'}>+${won(S.sell.price)}</button></div></div></div><div class="ms" id="sm"></div></div>`;
    const now = el.querySelector('.sg'); if (now) now.scrollTop = top;
  }
  function msg(t, ok) { const m = $('sm'); m.textContent = t || ''; m.className = 'ms ' + (t ? 'on ' : '') + (ok ? 'ok' : ''); clearTimeout(timer); timer = setTimeout(() => { const x = $('sm'); if (x) x.className = 'ms'; }, 3500); }
  async function act(a, list) {
    if (busy) return; busy = true; draw(); const before = { ...S.status.have }, r = await ask(a, list); busy = false; if (!S) return;
    if (r.have) { S.status = r; if (r.ok && a === 'buy') { S.list.forEach(i => { i.need = Math.max(0, i.need - Math.max(0, have(i.item) - (before[i.item] || 0))); }); cart = {}; } }
    draw(); msg(r.msg, r.ok);
  }
  const close = () => { if (!S) return; S = null; el.style.display = 'none'; post('shopClose'); };
  el.addEventListener('click', e => {
    const b = e.target.closest('[data-a]'); if (!b || !S || b.disabled) return; const k = b.dataset.k, it = S.list.find(i => i.item === k);
    if (b.dataset.a === 'close') return close();
    if (b.dataset.a === 'cat') cat = k;
    if (b.dataset.a === 'add' && room(it)) cart[k] = (cart[k] || 0) + 1;
    if (b.dataset.a === 'sub') { cart[k]--; if (cart[k] <= 0) delete cart[k]; }
    if (b.dataset.a === 'need') { let full = false; S.list.forEach(i => { const n = Math.min(left(i), room(i)); if (n < left(i)) full = true; if (n) cart[i.item] = (cart[i.item] || 0) + n; }); draw(); return full && msg('한 번에 들 수 있는 만큼만 담았어요.', false); }
    if (b.dataset.a === 'pay') return act('buy', S.list.filter(i => cart[i.item]).map(i => ({ item: i.item, n: cart[i.item] })));
    if (b.dataset.a === 'sell') return act('sell');
    draw();
  });
  addEventListener('keydown', e => { if (S && e.key === 'Escape') close(); });
  addEventListener('message', e => { const d = e.data || {}; if (d.action === 'shop') { S = d; cart = {}; cat = '전체'; busy = false; el.style.display = 'flex'; draw(); } else if (d.action === 'shopClose') { S = null; el.style.display = 'none'; } });
})();
