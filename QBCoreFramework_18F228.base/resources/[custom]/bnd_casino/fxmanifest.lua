fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_casino'
description '선누도 카지노: 칩 교환소 · 블랙잭 · 슬롯머신 · 텍사스 홀덤 · 바텐더 (다이아몬드 카지노 안)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html', 'html/sounds/slotmachine.mp3', 'html/sounds/chips.mp3', 'html/sounds/shuffle.mp3', 'html/sounds/card.mp3' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭) · /casinocashier 로 저장한 자리

client_script 'client.lua'
server_scripts {
    'server/games.lua',
    'server/main.lua',
}

dependencies { 'qb-core', 'qb-inventory', 'bnd_npc' }
