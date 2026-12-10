// 선누도 진행 막대: 하는 일에 맞는 아이콘 · 색 (글자에 들어간 낱말로 골라요)
const THEMES = [
    { k: ['상자', '물건', '짐', 'box', 'load', '싣', '옮기', '배달'], ic: '📦', c: '#e6c08f', c2: '#c4935a' },
    { k: ['먹', 'eat', 'food', '버거', '샌드위치', '도넛', '빵'], ic: '🍔', c: '#ffb347', c2: '#ff7e3d' },
    { k: ['마시', 'drink', '물', '커피', '음료', 'water', 'coffee', 'cola', 'soda'], ic: '💧', c: '#5ec8ff', c2: '#3a8dff' },
    { k: ['술', 'beer', 'whiskey', 'vodka', 'wine', 'alcohol'], ic: '🍺', c: '#f5c542', c2: '#e09a2b' },
    { k: ['살리', '소생', '치료', 'revive', 'heal', 'cpr', '응급'], ic: '❤️', c: '#ff6b81', c2: '#e8384f' },
    { k: ['붕대', 'bandage', 'ifak', '구급'], ic: '🩹', c: '#ff8fa3', c2: '#f25c7a' },
    { k: ['운동', '헬스', '근력', '팔굽', '윗몸', '턱걸이', '벤치', '덤벨', '프레스', '요가', 'yoga', 'workout', 'gym', 'push-up', 'sit-up', 'chin'], ic: '💪', c: '#b48cff', c2: '#7c5cff' },
    { k: ['수리', '고치', 'repair', 'fix', '정비'], ic: '🔧', c: '#8fd3ff', c2: '#5aa6d6' },
    { k: ['주유', 'fuel', 'refuel', '기름'], ic: '⛽', c: '#ffd166', c2: '#f4a259' },
    { k: ['해킹', 'hack', '따는', 'lockpick', '자물쇠', '털'], ic: '🔓', c: '#7dffb0', c2: '#2fb57a' },
    { k: ['담배', 'smok', 'cigar', 'joint'], ic: '🚬', c: '#d7c4a3', c2: '#a8906a' },
    { k: ['검색', '수색', 'search', '찾'], ic: '🔍', c: '#9ad0ff', c2: '#5b9bd5' },
    { k: ['옷', 'cloth', 'outfit', '갈아입'], ic: '👕', c: '#9ae6b4', c2: '#4fbf86' },
];
function themeFor(label) {
    const l = String(label || '').toLowerCase();
    return THEMES.find(t => t.k.some(w => l.includes(w))) || { ic: '⏳', c: '#4fd18b', c2: '#2fb5a8' };
}

document.addEventListener('DOMContentLoaded', () => {
    const box = document.getElementById('box');
    const label = document.getElementById('progress-label');
    const pct = document.getElementById('progress-percentage');
    const bar = document.getElementById('progress-bar');
    const icon = document.getElementById('icon');
    const hint = document.getElementById('hint');
    let raf = null, cancelTimer = null, doneTimer = null;

    function hide() { box.className = 'progress-container'; bar.style.width = '0'; box.style.setProperty('--p', 0); }

    function update(data) {
        if (raf) cancelAnimationFrame(raf);
        clearTimeout(cancelTimer); clearTimeout(doneTimer);
        const t = themeFor(data.label);
        box.style.setProperty('--c', t.c);
        box.style.setProperty('--c2', t.c2);
        icon.textContent = t.ic;
        label.textContent = data.label || '';
        pct.textContent = '0%';
        hint.classList.toggle('off', data.canCancel === false);
        box.className = 'progress-container';
        void box.offsetWidth;
        box.classList.add('show');
        const start = Date.now();
        const duration = Math.max(1, parseInt(data.duration, 10) || 1);
        const step = () => {
            let p = (Date.now() - start) / duration;
            if (p > 1) p = 1;
            const n = Math.round(p * 100);
            bar.style.width = (p * 100) + '%';
            box.style.setProperty('--p', p * 100);
            pct.textContent = n + '%';
            if (p < 1) raf = requestAnimationFrame(step);
            else complete();
        };
        raf = requestAnimationFrame(step);
    }

    function complete() {
        raf = null;
        box.classList.add('done');
        doneTimer = setTimeout(hide, 350);
        fetch('https://progressbar/FinishAction', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' });
    }

    function cancel() {
        if (raf) { cancelAnimationFrame(raf); raf = null; }
        box.classList.add('cancel');
        icon.textContent = '✖';
        label.textContent = '취소됐어요';
        pct.textContent = '';
        hint.classList.add('off');
        cancelTimer = setTimeout(() => { box.classList.add('done'); setTimeout(hide, 350); }, 900);
    }

    window.addEventListener('message', (e) => {
        const d = e.data || {};
        if (d.action === 'progress') update(d);
        else if (d.action === 'cancel') cancel();
    });
});
