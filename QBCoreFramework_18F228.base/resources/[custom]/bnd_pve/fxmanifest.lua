fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_pve'
description '선누도 PVE 습격: 거점 침투 · 보안 해킹 · 무장 경비 교전 · 10분 경찰 추격전'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

client_scripts { 'client.lua' }
server_scripts { 'server.lua' }

dependencies { 'qb-core' }
