fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'SunNuDo Dev'
description '범죄자 소굴: 라 메사 폐공장 지상 아지트 (보안 게이트, 갱단 창설 · PVE 작전 · 검은돈 세탁 · 암시장 NPC)'
dependencies { 'qb-core', 'bnd_underground' }
version '2.2.0'

ui_page 'html/index.html'

shared_scripts {
    'config.lua',
    '@bnd_dev/cfgsync.lua',   -- 게임 안 설정 (F9 › 설정 탭)
}

client_scripts {
    'client.lua'
}

server_scripts {
    'server.lua'
}

files {
    'html/index.html',
    'html/style.css',
    'html/app.js'
}
