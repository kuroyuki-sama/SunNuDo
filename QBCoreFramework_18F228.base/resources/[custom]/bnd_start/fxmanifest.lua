fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_start'
description '선누도 시작 화면 (캐릭터 선택 · 만들기) — qb-multicharacter 대신 사용'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/index.html'
files { 'html/index.html' }

dependencies { 'qb-core', 'oxmysql' }
