fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_dirtymoney'
description '선누도 검은돈 시스템 (봉누도2 스타일 · 인벤토리 검은돈 · 세탁기 · 경찰 압수 · 개인 간 전달)'
version '1.0.0'

ui_page 'html/index.html'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'

client_script 'client.lua'
server_script 'server.lua'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

dependencies {
    'qb-core',
    'qb-inventory',
}
