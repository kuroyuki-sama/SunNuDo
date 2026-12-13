fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_dealer'
description '선누도 차량 판매소 (남부 · 북부): 오늘의 차 N대를 사진으로 보고 사면 바로 옆에 꺼내 줘요'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭) · /dealerpoint 로 저장한 자리
client_script 'client.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

dependencies { 'qb-core', 'oxmysql', 'bnd_npc' }
