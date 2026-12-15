fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_raid'
description '선누도 습격: 에이전시 본부 털기 (크루 전용 인스턴스 · 경비 · 노트북 해킹 → 기밀 USB → 에이전트 전달 · 경찰 추격 10분)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
client_script 'client.lua'
server_scripts {
    'server.lua',
}

dependencies { 'qb-core', 'qb-inventory' }
