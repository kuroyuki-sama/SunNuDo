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
        } else if (data.game === 'cooking') {
            openCookingGame(data);
        } else if (data.game === 'task') {
            openTaskGame(data);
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

function openCookingGame(data) {
    document.getElementById('cooking-game').style.display = 'block';
    // 요리 미니게임 로직 (향후 구현)
}

function openTaskGame(data) {
    document.getElementById('task-game').style.display = 'block';
    // 노가다 미니게임 로직 (향후 구현)
}

function closeAllGames() {
    document.querySelectorAll('.game-container').forEach(el => {
        el.style.display = 'none';
    });
    if (animInterval) clearInterval(animInterval);
}

function sendResult(body) {
    fetch(`https://${typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'bnd_work'}/miningResult`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body)
    }).catch(() => {});
}

// 스페이스바 입력 감지 (ESC · X = 그만두기)
window.addEventListener('keydown', function (e) {
    let mc = document.getElementById('mining-game');
    if ((e.code === 'Escape' || e.code === 'KeyX') && mc.style.display === 'block') {
        closeAllGames();
        return sendResult({ success: false, cancel: true });
    }
    if (e.code === 'Space' && !e.repeat) {
        let miningContainer = document.getElementById('mining-game');
        if (miningContainer.style.display === 'block') {
            e.preventDefault();
            
            let bar = document.getElementById('mining-bar');
            let barPos = parseInt(bar.style.left);
            
            // 성공 구역: 120 ~ 180px 사이
            if (barPos >= 120 && barPos <= 180) {
                currentSuccess++;
                document.getElementById('mining-count').innerText = currentSuccess;
                
                let box = document.querySelector('.mining-box');
                box.classList.remove('hit'); void box.offsetWidth; box.classList.add('hit');
                if (currentSuccess >= targetSuccess) {
                    sendResult({ success: true });
                    closeAllGames();
                }
            } else {
                sendResult({ success: false });
                closeAllGames();
            }
        }
    }
});