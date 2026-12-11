fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_press'
description '선누도식 언론: 기사 작성 → 편집국장 승인 → 신문 발행 → 대상 평판 변화 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

dependencies {
    'qb-core',
    'oxmysql',
    'bnd_npc',
}
