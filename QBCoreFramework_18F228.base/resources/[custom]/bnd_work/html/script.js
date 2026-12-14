let currentJobData = null;
let animInterval = null;
let position = 0;
let direction = 1;
let speed = 3;
let currentSuccess = 0;
let targetSuccess = 3;

window.addEventListener('message', function (event) {
    let data = event.data;
    
    if (data.action === 'openMinigame') {
        if (data.game === 'mining') {
            openMiningGame(data);
        } else if (data.game === 'fishing') {
            openFishingGame(data);
        } else if (data.game === 'cooking') {
            openCookingGame(data);
        } else if (data.game === 'task') {
            openTaskGame(data);
        } else if (data.game === 'cleaning') {
            openCleaningGame(data);
        } else if (data.game === 'logging') {
            openLoggingGame(data);
        }
    } else if (data.action === 'closeMinigame') {
        closeAllGames();
    }
});

function openMiningGame(data) {
    document.getElementById('mining-game').style.display = 'block';
    currentSuccess = 0;
    targetSuccess = data.target || 3;
    speed = data.speed || 3;
    document.getElementById('mining-count').innerText = currentSuccess;
    document.getElementById('mining-target').innerText = targetSuccess;
    
    position = 0;
    direction = 1;
    
    if (animInterval) clearInterval(animInterval);
    animInterval = setInterval(updateMiningBar, 10);
}

function updateMiningBar() {
    position += speed * direction;
    if (position >= 290 || position <= 0) {
        direction *= -1;
    }
    document.getElementById('mining-bar').style.left = position + 'px';
}

// ───────── 낚시: 입질 기다리기 → 스페이스바 연타 ─────────
const FG = { phase: null, gauge: 0, perPress: 9, decay: 22, left: 0, timer: null, waitTimer: null, last: 0 };

function fishEl(id) { return document.getElementById(id); }

function openFishingGame(data) {
    fishEl('fishing-game').style.display = 'block';
    const box = document.querySelector('.fishing-box');
    box.classList.remove('bite');
    FG.phase = 'wait';
    FG.gauge = 0;
    FG.perPress = data.perPress || 9;
    FG.decay = data.decay || 22;
    FG.left = data.time || 6;
    fishEl('fish-fill').style.width = '0%';
    fishEl('fish-title').innerText = '🎣 입질을 기다리는 중...';
    fishEl('fish-info').innerText = '찌를 지켜보세요';
    clearTimeout(FG.waitTimer);
    clearInterval(FG.timer);
    FG.waitTimer = setTimeout(startBite, (data.wait || 4) * 1000);
}

function startBite() {
    if (FG.phase !== 'wait') return;
    FG.phase = 'bite';
    document.querySelector('.fishing-box').classList.add('bite');
    fishEl('fish-title').innerText = '❗ 물었다! 스페이스바 연타!';
    FG.last = performance.now();
    FG.timer = setInterval(() => {
        const now = performance.now();
        const dt = (now - FG.last) / 1000;
        FG.last = now;
        FG.left -= dt;
        FG.gauge = Math.max(0, FG.gauge - FG.decay * dt);
        fishEl('fish-fill').style.width = FG.gauge + '%';
        fishEl('fish-info').innerHTML = `남은 시간 <b>${Math.max(0, FG.left).toFixed(1)}초</b>`;
        if (FG.left <= 0) endFishing({ success: false });
    }, 50);
}

function endFishing(result) {
    if (!FG.phase) return;
    FG.phase = null;
    clearTimeout(FG.waitTimer);
    clearInterval(FG.timer);
    closeAllGames();
    post('fishingResult', result);
}

function openCookingGame(data) {
    document.getElementById('cooking-game').style.display = 'block';
    // 요리 미니게임 로직 (향후 구현)
}

function openTaskGame(data) {
    document.getElementById('task-game').style.display = 'block';
    // 노가다 미니게임 로직 (향후 구현)
}
// 청소 미니게임 
let cleanedPixels = 0;
const totalPixels = 100; // 100% 기준

function openCleaningGame(data) {
    document.getElementById('cleaning-game').style.display = 'block';
    const overlay = document.getElementById('dirt-overlay');
    cleanedPixels = 0;
    document.getElementById('clean-percent').innerText = '0';
    
    // 마우스 드래그 이벤트
    overlay.onmousemove = function(e) {
        if (e.buttons === 1) { // 왼쪽 버튼 클릭한 채 이동 시
            let opacity = parseFloat(overlay.style.opacity || 1);
            if (opacity > 0) {
                overlay.style.opacity = opacity - 0.05;
                cleanedPixels += 5;
                document.getElementById('clean-percent').innerText = Math.min(Math.floor(cleanedPixels), 100);
                
                if (cleanedPixels >= 100) {
                    fetch('https://bnd_work/cleaningResult', {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({ success: true })
                    });
                    closeAllGames();
                }
            }
        }
    };
}

// 화면만 숨기기 (새 미니게임을 열 때: 게임 쪽 포커스 · 동작은 그대로 둬요)
function hideGames() {
    document.querySelectorAll('.game-container').forEach(el => { el.style.display = 'none'; });
    if (animInterval) clearInterval(animInterval);
    if (typeof loggingAnimInterval !== 'undefined' && loggingAnimInterval) clearInterval(loggingAnimInterval);
}

// 미니게임을 완전히 닫고 FiveM으로 제어권을 돌려주는 함수
function closeAllGames() {
    document.querySelectorAll('.game-container').forEach(el => {
        el.style.display = 'none';
    });
    if (animInterval) clearInterval(animInterval);
    if (typeof loggingAnimInterval !== 'undefined' && loggingAnimInterval) clearInterval(loggingAnimInterval);
    
    // ★ 핵심: NUI 포커스를 확실히 풀어줍니다.
    fetch('https://bnd_work/closeNUI', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({})
    });
}

function post(name, body) {
    fetch(`https://${typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'bnd_work'}/${name}`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body)
    }).catch(() => {});
}

function sendResult(body) { post('miningResult', body); }

// 낚시 키 (연타 · 그만두기)
window.addEventListener('keydown', function (e) {
    if (!FG.phase) return;
    if (e.code === 'Escape' || e.code === 'KeyX') { e.preventDefault(); return endFishing({ success: false, cancel: true }); }
    if (e.code !== 'Space') return;
    e.preventDefault();
    if (e.repeat) return;   // 꾹 누르기는 안 쳐요 (연타만)
    if (FG.phase === 'wait') return;   // 입질 전에는 아무 일도 없어요
    FG.gauge = Math.min(100, FG.gauge + FG.perPress);
    fishEl('fish-fill').style.width = FG.gauge + '%';
    const box = document.querySelector('.fishing-box');
    box.classList.remove('hit'); void box.offsetWidth; box.classList.add('hit');
    if (FG.gauge >= 100) endFishing({ success: true });
});

// 스페이스바 입력 감지 (ESC · X = 그만두기)

window.addEventListener('keydown', function (e) {
    // 1. 탈출 (ESC 또는 X 키)
    if (e.code === 'Escape' || e.code === 'KeyX') {
        let miningGame = document.getElementById('mining-game');
        let loggingGame = document.getElementById('logging-game');
        let cleaningGame = document.getElementById('cleaning-game');

        if (miningGame && miningGame.style.display === 'block') {
            fetch('https://bnd_work/miningResult', { method: 'POST', body: JSON.stringify({ success: false }) });
        }
        if (loggingGame && loggingGame.style.display === 'block') {
            fetch('https://bnd_work/loggingResult', { method: 'POST', body: JSON.stringify({ success: false }) });
        }
        if (cleaningGame && cleaningGame.style.display === 'block') {
            fetch('https://bnd_work/cleaningResult', { method: 'POST', body: JSON.stringify({ success: false }) });
        }
        closeAllGames();
        return;
    }

    // 2. 스페이스바 판정 (채광 및 벌목)
    if (e.code === 'Space' && !e.repeat) {
        let miningContainer = document.getElementById('mining-game');
        let loggingContainer = document.getElementById('logging-game');

        // --- 채광 미니게임 스페이스바 판정 ---
        if (miningContainer && miningContainer.style.display === 'block') {
            e.preventDefault();
            
            let bar = document.getElementById('mining-bar');
            let barPos = parseInt(bar.style.left || 0);
            
            if (barPos >= 120 && barPos <= 180) { // 성공 구역
                currentSuccess++;
                document.getElementById('mining-count').innerText = currentSuccess;
                
                let box = document.querySelector('.mining-box');
                if (box) {
                    box.classList.remove('hit'); 
                    void box.offsetWidth; 
                    box.classList.add('hit');
                }

                if (currentSuccess >= targetSuccess) {
                    if (animInterval) clearInterval(animInterval);
                    
                    fetch('https://bnd_work/miningResult', {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({ success: true, jobId: currentJobData ? currentJobData.jobId : 'mining', coords: currentJobData ? currentJobData.coords : null })
                    });
                    
                    closeAllGames();
                }
            } else { // 실패
                if (animInterval) clearInterval(animInterval);
                fetch('https://bnd_work/miningResult', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ success: false })
                });
                closeAllGames();
            }
        }

        // --- 벌목 미니게임 스페이스바 판정 ---
        if (loggingContainer && loggingContainer.style.display === 'block') {
            e.preventDefault();
            
            let bar = document.getElementById('logging-bar');
            let barPos = parseInt(bar.style.left || 0);
            
            if (barPos >= 120 && barPos <= 180) { // 성공 구역
                loggingCurrentSuccess++;
                let countElem = document.getElementById('logging-count');
                if (countElem) countElem.innerText = loggingCurrentSuccess;
                
                const box = document.querySelector('.logging-box');
                if (box) { box.classList.remove('hit'); void box.offsetWidth; box.classList.add('hit'); }
                if (loggingCurrentSuccess >= loggingTargetSuccess) {
                    if (loggingAnimInterval) clearInterval(loggingAnimInterval);
                    
                    fetch('https://bnd_work/loggingResult', {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({ success: true })
                    });
                    
                    hideGames();
                }
            } else { // 실패
                if (loggingAnimInterval) clearInterval(loggingAnimInterval);
                fetch('https://bnd_work/loggingResult', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ success: false })
                });
                closeAllGames();
            }
        }
    }
});

// ★ [맨 아래 추가] 청소 미니게임 실행 함수
let cleanedValue = 0;

function openCleaningGame(data) {
    hideGames();
    document.getElementById('cleaning-game').style.display = 'block';
    
    const overlay = document.getElementById('dirt-overlay');
    cleanedValue = 0;
    if (overlay) {
        overlay.style.opacity = '1';
        document.getElementById('clean-percent').innerText = '0';
        
        overlay.onmousemove = function(e) {
            if (e.buttons === 1) { // 마우스 좌클릭한 채 문지를 때
                let currentOpacity = parseFloat(overlay.style.opacity || 1);
                if (currentOpacity > 0) {
                    let newOpacity = currentOpacity - 0.005;
                    if (newOpacity < 0) newOpacity = 0;
                    overlay.style.opacity = newOpacity;
                    
                    cleanedValue = Math.floor((1 - newOpacity) * 100);
                    document.getElementById('clean-percent').innerText = cleanedValue;
                    
                    if (cleanedValue >= 90) { // 90% 이상 닦으면 성공
                        fetch('https://bnd_work/cleaningResult', {
                            method: 'POST',
                            headers: { 'Content-Type': 'application/json' },
                            body: JSON.stringify({ success: true, jobId: data.jobId, coords: data.coords, node: data.node })
                        });
                        closeAllGames();
                    }
                }
            }
        };
    }
}

// 벌목 미니게임
let loggingAnimInterval = null;
let loggingPosition = 0;
let loggingDirection = 1;
let loggingSpeed = 3;
let loggingCurrentSuccess = 0;
let loggingTargetSuccess = 3;

function openLoggingGame(data) {
    hideGames();   // closeAllGames 를 부르면 게임 쪽 키 입력이 풀려서 스페이스바가 안 먹었어요
    document.getElementById('logging-game').style.display = 'block';
    loggingCurrentSuccess = 0;
    loggingTargetSuccess = data.target || 3;
    loggingSpeed = data.speed || 3;
    document.getElementById('logging-count').innerText = loggingCurrentSuccess;
    document.getElementById('logging-target').innerText = loggingTargetSuccess;

    loggingPosition = 0;
    loggingDirection = 1;

    if (loggingAnimInterval) clearInterval(loggingAnimInterval);
    loggingAnimInterval = setInterval(updateLoggingBar, 10);
}

function updateLoggingBar() {
    loggingPosition += loggingSpeed * loggingDirection;
    if (loggingPosition >= 290 || loggingPosition <= 0) {
        loggingDirection *= -1;
    }
    let bar = document.getElementById('logging-bar');
    if (bar) bar.style.left = loggingPosition + 'px';
}
