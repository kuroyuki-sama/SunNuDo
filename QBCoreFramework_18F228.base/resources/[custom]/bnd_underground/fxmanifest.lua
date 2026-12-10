fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_underground'
description '선누도식 언더그라운드: 갱단 창설, 1~5단계 습격, 10분 경찰 추격전 (QBCore)'
version '1.4.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)

ui_page 'html/hack.html'

files {
    'html/hack.html',
}

client_scripts {
    'client/main.lua',
    'client/heist.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/heist.lua',
}

dependencies {
    'qb-core',
    'oxmysql',
    'qb-menu',
    'qb-input',
}
