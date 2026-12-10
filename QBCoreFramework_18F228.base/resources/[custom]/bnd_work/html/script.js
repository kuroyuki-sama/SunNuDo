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

// 스페이스바 입력 감지
window.addEventListener('keydown', function (e) {
    if (e.code === 'Space') {
        let miningContainer = document.getElementById('mining-game');
        if (miningContainer.style.display === 'block') {
            e.preventDefault();
            
            let bar = document.getElementById('mining-bar');
            let barPos = parseInt(bar.style.left);
            
            // 성공 구역: 120 ~ 180px 사이
            if (barPos >= 120 && barPos <= 180) {
                currentSuccess++;
                document.getElementById('mining-count').innerText = currentSuccess;
                
                if (currentSuccess >= targetSuccess) {
                    fetch('https://bnd_work/miningResult', {
                        method: 'POST',
                        headers: { 'Content-Type': 'application/json' },
                        body: JSON.stringify({ success: true })
                    });
                    closeAllGames();
                }
            } else {
                fetch('https://bnd_work/miningResult', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ success: false })
                });
                closeAllGames();
            }
        }
    }
});