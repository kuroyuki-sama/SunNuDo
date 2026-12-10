fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_crime'
description '선누도식 생활 범죄: 우편함 털기, 차량 절도, 타이어 절도, ATM 절도 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/hack.html'

files {
    'html/hack.html',
}

dependencies {
    'qb-core',
    'oxmysql',
}
