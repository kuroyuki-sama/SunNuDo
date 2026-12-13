fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_dealer'
description '선누도 차량 판매소 (남부 · 북부): 딜러 NPC 에게서 새 차를 사면 공영 주차장으로 가요'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭) · /dealerpoint 로 저장한 자리
client_script 'client.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

dependencies { 'qb-core', 'oxmysql', 'bnd_npc' }
