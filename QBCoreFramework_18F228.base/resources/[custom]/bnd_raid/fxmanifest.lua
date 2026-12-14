fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_raid'
description '선누도 습격 1단계: 에이전시 본부 털기 (크루 전용 인스턴스 · 경비 · 지하 금고 · 경찰 추격 · 거점에 장물 넘기기)'
version '1.0.0'

ui_page 'html/hud.html'
files { 'html/hud.html' }

shared_script 'config.lua'
client_script 'client.lua'
server_scripts {
    'server.lua',
}

dependencies { 'qb-core', 'qb-inventory' }
