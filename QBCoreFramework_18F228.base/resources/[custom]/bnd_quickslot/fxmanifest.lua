fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_quickslot'
description '선누도 퀵슬롯: 키 하나로 원형 메뉴 → 음식 · 물 먹기, 차량 소환 (주차장 · 업무 지역 · 경찰서 · 병원)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core' }
