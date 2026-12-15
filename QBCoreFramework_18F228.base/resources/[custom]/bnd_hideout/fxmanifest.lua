fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'SunNuDo Dev'
description '언더그라운드 (예전 범죄자 소굴 · 라 메사 폐공장 지상 아지트 - 철망 펜스, 3등급 시민 자동 보안 게이트, 프롭, 4인 NPC, /hideoutpoint)'
version '2.2.0'

ui_page 'html/index.html'

shared_scripts {
    '@qb-core/shared/locale.lua',
    'config.lua'
}

client_scripts {
    'client.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua'
}

files {
    'html/index.html',
    'html/style.css',
    'html/app.js'
}

dependency 'bnd_label' -- 공중 글자 (한글)
