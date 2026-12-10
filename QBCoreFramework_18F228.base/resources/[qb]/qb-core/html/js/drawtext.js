// 선누도: 상호작용 안내 - 바로 뜨고 바로 사라져요 ("[E] 앉기" → [E] 는 키 모양)
(function () {
    const box = document.getElementById('text');
    const wrap = document.getElementById('drawtext-container');
    let hideTimer = null;
    const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
    function render(text) {
        const raw = String(text == null ? '' : text);
        const plain = raw.replace(/<[^>]*>/g, '');
        const m = plain.match(/^\s*\[([^\]]{1,10})\]\s*(.*)$/s);
        box.innerHTML = m
            ? `<span class="bk">${esc(m[1])}</span><span class="bt">${esc(m[2])}</span>`
            : `<span class="bt">${esc(plain)}</span>`;
    }
    function show(text, instantSwap) {
        clearTimeout(hideTimer);
        wrap.style.display = 'block';
        if (instantSwap && box.classList.contains('show')) {
            box.classList.remove('swap'); void box.offsetWidth; box.classList.add('swap');
            render(text);
            return;
        }
        render(text);
        box.classList.remove('show', 'pressed');
        void box.offsetWidth;
        box.classList.add('show');
    }
    function hide() {
        box.classList.remove('show');
        clearTimeout(hideTimer);
        hideTimer = setTimeout(() => { if (!box.classList.contains('show')) box.innerHTML = ''; }, 180);
    }
    window.addEventListener('message', (e) => {
        const d = e.data || {};
        switch (d.action) {
            case 'DRAW_TEXT': show(d.data && d.data.text, false); break;
            case 'CHANGE_TEXT': show(d.data && d.data.text, true); break;
            case 'HIDE_TEXT': hide(); break;
            case 'KEY_PRESSED':
                box.classList.remove('pressed'); void box.offsetWidth; box.classList.add('pressed');
                break;
        }
    });
})();
