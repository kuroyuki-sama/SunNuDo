// 기사 본문 꾸미기 (방송국 MDT · 기사 작성)
//   글씨 크기 · 굵게 · 기울임 · 밑줄 · 취소선 · 색 · 정렬 · 목록 · 서식 지우기
//   저장할 때는 서버(bnd_press)가 받아 주는 태그만 남겨요: b i u s p div ul ol li br span(style)
const RT_SIZES = [['작게', 12], ['보통', 14], ['크게', 18], ['아주 크게', 24], ['제목', 30]];
const RT_COLORS = ['#e7eaec', '#ff5c5c', '#ffb347', '#ffe066', '#3ddc84', '#4f86ff', '#c58bff', '#9fa6ab'];

function rtToolbar() {
  return `<div class="rt-bar" id="rtBar">
    <select class="rt-size" id="rtSize" title="글씨 크기"><option value="">크기</option>${RT_SIZES.map(([l, px]) => `<option value="${px}">${l} (${px})</option>`).join('')}</select>
    <button data-rt="bold" title="굵게"><b>B</b></button>
    <button data-rt="italic" title="기울임"><i>I</i></button>
    <button data-rt="underline" title="밑줄"><u>U</u></button>
    <button data-rt="strikeThrough" title="취소선"><s>S</s></button>
    <span class="rt-sep"></span>
    <span class="rt-colors">${RT_COLORS.map(c => `<i data-color="${c}" style="background:${c}" title="글씨 색"></i>`).join('')}</span>
    <span class="rt-sep"></span>
    <button data-rt="justifyLeft" title="왼쪽 정렬">⯇</button>
    <button data-rt="justifyCenter" title="가운데 정렬">☰</button>
    <button data-rt="justifyRight" title="오른쪽 정렬">⯈</button>
    <button data-rt="insertUnorderedList" title="목록">•</button>
    <button data-rt="removeFormat" title="서식 지우기">⌫</button>
  </div>`;
}

// 편집 칸에 툴바 연결
function rtBind(box, onChange) {
  const bar = $('#rtBar');
  // 크기 고르기(선택 상자) 등으로 선택이 풀려도 마지막 선택을 기억했다가 되살려요
  let saved = null;
  const save = () => { const sel = window.getSelection(); if (sel.rangeCount && box.contains(sel.anchorNode)) saved = sel.getRangeAt(0).cloneRange(); };
  document.addEventListener('selectionchange', save);
  const keep = () => {
    box.focus();
    if (saved) { const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(saved); }
  };
  try { document.execCommand('styleWithCSS', false, true); } catch (e) {}
  $$('[data-rt]', bar).forEach(b => {
    b.onmousedown = e => e.preventDefault();   // 선택이 풀리지 않게
    b.onclick = () => { keep(); document.execCommand(b.dataset.rt, false, null); onChange && onChange(); };
  });
  $$('[data-color]', bar).forEach(c => {
    c.onmousedown = e => e.preventDefault();
    c.onclick = () => { keep(); document.execCommand('foreColor', false, c.dataset.color); onChange && onChange(); };
  });
  const sz = $('#rtSize');
  sz.onmousedown = () => save();
  sz.onchange = () => {
    const px = +sz.value; sz.value = '';
    if (!px) return;
    keep();
    // fontSize 7 로 감싼 뒤 → span font-size:Npx 로 바꿔요
    try { document.execCommand('styleWithCSS', false, false); } catch (e) {}
    document.execCommand('fontSize', false, '7');
    try { document.execCommand('styleWithCSS', false, true); } catch (e) {}
    const made = [];
    box.querySelectorAll('font[size="7"]').forEach(f => { const s = document.createElement('span'); s.style.fontSize = px + 'px'; while (f.firstChild) s.appendChild(f.firstChild); f.replaceWith(s); made.push(s); });
    if (made.length) {   // 바꾼 글자를 다시 선택해 둬요 (이어서 굵게 · 색 등)
      const r = document.createRange(); r.setStartBefore(made[0]); r.setEndAfter(made[made.length - 1]);
      const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(r); saved = r.cloneRange();
    }
    box.querySelectorAll('span').forEach(s => { if (s.style.fontSize === 'xxx-large' || s.style.fontSize === '-webkit-xxx-large') s.style.fontSize = px + 'px'; });
    onChange && onChange();
  };
  // 붙여넣기는 글자만
  box.addEventListener('paste', e => { e.preventDefault(); const t = (e.clipboardData || window.clipboardData).getData('text/plain'); document.execCommand('insertText', false, t); });
}

// rgb(1,2,3) → #010203
function rtHex(c) {
  c = String(c || '').trim();
  if (/^#[0-9a-f]{6}$/i.test(c)) return c.toLowerCase();
  const m = c.match(/^rgba?\((\d+),\s*(\d+),\s*(\d+)/i);
  return m ? '#' + [m[1], m[2], m[3]].map(n => (+n).toString(16).padStart(2, '0')).join('') : '';
}
// 허용 스타일만
function rtStyle(el) {
  const s = el.style, out = [];
  if (s.fontWeight === 'bold' || +s.fontWeight >= 600) out.push('font-weight:700');
  if (s.fontStyle === 'italic') out.push('font-style:italic');
  const td = (s.textDecorationLine || s.textDecoration || '');
  if (td.includes('underline')) out.push('text-decoration:underline'); else if (td.includes('line-through')) out.push('text-decoration:line-through');
  const fs = String(s.fontSize || '').match(/^(\d+)px$/); if (fs && +fs[1] >= 10 && +fs[1] <= 40) out.push(`font-size:${fs[1]}px`);
  if (['left', 'center', 'right', 'justify'].includes(s.textAlign)) out.push('text-align:' + s.textAlign);
  const col = rtHex(s.color); if (col) out.push('color:' + col);
  return out.join(';');
}
// 편집 칸 → 저장용 HTML (서버가 받는 태그만)
function rtSerialize(root) {
  const KEEP = { B: 'b', STRONG: 'b', I: 'i', EM: 'i', U: 'u', S: 's', STRIKE: 's', DEL: 's', P: 'p', DIV: 'div', UL: 'ul', OL: 'ol', LI: 'li', SPAN: 'span', FONT: 'span' };
  const walk = n => {
    if (n.nodeType === 3) return esc(n.nodeValue);
    if (n.nodeType !== 1) return '';
    if (n.tagName === 'BR') return '<br>';
    const inner = Array.from(n.childNodes).map(walk).join('');
    const t = KEEP[n.tagName];
    if (!t) return inner;
    const st = rtStyle(n);
    if (n.tagName === 'FONT') { const c = rtHex(n.getAttribute('color')); return `<span${c ? ` style="color:${c}"` : ''}>${inner}</span>`; }
    if ((t === 'span' || t === 'p' || t === 'div') && st) return `<${t} style="${st}">${inner}</${t}>`;
    if (t === 'span') return inner;
    return `<${t}>${inner}</${t}>`;
  };
  return Array.from(root.childNodes).map(walk).join('').replace(/(<br>)+$/, '');
}
// 글자 수 (꾸밈 빼고)
function rtLength(root) { return Array.from((root.innerText || '').replace(/\n+$/, '')).length; }

// 보여 줄 때: 서버가 정리한 HTML 을 한 번 더 확인 · 예전 글(태그 없는 글)은 줄바꿈 그대로
function rtRender(html) {
  html = String(html || '');
  if (!/<\/?(b|i|u|s|p|div|ul|ol|li|br|span)\b/i.test(html)) return esc(html).replace(/\n/g, '<br>');
  const tmp = document.createElement('div');
  tmp.innerHTML = html.replace(/<script[\s\S]*?<\/script>/gi, '');
  tmp.querySelectorAll('*').forEach(e => { for (const a of Array.from(e.attributes)) if (a.name !== 'style') e.removeAttribute(a.name); });
  return rtSerialize(tmp);
}
// 미리 보기 글자만
function rtPlain(html) { const d = document.createElement('div'); d.innerHTML = String(html || '').replace(/<br\s*\/?>/gi, '\n').replace(/<\/(p|div|li)>/gi, '\n'); return d.textContent || ''; }
